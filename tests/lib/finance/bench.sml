(* libraries: test/unit random digest calendar math/float math/stats finance *)
(* M14 performance benchmark suite for lib/finance
   (docs/plans/lib/finance.md).

   Default invocation (no --bench argument) runs a fast (< 2s) unit-test suite
   under Test.describe "finance/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs the full -O2 benchmark workloads across all seven
   quantitative finance layers (including uncached vs. Risk.valuation_cache
   incremental bump-and-reprice speedup) and prints a Markdown-ready results
   table suitable for `bin/runevm --count`. *)
structure FinanceBench =
struct
  val check = Expect.that

  (* ---- Formatting, timing, and date helpers ---- *)

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun fmtRate (opsPerSec : real, unitLabel : string) : string =
    if opsPerSec >= 1.0e6 then
      fmt 2 (opsPerSec / 1.0e6) ^ " M " ^ unitLabel ^ "/s"
    else if opsPerSec >= 1.0e3 then
      fmt 1 (opsPerSec / 1.0e3) ^ " k " ^ unitLabel ^ "/s"
    else
      fmt 1 opsPerSec ^ " " ^ unitLabel ^ "/s"

  fun printMdHeader () : unit = (
    print "Finance M14 Benchmark Suite\n\n";
    print ("| " ^ padR (44, "Workload") ^ " | " ^ padR (22, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Output / Details |\n");
    print ("|" ^ CharVector.tabulate (46, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|------------------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (44, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun makeSchedule (eff : CivilDate.t, term : CivilDate.t,
                    ten : BusinessCalendar.tenor, cal : BusinessCalendar.t)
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

  (* ---- Shared Deterministic Fixtures ---- *)

  val asOfDate : CivilDate.t = ymd (2026, 1, 5)
  val dc365 : BusinessCalendar.day_count = BusinessCalendar.Act365Fixed

  type std_env = {market : Market.t, fixings : Market.fixings}
  val stdEnvCache : std_env option ref = ref (NONE : std_env option)

  fun getStdEnv () : std_env =
    case !stdEnvCache of
      SOME e => e
    | NONE =>
        let
          val {market, fixings, ...} =
            SyntheticMarket.standardMultiCurrency asOfDate (Random.fromSeed 0w20261208)
          val e = {market = market, fixings = fixings}
        in
          stdEnvCache := SOME e;
          e
        end

  fun makeUsdParSwap (m : Market.t, mat : CivilDate.t, notional : real,
                      side : Instrument.pay_receive, rateOffset : real) : Instrument.t =
    let
      val fixSched = makeSchedule (asOfDate, mat, BusinessCalendar.TenorMonths 6, BusinessCalendar.usFederal)
      val fltSched = makeSchedule (asOfDate, mat, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal)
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

  fun makeEurParSwap (m : Market.t, mat : CivilDate.t, notional : real,
                      side : Instrument.pay_receive, rateOffset : real) : Instrument.t =
    let
      val fixSched = makeSchedule (asOfDate, mat, BusinessCalendar.TenorYears 1, BusinessCalendar.target2)
      val fltSched = makeSchedule (asOfDate, mat, BusinessCalendar.TenorMonths 6, BusinessCalendar.target2)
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

  (* ---- Workload 1: Multi-Curve OIS/IBOR Bootstrap (12 Pillars) ---- *)

  fun buildTwelvePillarHelpers () : YieldCurve.rate_helper list * YieldCurve.rate_helper list =
    let
      val cal = BusinessCalendar.usFederal
      val params = SyntheticMarket.defaultNss SyntheticMarket.NormalUpward
      val basisDec = 15.0 * 1.0e~4

      fun tCurve d =
        if CivilDate.compare (d, asOfDate) <> GREATER then 0.0
        else BusinessCalendar.yearFraction dc365 (asOfDate, d)

      fun dfDisc d =
        let val t = tCurve d
        in Math.exp (~(SyntheticMarket.nssZeroRate params t) * t) end

      fun dfProj d =
        let val t = tCurve d
        in Math.exp (~(SyntheticMarket.nssZeroRate params t + basisDec) * t) end

      fun adv ten =
        BusinessCalendar.advanceTenor (cal, BusinessCalendar.ModifiedFollowing) (asOfDate, ten)

      fun schedPeriods (dc, ds) =
        let
          fun go (d1 :: (rest as d2 :: _), acc) =
                if CivilDate.compare (d2, asOfDate) = GREATER then
                  go (rest, (d1, d2, BusinessCalendar.yearFraction dc (d1, d2)) :: acc)
                else go (rest, acc)
            | go (_, acc) = List.rev acc
        in
          go (ds, [])
        end

      val depTenors = [
        ("1M", BusinessCalendar.TenorMonths 1),
        ("3M", BusinessCalendar.TenorMonths 3),
        ("6M", BusinessCalendar.TenorMonths 6),
        ("9M", BusinessCalendar.TenorMonths 9)
      ]

      fun mkDep (isProj : bool) (lbl, ten) =
        let
          val mat = adv ten
          val tau = BusinessCalendar.yearFraction BusinessCalendar.Act360 (asOfDate, mat)
          val p = if isProj then dfProj mat else dfDisc mat
          val r = (1.0 / p - 1.0) / tau
        in
          YieldCurve.DepositHelper {
            tenorLabel = lbl,
            startDate = asOfDate,
            maturity = mat,
            rate = r,
            dayCount = BusinessCalendar.Act360
          }
        end

      val swapYears = [
        ("1Y", 1), ("2Y", 2), ("3Y", 3), ("5Y", 5),
        ("7Y", 7), ("10Y", 10), ("20Y", 20), ("30Y", 30)
      ]

      fun mkOisSwap (lbl, yrs) =
        let
          val mat = adv (BusinessCalendar.TenorYears yrs)
          val sched = makeSchedule (asOfDate, mat, BusinessCalendar.TenorYears 1, cal)
          val ps = schedPeriods (dc365, BusinessCalendar.generateSchedule sched)
          val ann = List.foldl (fn ((_, d2, tau), a) => a + tau * dfDisc d2) 0.0 ps
          val d0 = case ps of (s, _, _) :: _ => dfDisc s | [] => 1.0
          val dn = dfDisc mat
          val parR = (d0 - dn) / ann
        in
          YieldCurve.OisSwapHelper {
            tenorLabel = lbl,
            schedule = sched,
            fixedRate = parR,
            fixedDayCount = dc365,
            floatDayCount = dc365
          }
        end

      fun mkIborSwap (lbl, yrs) =
        let
          val mat = adv (BusinessCalendar.TenorYears yrs)
          val fixSched = makeSchedule (asOfDate, mat, BusinessCalendar.TenorMonths 6, cal)
          val fltSched = makeSchedule (asOfDate, mat, BusinessCalendar.TenorMonths 3, cal)
          val fixPs = schedPeriods (dc365, BusinessCalendar.generateSchedule fixSched)
          val fltPs = schedPeriods (dc365, BusinessCalendar.generateSchedule fltSched)
          val ann = List.foldl (fn ((_, d2, tau), a) => a + tau * dfDisc d2) 0.0 fixPs
          val fltPv =
            List.foldl (fn ((d1, d2, _), a) =>
              a + (dfProj d1 / dfProj d2 - 1.0) * dfDisc d2) 0.0 fltPs
          val parR = fltPv / ann
        in
          YieldCurve.IborSwapHelper {
            tenorLabel = lbl,
            fixedSchedule = fixSched,
            floatSchedule = fltSched,
            fixedRate = parR,
            fixedDayCount = dc365,
            floatDayCount = dc365
          }
        end

      val oisHelpers = List.map (mkDep false) depTenors @ List.map mkOisSwap swapYears
      val projHelpers = List.map (mkDep true) depTenors @ List.map mkIborSwap swapYears
    in
      (oisHelpers, projHelpers)
    end

  fun runOisBootstrapWork (oisHelpers : YieldCurve.rate_helper list, interp : YieldCurve.interp_kind, nIters : int)
      : YieldCurve.t * real * int =
    let
      fun loop (i, acc, lastOpt) =
        if i >= nIters then
          case lastOpt of
            SOME c => (c, acc, Vector.length (YieldCurve.pillars c))
          | NONE => raise Fail "ois bootstrap zero iters"
        else
          let
            val c = YieldCurve.bootstrapDiscount {
              id = "USD-SOFR-12P",
              currency = Money.usd,
              asOf = asOfDate,
              dayCount = dc365,
              interp = interp,
              helpers = oisHelpers
            }
          in
            loop (i + 1, acc + YieldCurve.discountAtTime (c, 10.0), SOME c)
          end
    in
      loop (0, 0.0, NONE)
    end

  fun runProjBootstrapWork (oisCurve : YieldCurve.t, projHelpers : YieldCurve.rate_helper list,
                            interp : YieldCurve.interp_kind, nIters : int)
      : real * int =
    let
      fun loop (i, acc, nP) =
        if i >= nIters then (acc, nP)
        else
          let
            val c = YieldCurve.bootstrapProjection {
              id = "USD-IBOR3M-12P",
              currency = Money.usd,
              asOf = asOfDate,
              dayCount = dc365,
              interp = interp,
              discountCurve = oisCurve,
              helpers = projHelpers
            }
          in
            loop (i + 1, acc + YieldCurve.discountAtTime (c, 10.0), Vector.length (YieldCurve.pillars c))
          end
    in
      loop (0, 0.0, 0)
    end

  (* ---- Workload 2: ISDA CDS Bootstrap (5 Tenors) + SVI/SABR Calibration ---- *)

  fun runCdsBootstrapWork (discCurve : YieldCurve.t, nIters : int) : real * int =
    let
      val ({recoveryRate, quotes}, _) = SyntheticMarket.genCdsQuotes {
        asOf = asOfDate,
        calendar = BusinessCalendar.usFederal,
        tier = SyntheticMarket.TierBBB,
        jitterBps = 0.0
      } (Random.fromSeed 0w20260201)
      fun loop (i, acc, nK) =
        if i >= nIters then (acc, nK)
        else
          let
            val cc = CreditCurve.bootstrapCds {
              entityId = "BENCH-BBB",
              currency = Money.usd,
              asOf = asOfDate,
              recoveryRate = recoveryRate,
              discountCurve = discCurve,
              quotes = quotes
            }
          in
            loop (i + 1, acc + CreditCurve.survivalAtTime (cc, 5.0), Vector.length (CreditCurve.knots cc))
          end
    in
      loop (0, 0.0, 0)
    end

  fun runSviCalibrationWork (nIters : int) : real * real =
    let
      val fwd = 100.0
      val expiry = 1.0
      val trueSvi : VolSurface.svi_params = {
        a = 0.025, b = 0.14, rho = ~0.55, m = 0.02, sigma = 0.18
      }
      val strikes = Vector.tabulate (11, fn i => 80.0 + Real.fromInt i * 4.0)
      val vols = Vector.map (fn k =>
        let
          val lm = Math.ln (k / fwd)
          val w = VolSurface.sviTotalVariance trueSvi lm
        in
          Math.sqrt (w / expiry)
        end) strikes
      fun loop (i, maxRmse, accA) =
        if i >= nIters then (maxRmse, accA)
        else
          let
            val res = VolSurface.calibrateSviSlice {
              expiry = expiry,
              forward = fwd,
              strikes = strikes,
              blackVols = vols
            }
          in
            loop (i + 1, Real.max (maxRmse, #rmseVol res), accA + #a (#params res))
          end
    in
      loop (0, 0.0, 0.0)
    end

  fun runSabrCalibrationWork (nIters : int) : real * real =
    let
      val fwd = 1.08
      val expiry = 1.0
      val trueSabr : VolSurface.sabr_params = {
        alpha = 0.088, beta = 1.0, rho = ~0.22, nu = 0.42
      }
      val strikes = Vector.tabulate (9, fn i => 0.96 + Real.fromInt i * 0.03)
      val vols = Vector.map (fn k =>
        VolSurface.sabrImpliedVolBlack trueSabr {forward = fwd, strike = k, expiry = expiry}) strikes
      fun loop (i, maxRmse, accAlpha) =
        if i >= nIters then (maxRmse, accAlpha)
        else
          let
            val res = VolSurface.calibrateSabrSlice {
              expiry = expiry,
              forward = fwd,
              beta = 1.0,
              strikes = strikes,
              vols = vols,
              quoteType = VolSurface.LognormalBlack
            }
          in
            loop (i + 1, Real.max (maxRmse, #rmseVol res), accAlpha + #alpha (#params res))
          end
    in
      loop (0, 0.0, 0.0)
    end

  (* ---- Workload 3: Analytical Option Kernels (BSM, GK, Bachelier, Heston) ---- *)

  fun runBsmKernelWork (n : int) : real * int =
    let
      fun loop (i, acc, okCnt) =
        if i >= n then (acc, okCnt)
        else
          let
            val k = 80.0 + Real.fromInt (i mod 41)
            val vol = 0.14 + 0.02 * Real.fromInt (i mod 7)
            val t = 0.25 + 0.25 * Real.fromInt (i mod 8)
            val kind = if i mod 2 = 0 then Instrument.Call else Instrument.Put
            val g = Pricing.blackScholes {
              optionKind = kind, spot = 100.0, strike = k,
              rate = 0.045, divYield = 0.015, vol = vol, expiry = t
            }
            val ok = if Real.isFinite (#price g) andalso #price g >= 0.0 andalso #vega g >= 0.0 then 1 else 0
          in
            loop (i + 1, acc + #price g + #delta g, okCnt + ok)
          end
    in
      loop (0, 0.0, 0)
    end

  fun runGkKernelWork (n : int) : real * int =
    let
      fun loop (i, acc, okCnt) =
        if i >= n then (acc, okCnt)
        else
          let
            val k = 0.98 + 0.005 * Real.fromInt (i mod 41)
            val vol = 0.07 + 0.008 * Real.fromInt (i mod 6)
            val t = 0.25 + 0.25 * Real.fromInt (i mod 8)
            val kind = if i mod 2 = 0 then Instrument.Call else Instrument.Put
            val g = Pricing.garmanKohlhagen {
              optionKind = kind, spot = 1.08, strike = k,
              domRate = 0.045, forRate = 0.030, vol = vol, expiry = t
            }
            val ok = if Real.isFinite (#price g) andalso #price g >= 0.0 then 1 else 0
          in
            loop (i + 1, acc + #price g + #delta g, okCnt + ok)
          end
    in
      loop (0, 0.0, 0)
    end

  fun runBachelierKernelWork (n : int) : real * int =
    let
      fun loop (i, acc, okCnt) =
        if i >= n then (acc, okCnt)
        else
          let
            val fwd = ~0.005 + 0.002 * Real.fromInt (i mod 30)
            val k = fwd + (~0.010 + 0.001 * Real.fromInt (i mod 21))
            val nvol = 0.006 + 0.001 * Real.fromInt (i mod 6)
            val t = 0.5 + 0.5 * Real.fromInt (i mod 10)
            val kind = if i mod 2 = 0 then Instrument.Call else Instrument.Put
            val g = Pricing.bachelier {
              optionKind = kind, forward = fwd, strike = k,
              discountFactor = 0.96, normalVol = nvol, expiry = t
            }
            val ok = if Real.isFinite (#price g) andalso #price g >= 0.0 then 1 else 0
          in
            loop (i + 1, acc + #price g + #normalVega g, okCnt + ok)
          end
    in
      loop (0, 0.0, 0)
    end

  fun runHestonKernelWork (n : int) : real * int =
    let
      val hp : Pricing.heston_params = {
        v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.40, rho = ~0.65
      }
      fun loop (i, acc, okCnt) =
        if i >= n then (acc, okCnt)
        else
          let
            val k = 85.0 + 2.0 * Real.fromInt (i mod 16)
            val t = 0.5 + 0.5 * Real.fromInt (i mod 4)
            val kind = if i mod 2 = 0 then Instrument.Call else Instrument.Put
            val px = Pricing.hestonEuropean hp {
              optionKind = kind, spot = 100.0, strike = k,
              rate = 0.045, divYield = 0.01, expiry = t
            }
            val ok = if Real.isFinite px andalso px >= 0.0 then 1 else 0
          in
            loop (i + 1, acc + px, okCnt + ok)
          end
    in
      loop (0, 0.0, 0)
    end

  (* ---- Workload 4: 1D Crank-Nicolson-Rannacher-PSOR PDE (200 x 100) ---- *)

  fun runPdeAmericanPutWork (market : Market.t, fixings : Market.fixings,
                             pdeCfg : Pricing.pde_config, nSolves : int)
      : real * real * real =
    let
      val d1y = ymd (2027, 1, 5)
      val env = {market = market, fixings = fixings, reportingCurrency = Money.usd}
      val amerPut = Instrument.EquityOption {
        ticker = "AAPL",
        optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = #timeSteps pdeCfg},
        barrier = NONE,
        asian = NONE,
        contracts = 1.0,
        strike = 210.0,
        expiryDate = d1y,
        settlementDate = d1y
      }
      val euroPut = Instrument.EquityOption {
        ticker = "AAPL",
        optionKind = Instrument.Put,
        exercise = Instrument.EuropeanExercise,
        barrier = NONE,
        asian = NONE,
        contracts = 1.0,
        strike = 210.0,
        expiryDate = d1y,
        settlementDate = d1y
      }
      val euroPx = #amount (#npv (Pricing.priceInstrument Pricing.Analytical env euroPut))
      fun loop (i, acc, lastPx) =
        if i >= nSolves then (lastPx, euroPx, acc)
        else
          let
            val v = Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env amerPut
            val px = #amount (#npv v)
          in
            loop (i + 1, acc + px, px)
          end
    in
      loop (0, 0.0, 0.0)
    end

  (* ---- Workload 5: Multi-Asset Correlated Monte Carlo (4096 Antithetic Paths) ---- *)

  fun runMcSimulateWork (market : Market.t, nPaths : int, maxStepsPerYear : int)
      : int * int * real =
    let
      val d1y = ymd (2027, 1, 5)
      val grid = MonteCarlo.buildTimeGrid {
        asOf = asOfDate,
        horizon = d1y,
        requiredDates = Vector.fromList [d1y],
        maxStepsPerYear = maxStepsPerYear
      }
      val deps = Money.idsFromList [
        Money.YieldCurveId "USD-SOFR",
        Money.YieldCurveId "EUR-ESTR",
        Money.FxSpotId (Money.eur, Money.usd),
        Money.EquitySpotId "SPX",
        Money.EquitySpotId "AAPL",
        Money.EquitySpotId "SX5E",
        Money.CorrelationMatrixId
      ]
      val cfg : MonteCarlo.config = {
        numPaths = nPaths,
        antithetic = true,
        seed = 0w20261405,
        timeGrid = SOME grid,
        maxStepsPerYear = maxStepsPerYear,
        model = MonteCarlo.defaultModelSpec
      }
      val cube = MonteCarlo.simulate cfg {
        market = market,
        dependencies = deps,
        dates = grid
      }
      val nSteps = Vector.length (MonteCarlo.cubeDates cube)
      val lastStep = nSteps - 1
      val pCount = MonteCarlo.cubePaths cube
      fun sumSpx (p, acc) =
        if p >= pCount then acc
        else sumSpx (p + 1, acc + MonteCarlo.equitySpotAt cube {
          ticker = "SPX", stepIdx = lastStep, pathIdx = p
        })
      val avgSpx = sumSpx (0, 0.0) / Real.fromInt pCount
    in
      (pCount, nSteps, avgSpx)
    end

  fun runMcPriceContractWork (market : Market.t, fixings : Market.fixings, nPaths : int, maxStepsPerYear : int)
      : MonteCarlo.mc_estimate =
    let
      val d1y = ymd (2027, 1, 5)
      val basketInst = Instrument.EquityBasketOption {
        tickers = Vector.fromList ["SPX", "AAPL"],
        payoff = Instrument.WeightedSumBasket (Vector.fromList [0.01, 0.25]),
        optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        currency = Money.usd,
        notional = 100.0,
        strike = 106.5,
        expiryDate = d1y,
        settlementDate = d1y
      }
      val c = Instrument.toContract {asOf = asOfDate, market = market, fixings = fixings} basketInst
      val cfg : MonteCarlo.config = {
        numPaths = nPaths,
        antithetic = true,
        seed = 0w20261406,
        timeGrid = NONE,
        maxStepsPerYear = maxStepsPerYear,
        model = MonteCarlo.defaultModelSpec
      }
    in
      MonteCarlo.priceContract cfg {
        market = market,
        fixings = fixings,
        reportingCurrency = Money.usd,
        contract = c
      }
    end

  (* ---- Workload 6: Portfolio XVA (FullLinearXva, Multi-Currency, CSA MPoR) ---- *)

  fun buildXvaFixture (market : Market.t) : Legal.book * Instrument.portfolio =
    let
      val eff = ymd (2020, 1, 1)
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
      val b5 = Legal.withMasterAgreement (b4, {
        id = "ISDA-ACME", version = Legal.Isda2002,
        partyA = "US", partyB = "ACME",
        effectiveDate = eff, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })
      val b6 = Legal.withMasterAgreement (b5, {
        id = "ISDA-EUROFIN", version = Legal.Isda2002,
        partyA = "US", partyB = "EUROFIN",
        effectiveDate = eff, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })
      val b7 = Legal.withMasterAgreement (b6, {
        id = "ISDA-HY-UNENF", version = Legal.Isda1992,
        partyA = "US", partyB = "HYCORP",
        effectiveDate = eff, terminationDate = NONE,
        closeOutNettingEnforceable = false, eligibleProducts = NONE
      })
      val b8 = Legal.withCsa (b7, {
        id = "CSA-ACME-VM", masterAgreementId = "ISDA-ACME",
        effectiveDate = eff, terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-SOFR",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 0.0, thresholdOwn = 0.0,
        mtaCpty = 50000.0, mtaOwn = 50000.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      })
      val lb = Legal.withCsa (b8, {
        id = "CSA-EURO-ASYM", masterAgreementId = "ISDA-EUROFIN",
        effectiveDate = eff, terminationDate = NONE,
        baseCurrency = Money.eur, collateralCurveId = "EUR-ESTR",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 250000.0, thresholdOwn = 500000.0,
        mtaCpty = 50000.0, mtaOwn = 50000.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.target2, eligibleProducts = NONE
      })

      val d1y = ymd (2027, 1, 5)
      val d2y = ymd (2028, 1, 5)
      val d3y = ymd (2029, 1, 5)
      val d4y = ymd (2030, 1, 5)
      val d5y = ymd (2031, 1, 5)
      val fwdEurUsd1y = Market.fxForward (market, Money.eur, Money.usd, d1y)
      val fwdUsdJpy2y = Market.fxForward (market, Money.usd, Money.jpy, d2y)

      val trades : Instrument.trade list = [
        (* Netting Set 1: ACME under ISDA 2002 + 10d MPoR USD VM CSA *)
        {id = "XVA-ACME-SW5Y",
         instrument = makeUsdParSwap (market, d5y, 10000000.0, Instrument.PayFixed, 0.0),
         ourParty = "US", counterparty = "ACME", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-ACME", csaId = SOME "CSA-ACME-VM", book = SOME "RATES"},
        {id = "XVA-ACME-SW3Y",
         instrument = makeUsdParSwap (market, d3y, 8000000.0, Instrument.ReceiveFixed, 0.001),
         ourParty = "US", counterparty = "ACME", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-ACME", csaId = SOME "CSA-ACME-VM", book = SOME "RATES"},
        {id = "XVA-ACME-FXFWD",
         instrument = Instrument.FxForward {
           baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 3000000.0,
           strike = fwdEurUsd1y, deliveryDate = d1y, settlementCcy = NONE
         },
         ourParty = "US", counterparty = "ACME", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-ACME", csaId = SOME "CSA-ACME-VM", book = SOME "FX"},
        {id = "XVA-ACME-AAPL",
         instrument = Instrument.EquityOption {
           ticker = "AAPL", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
           barrier = NONE, asian = NONE, contracts = 1500.0, strike = 210.0,
           expiryDate = d2y, settlementDate = d2y
         },
         ourParty = "US", counterparty = "ACME", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-ACME", csaId = SOME "CSA-ACME-VM", book = SOME "EQ"},

        (* Netting Set 2: EUROFIN under ISDA 2002 + asymmetric threshold 10d MPoR EUR CSA *)
        {id = "XVA-EURO-SW4Y",
         instrument = makeEurParSwap (market, d4y, 9000000.0, Instrument.ReceiveFixed, 0.0015),
         ourParty = "US", counterparty = "EUROFIN", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-EUROFIN", csaId = SOME "CSA-EURO-ASYM", book = SOME "RATES"},
        {id = "XVA-EURO-SW2Y",
         instrument = makeEurParSwap (market, d2y, 6000000.0, Instrument.PayFixed, 0.0),
         ourParty = "US", counterparty = "EUROFIN", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-EUROFIN", csaId = SOME "CSA-EURO-ASYM", book = SOME "RATES"},
        {id = "XVA-EURO-FXOPT",
         instrument = Instrument.FxOption {
           baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
           optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
           barrier = NONE, notionalBase = 2500000.0, strike = fwdEurUsd1y,
           expiryDate = d1y, deliveryDate = d1y
         },
         ourParty = "US", counterparty = "EUROFIN", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-EUROFIN", csaId = SOME "CSA-EURO-ASYM", book = SOME "FX"},
        {id = "XVA-EURO-SX5E",
         instrument = Instrument.EquityOption {
           ticker = "SX5E", optionKind = Instrument.Put, exercise = Instrument.EuropeanExercise,
           barrier = NONE, asian = NONE, contracts = 80.0, strike = 5000.0,
           expiryDate = d2y, settlementDate = d2y
         },
         ourParty = "US", counterparty = "EUROFIN", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-EUROFIN", csaId = SOME "CSA-EURO-ASYM", book = SOME "EQ"},

        (* Unnetted Counterparty: HYCORP under unenforceable 1992 MA -> 2 singleton sets *)
        {id = "XVA-HY-SW3Y",
         instrument = makeUsdParSwap (market, d3y, 5000000.0, Instrument.PayFixed, ~0.002),
         ourParty = "US", counterparty = "HYCORP", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-HY-UNENF", csaId = NONE, book = SOME "RATES"},
        {id = "XVA-HY-USDJPY",
         instrument = Instrument.FxForward {
           baseCcy = Money.usd, quoteCcy = Money.jpy, notionalBase = 2000000.0,
           strike = fwdUsdJpy2y, deliveryDate = d2y, settlementCcy = NONE
         },
         ourParty = "US", counterparty = "HYCORP", tradeDate = asOfDate,
         masterAgreementId = SOME "ISDA-HY-UNENF", csaId = NONE, book = SOME "FX"}
      ]
      val pf : Instrument.portfolio = {
        id = "MULTI-CCY-XVA-10T",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList trades
      }
    in
      (lb, pf)
    end

  fun runPortfolioXvaWork (market : Market.t, fixings : Market.fixings,
                           lb : Legal.book, pf : Instrument.portfolio,
                           nPaths : int, maxStepsPerYear : int) : Xva.portfolio_xva_report =
    let
      val cfg : Xva.config = {
        mode = Xva.FullLinearXva,
        mc = {
          numPaths = nPaths,
          antithetic = true,
          seed = 0w20261407,
          timeGrid = NONE,
          maxStepsPerYear = maxStepsPerYear,
          model = MonteCarlo.defaultModelSpec
        },
        pfeQuantile1 = 0.95,
        pfeQuantile2 = 0.99,
        mvaInitialMarginQuantile = 0.99,
        wrongWayCorrelation = true
      }
    in
      Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} pf
    end

  (* ---- Workload 7: Incremental Risk Bump-and-Reprice Cache Speedup (20 Trades) ---- *)

  fun buildTwentyTradePortfolio (market : Market.t, includePdeTrades : bool) : Instrument.portfolio =
    let
      val d1y = ymd (2027, 1, 5)
      val d3y = ymd (2029, 1, 5)
      val d5y = ymd (2031, 1, 5)
      val d7y = ymd (2033, 1, 5)
      val d10y = ymd (2036, 1, 5)

      fun mkBond (ccy, discId, cal, dc, mat, coupon, notional) =
        Instrument.Bond {
          currency = ccy,
          notional = notional,
          issueDate = asOfDate,
          maturityDate = mat,
          discountCurveId = discId,
          issuerEntityId = NONE,
          coupon = Instrument.FixedCouponBond {
            couponRate = coupon,
            schedule = makeSchedule (asOfDate, mat, BusinessCalendar.TenorMonths 6, cal),
            dayCount = dc
          }
        }

      fun mkTrade (tid, cpty, inst) : Instrument.trade = {
        id = tid,
        instrument = inst,
        ourParty = "US",
        counterparty = cpty,
        tradeDate = asOfDate,
        masterAgreementId = NONE,
        csaId = NONE,
        book = SOME "DESK"
      }

      val aaplOpt = Instrument.EquityOption {
        ticker = "AAPL",
        optionKind = Instrument.Put,
        exercise = if includePdeTrades then Instrument.AmericanExercise {gridSteps = 100}
                   else Instrument.EuropeanExercise,
        barrier = NONE,
        asian = NONE,
        contracts = 250.0,
        strike = 210.0,
        expiryDate = d1y,
        settlementDate = d1y
      }
      val sx5eOpt = Instrument.EquityOption {
        ticker = "SX5E",
        optionKind = Instrument.Put,
        exercise = if includePdeTrades then Instrument.AmericanExercise {gridSteps = 100}
                   else Instrument.EuropeanExercise,
        barrier = NONE,
        asian = NONE,
        contracts = 40.0,
        strike = 4950.0,
        expiryDate = d1y,
        settlementDate = d1y
      }
      val ukxOpt = Instrument.EquityOption {
        ticker = "UKX",
        optionKind = Instrument.Put,
        exercise = if includePdeTrades then Instrument.AmericanExercise {gridSteps = 100}
                   else Instrument.EuropeanExercise,
        barrier = NONE,
        asian = NONE,
        contracts = 20.0,
        strike = 8250.0,
        expiryDate = d1y,
        settlementDate = d1y
      }
      val eurUsdOpt = Instrument.FxOption {
        baseCcy = Money.eur,
        quoteCcy = Money.usd,
        volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        barrier = NONE,
        notionalBase = 1500000.0,
        strike = 1.09,
        expiryDate = d1y,
        deliveryDate = d1y
      }

      val trades : Instrument.trade list = [
        (* 6 USD trades *)
        mkTrade ("T01-USD-IRS-5Y", "ACME",
          makeUsdParSwap (market, d5y, 10000000.0, Instrument.PayFixed, 0.001)),
        mkTrade ("T02-USD-IRS-10Y", "ACME",
          makeUsdParSwap (market, d10y, 7000000.0, Instrument.ReceiveFixed, ~0.001)),
        mkTrade ("T03-USD-BOND-7Y", "ACME",
          mkBond (Money.usd, "USD-SOFR", BusinessCalendar.usFederal, BusinessCalendar.ActActIsda, d7y, 0.045, 5000000.0)),
        mkTrade ("T04-USD-CDS-ACME", "EUROFIN",
          Instrument.CreditDefaultSwap {
            referenceEntityId = "ACME-CORP", currency = Money.usd,
            side = Instrument.ProtectionBuyer, notional = 5000000.0,
            runningCouponBps = 100.0,
            schedule = makeSchedule (asOfDate, d5y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
            dayCount = BusinessCalendar.Act360,
            discountCurveId = "USD-SOFR",
            upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
          }),
        mkTrade ("T05-USD-SPX-CALL", "ACME",
          Instrument.EquityOption {
            ticker = "SPX", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
            barrier = NONE, asian = NONE, contracts = 25.0, strike = 5450.0,
            expiryDate = d1y, settlementDate = d1y
          }),
        mkTrade ("T06-USD-AAPL-OPT", "ACME", aaplOpt),

        (* 5 EUR trades *)
        mkTrade ("T07-EUR-IRS-3Y", "EUROFIN",
          makeEurParSwap (market, d3y, 8000000.0, Instrument.ReceiveFixed, 0.001)),
        mkTrade ("T08-EUR-IRS-7Y", "EUROFIN",
          makeEurParSwap (market, d7y, 6000000.0, Instrument.PayFixed, 0.0)),
        mkTrade ("T09-EUR-BOND-5Y", "EUROFIN",
          mkBond (Money.eur, "EUR-ESTR", BusinessCalendar.target2, BusinessCalendar.ActActIsda, d5y, 0.032, 4000000.0)),
        mkTrade ("T10-EUR-SX5E-PUT", "EUROFIN", sx5eOpt),
        mkTrade ("T11-FX-EURUSD-FWD", "EUROFIN",
          Instrument.FxForward {
            baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 3000000.0,
            strike = 1.09, deliveryDate = d1y, settlementCcy = NONE
          }),

        (* 5 GBP trades *)
        mkTrade ("T12-GBP-BOND-5Y", "BRIT",
          mkBond (Money.gbp, "GBP-SONIA", BusinessCalendar.ukLondon, BusinessCalendar.Act365Fixed, d5y, 0.044, 3000000.0)),
        mkTrade ("T13-GBP-BOND-10Y", "BRIT",
          mkBond (Money.gbp, "GBP-SONIA", BusinessCalendar.ukLondon, BusinessCalendar.Act365Fixed, d10y, 0.042, 2500000.0)),
        mkTrade ("T14-GBP-CDS-BRIT", "EUROFIN",
          Instrument.CreditDefaultSwap {
            referenceEntityId = "BRIT-IND", currency = Money.gbp,
            side = Instrument.ProtectionSeller, notional = 4000000.0,
            runningCouponBps = 500.0,
            schedule = makeSchedule (asOfDate, d5y, BusinessCalendar.TenorMonths 3, BusinessCalendar.ukLondon),
            dayCount = BusinessCalendar.Act360,
            discountCurveId = "GBP-SONIA",
            upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
          }),
        mkTrade ("T15-GBP-UKX-OPT", "BRIT", ukxOpt),
        mkTrade ("T16-FX-GBPUSD-OPT", "BRIT",
          Instrument.FxOption {
            baseCcy = Money.gbp, quoteCcy = Money.usd, volSurfaceId = "GBPUSD-VOL",
            optionKind = Instrument.Put, exercise = Instrument.EuropeanExercise,
            barrier = NONE, notionalBase = 2000000.0, strike = 1.26,
            expiryDate = d1y, deliveryDate = d1y
          }),

        (* 4 JPY & cross-FX trades *)
        mkTrade ("T17-JPY-BOND-5Y", "TOKYO",
          mkBond (Money.jpy, "JPY-TONA", BusinessCalendar.jpTokyo, BusinessCalendar.Act365Fixed, d5y, 0.010, 500000000.0)),
        mkTrade ("T18-JPY-NKY-CALL", "TOKYO",
          Instrument.EquityOption {
            ticker = "NKY", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
            barrier = NONE, asian = NONE, contracts = 10.0, strike = 39500.0,
            expiryDate = d1y, settlementDate = d1y
          }),
        mkTrade ("T19-FX-USDJPY-FWD", "TOKYO",
          Instrument.FxForward {
            baseCcy = Money.usd, quoteCcy = Money.jpy, notionalBase = 2500000.0,
            strike = 148.0, deliveryDate = d1y, settlementCcy = NONE
          }),
        mkTrade ("T20-FX-EURUSD-OPT", "EUROFIN", eurUsdOpt)
      ]
    in
      {
        id = "DESK-20T-MULTICCY",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList trades
      }
    end

  fun benchRiskFactorPack (market : Market.t) : Money.risk_factor_key list =
    let
      val isKeyRateTenor = fn t => t = "1Y" orelse t = "5Y"
      val isGbpJpyTenor = fn t =>
        t = "1Y" orelse t = "3Y" orelse t = "5Y" orelse t = "7Y" orelse t = "10Y"
    in
      List.filter (fn fk =>
        case fk of
          Money.CorrelationFactor _ => false
        | Money.RatePillar {curveId, tenor} =>
            if curveId = "GBP-SONIA" orelse curveId = "JPY-TONA" then isGbpJpyTenor tenor
            else isKeyRateTenor tenor
        | _ => true) (Market.riskFactors market)
    end

  (* Naive uncached full-recompute baseline: bumps every factor in `factors` and
     reprices ALL trades in `pf` without dependency filtering or valuation_cache. *)
  fun runUncachedForwardSweep (
      meth : Pricing.method,
      bumps : Risk.bump_config,
      market : Market.t,
      fixings : Market.fixings,
      pf : Instrument.portfolio,
      factors : Money.risk_factor_key list
    ) : real vector =
    let
      val baseVal =
        #amount (#totalNpv (Xva.valuePortfolioFairValue meth {market = market, fixings = fixings} pf))

      fun bumpFor (fk : Money.risk_factor_key) : Market.bump_value * real =
        case fk of
          Money.RatePillar _ =>
            (Market.ShiftAbsolute (#rateBumpBps bumps * 1.0e~4), #rateBumpBps bumps)
        | Money.CreditPillar _ =>
            (Market.ShiftAbsolute (#creditBumpBps bumps * 1.0e~4), #creditBumpBps bumps)
        | Money.FxSpotFactor {base, quote} =>
            let val s0 = Market.fxSpot (market, base, quote)
            in (Market.ShiftRelative (#fxSpotPct bumps), s0 * #fxSpotPct bumps) end
        | Money.EquitySpotFactor {ticker} =>
            let val s0 = #spot (Market.equity (market, ticker))
            in (Market.ShiftRelative (#equitySpotPct bumps), s0 * #equitySpotPct bumps) end
        | Money.DividendFactor _ =>
            (Market.ShiftAbsolute 1.0e~4, 1.0)
        | Money.VolFactor _ =>
            (Market.ShiftAbsolute (#volShiftAbs bumps), #volShiftAbs bumps / 0.01)
        | Money.CorrelationFactor _ =>
            (Market.ShiftAbsolute (#correlationShift bumps), #correlationShift bumps / 0.01)

      fun evalOne fk =
        let
          val (bVal, sc) = bumpFor fk
          val (mUp, _) = Market.applyBump (market, (fk, bVal))
          val vUp =
            #amount (#totalNpv (Xva.valuePortfolioFairValue meth {market = mUp, fixings = fixings} pf))
        in
          (vUp - baseVal) / sc
        end
    in
      Vector.fromList (List.map evalOne factors)
    end

  fun maxSensitivityDiff (uncached : real vector, cached : Risk.sensitivity vector) : real =
    let
      val n = Vector.length uncached
      val () =
        if n <> Vector.length cached then raise Fail "sensitivity length mismatch"
        else ()
      fun go (i, maxD) =
        if i >= n then maxD
        else
          let
            val d = Real.abs (Vector.sub (uncached, i) - #value (Vector.sub (cached, i)))
          in
            go (i + 1, Real.max (maxD, d))
          end
    in
      go (0, 0.0)
    end

  val forwardSweepBumps : Risk.bump_config = {
    scheme = Risk.ForwardDiff,
    rateBumpBps = 1.0,
    creditBumpBps = 1.0,
    fxSpotPct = 0.01,
    equitySpotPct = 0.01,
    volShiftAbs = 0.01,
    correlationShift = 0.01,
    thetaDays = 0
  }

  (* ---- Fast Smoke Tests (Default Mode for `make test-lib`, < 2s) ---- *)

  fun smokeMultiCurveBootstrap () : unit =
    let
      val (oisHs, projHs) = buildTwelvePillarHelpers ()
      val (oisC, accOis, nOis) = runOisBootstrapWork (oisHs, YieldCurve.LogLinearDiscount, 1)
      val (accProj, nProj) = runProjBootstrapWork (oisC, projHs, YieldCurve.LogLinearDiscount, 1)
    in
      check ("curves/ois+ibor 12-pillar bootstrap smoke produces 12 pillars and valid DFs",
        List.length oisHs = 12 andalso List.length projHs = 12
        andalso nOis = 12 andalso nProj = 12
        andalso accOis > 0.3 andalso accOis < 0.9
        andalso accProj > 0.3 andalso accProj < 0.9)
    end

  fun smokeCdsAndVolCalib () : unit =
    let
      val {market, ...} = getStdEnv ()
      val discUsd = Market.yieldCurve (market, "USD-SOFR")
      val (s5y, nKnots) = runCdsBootstrapWork (discUsd, 1)
      val (sviRmse, sviA) = runSviCalibrationWork 1
      val (sabrRmse, sabrAlpha) = runSabrCalibrationWork 1
    in
      check ("credit+vol/cds-5tenor + svi + sabr calibration smoke accurate",
        nKnots = 5 andalso s5y > 0.5 andalso s5y < 1.0
        andalso sviRmse < 5.0e~4 andalso Real.isFinite sviA
        andalso sabrRmse < 5.0e~4 andalso sabrAlpha > 0.0)
    end

  fun smokeAnalyticalKernels () : unit =
    let
      val (accBsm, okBsm) = runBsmKernelWork 50
      val (accGk, okGk) = runGkKernelWork 50
      val (accBach, okBach) = runBachelierKernelWork 50
      val (accHest, okHest) = runHestonKernelWork 2
    in
      check ("pricing/analytical kernels (BSM, GK, Bachelier, Heston Fourier) smoke exact",
        okBsm = 50 andalso Real.isFinite accBsm andalso accBsm > 0.0
        andalso okGk = 50 andalso Real.isFinite accGk andalso accGk > 0.0
        andalso okBach = 50 andalso Real.isFinite accBach andalso accBach > 0.0
        andalso okHest = 2 andalso Real.isFinite accHest andalso accHest > 0.0)
    end

  fun smokePde1dAmerican () : unit =
    let
      val {market, fixings} = getStdEnv ()
      val smokePdeCfg : Pricing.pde_config = {
        spaceNodes = 60, timeSteps = 30, rannacherSteps = 4, stdDevs = 6.0
      }
      val (amerPx, euroPx, _) = runPdeAmericanPutWork (market, fixings, smokePdeCfg, 1)
    in
      check ("pricing/pde1d American put smoke finite with positive early-exercise premium",
        Real.isFinite amerPx andalso Real.isFinite euroPx
        andalso amerPx > euroPx andalso amerPx > 10.0)
    end

  fun smokeMonteCarlo () : unit =
    let
      val {market, fixings} = getStdEnv ()
      val (pCnt, nSteps, avgSpx) = runMcSimulateWork (market, 128, 4)
      val est = runMcPriceContractWork (market, fixings, 128, 4)
    in
      check ("mc/multi-asset simulate + priceContract smoke produces valid finite estimates",
        pCnt = 128 andalso nSteps >= 5
        andalso Real.isFinite avgSpx andalso avgSpx > 3000.0 andalso avgSpx < 9000.0
        andalso #effectivePaths est = 128
        andalso Real.isFinite (#amount (#mean est)) andalso #amount (#mean est) > 0.0
        andalso Real.isFinite (#stdError est) andalso #stdError est > 0.0)
    end

  fun smokePortfolioXva () : unit =
    let
      val {market, fixings} = getStdEnv ()
      val (lb, pf) = buildXvaFixture market
      val rep = runPortfolioXvaWork (market, fixings, lb, pf, 64, 4)
      val tot = #totals rep
    in
      check ("xva/full-linear-xva multi-currency multi-netting-set CSA MPoR smoke valid",
        Vector.length (#nettingSets rep) = 4
        andalso Real.isFinite (#baseFairValue tot)
        andalso Real.isFinite (#adjustedValue tot)
        andalso #cva tot < 0.0
        andalso #dva tot >= 0.0
        andalso #fca tot <= 0.0
        andalso #nettingBenefitRatio rep > 0.0)
    end

  fun smokeRiskCacheSpeedup () : unit =
    let
      val {market, fixings} = getStdEnv ()
      val pf = buildTwentyTradePortfolio (market, false)
      val smokeFactors = [
        Money.RatePillar {curveId = "GBP-SONIA", tenor = "5Y"},
        Money.RatePillar {curveId = "JPY-TONA", tenor = "5Y"},
        Money.CreditPillar {entityId = "ACME-CORP", tenor = "5Y"},
        Money.CreditPillar {entityId = "SOV-AAA", tenor = "5Y"},
        Money.CreditPillar {entityId = "HIGH-YIELD", tenor = "5Y"},
        Money.FxSpotFactor {base = Money.eur, quote = Money.usd},
        Money.EquitySpotFactor {ticker = "AAPL"},
        Money.VolFactor {surfaceId = "USD-SWPT-VOL", expiry = "ALL", strikeOrDelta = "ALL"}
      ]
      val uncached =
        runUncachedForwardSweep (Pricing.Analytical, forwardSweepBumps, market, fixings, pf, smokeFactors)
      val cache = Risk.newCache ()
      val cached = Risk.fairValueSensitivities {
        cache = SOME cache,
        method = Pricing.Analytical,
        bumps = forwardSweepBumps,
        factors = SOME smokeFactors
      } {market = market, fixings = fixings} pf
      val stats = Risk.cacheStats cache
      val maxDiff = maxSensitivityDiff (uncached, cached)
    in
      check ("risk/valuation_cache bump sweep hits cache, skips irrelevant rebuilds, and matches uncached",
        Vector.length (#trades pf) = 20
        andalso #tradeHits stats > 0
        andalso #tradeMisses stats > 0
        andalso #curveRebuildsSaved stats >= 3
        andalso maxDiff < 1.0e~9)
    end

  val tests =
    Test.describe "finance/bench"
      [Test.it "curves/multi-curve-12p-bootstrap" smokeMultiCurveBootstrap,
       Test.it "credit-vol/cds-svi-sabr-calibration" smokeCdsAndVolCalib,
       Test.it "pricing/analytical-kernels" smokeAnalyticalKernels,
       Test.it "pricing/pde1d-american-put" smokePde1dAmerican,
       Test.it "mc/multi-asset-correlated" smokeMonteCarlo,
       Test.it "xva/portfolio-full-linear-csa-mpor" smokePortfolioXva,
       Test.it "risk/incremental-bump-cache" smokeRiskCacheSpeedup]

  (* ---- Full -O2 Benchmark Mode (`--bench`) ---- *)

  fun benchMultiCurveBootstrap () : real =
    let
      val (oisHs, projHs) = buildTwelvePillarHelpers ()
      val nOis = 10
      val nProj = 5
      val ((oisC, accOis, pOis), oisMs) =
        timeMs (fn () => runOisBootstrapWork (oisHs, YieldCurve.MonotonePchipZero, nOis))
      val () = if pOis = 12 andalso accOis > 0.0 then () else raise Fail "ois bootstrap error"
      val ((accProj, pProj), projMs) =
        timeMs (fn () => runProjBootstrapWork (oisC, projHs, YieldCurve.MonotonePchipZero, nProj))
      val () = if pProj = 12 andalso accProj > 0.0 then () else raise Fail "proj bootstrap error"
    in
      printMdRow ("1a. curves/ois-bootstrap (PCHIP)",
                  Int.toString nOis ^ " x 12 pillars",
                  oisMs,
                  fmtRate (ratePerSec (Real.fromInt nOis, oisMs), "crv"),
                  fmt 2 (oisMs / Real.fromInt nOis) ^ " ms/curve, 10Y DF=" ^ fmt 4 (accOis / Real.fromInt nOis));
      printMdRow ("1b. curves/ibor-projection-bootstrap",
                  Int.toString nProj ^ " x 12 pillars",
                  projMs,
                  fmtRate (ratePerSec (Real.fromInt nProj, projMs), "crv"),
                  fmt 2 (projMs / Real.fromInt nProj) ^ " ms/curve, 10Y DF=" ^ fmt 4 (accProj / Real.fromInt nProj));
      oisMs + projMs
    end

  fun benchCdsAndVolCalib (market : Market.t) : real =
    let
      val discUsd = Market.yieldCurve (market, "USD-SOFR")
      val nCds = 40
      val nSvi = 15
      val nSabr = 25
      val ((accCds, nKnots), cdsMs) = timeMs (fn () => runCdsBootstrapWork (discUsd, nCds))
      val () = if nKnots = 5 andalso accCds > 0.0 then () else raise Fail "cds bootstrap error"
      val ((sviRmse, _), sviMs) = timeMs (fn () => runSviCalibrationWork nSvi)
      val () = if sviRmse < 5.0e~4 then () else raise Fail "svi rmse error"
      val ((sabrRmse, _), sabrMs) = timeMs (fn () => runSabrCalibrationWork nSabr)
      val () = if sabrRmse < 5.0e~4 then () else raise Fail "sabr rmse error"
    in
      printMdRow ("2a. credit/isda-cds-bootstrap",
                  Int.toString nCds ^ " x 5 tenors",
                  cdsMs,
                  fmtRate (ratePerSec (Real.fromInt nCds, cdsMs), "crv"),
                  fmt 2 (cdsMs / Real.fromInt nCds) ^ " ms/curve, 5Y S=" ^ fmt 4 (accCds / Real.fromInt nCds));
      printMdRow ("2b. vol/calibrateSviSlice (11 strikes)",
                  Int.toString nSvi ^ " slices",
                  sviMs,
                  fmtRate (ratePerSec (Real.fromInt nSvi, sviMs), "slc"),
                  fmt 2 (sviMs / Real.fromInt nSvi) ^ " ms/slice, RMSE=" ^ fmt 6 sviRmse);
      printMdRow ("2c. vol/calibrateSabrSlice (9 strikes)",
                  Int.toString nSabr ^ " slices",
                  sabrMs,
                  fmtRate (ratePerSec (Real.fromInt nSabr, sabrMs), "slc"),
                  fmt 2 (sabrMs / Real.fromInt nSabr) ^ " ms/slice, RMSE=" ^ fmt 6 sabrRmse);
      cdsMs + sviMs + sabrMs
    end

  fun benchAnalyticalKernels () : real =
    let
      val nBsm = 20000
      val nGk = 20000
      val nBach = 20000
      val nHest = 200
      val ((accBsm, okBsm), bsmMs) = timeMs (fn () => runBsmKernelWork nBsm)
      val () = if okBsm = nBsm andalso Real.isFinite accBsm then () else raise Fail "bsm kernel error"
      val ((accGk, okGk), gkMs) = timeMs (fn () => runGkKernelWork nGk)
      val () = if okGk = nGk andalso Real.isFinite accGk then () else raise Fail "gk kernel error"
      val ((accBach, okBach), bachMs) = timeMs (fn () => runBachelierKernelWork nBach)
      val () = if okBach = nBach andalso Real.isFinite accBach then () else raise Fail "bachelier kernel error"
      val ((accHest, okHest), hestMs) = timeMs (fn () => runHestonKernelWork nHest)
      val () = if okHest = nHest andalso Real.isFinite accHest then () else raise Fail "heston kernel error"
    in
      printMdRow ("3a. pricing/blackScholes (price+Greeks)",
                  "20,000 options",
                  bsmMs,
                  fmtRate (ratePerSec (Real.fromInt nBsm, bsmMs), "opt"),
                  "100% finite, mean=" ^ fmt 2 (accBsm / Real.fromInt nBsm));
      printMdRow ("3b. pricing/garmanKohlhagen (FX Greeks)",
                  "20,000 options",
                  gkMs,
                  fmtRate (ratePerSec (Real.fromInt nGk, gkMs), "opt"),
                  "100% finite, mean=" ^ fmt 4 (accGk / Real.fromInt nGk));
      printMdRow ("3c. pricing/bachelier (normal rates)",
                  "20,000 options",
                  bachMs,
                  fmtRate (ratePerSec (Real.fromInt nBach, bachMs), "opt"),
                  "neg+pos strikes, mean=" ^ fmt 4 (accBach / Real.fromInt nBach));
      printMdRow ("3d. pricing/hestonEuropean (Little-Trap)",
                  "200 Fourier opts",
                  hestMs,
                  fmtRate (ratePerSec (Real.fromInt nHest, hestMs), "opt"),
                  fmt 2 (hestMs / Real.fromInt nHest) ^ " ms/opt, mean=" ^ fmt 2 (accHest / Real.fromInt nHest));
      bsmMs + gkMs + bachMs + hestMs
    end

  fun benchPde1d (market : Market.t, fixings : Market.fixings) : real =
    let
      val nSolves = 5
      val pdeCfg : Pricing.pde_config = {
        spaceNodes = 200, timeSteps = 100, rannacherSteps = 4, stdDevs = 6.0
      }
      val ((amerPx, euroPx, _), pdeMs) = timeMs (fn () => runPdeAmericanPutWork (market, fixings, pdeCfg, nSolves))
      val () = if Real.isFinite amerPx andalso amerPx > euroPx then () else raise Fail "pde1d american put error"
      val totalCells = Real.fromInt (nSolves * 200 * 100)
    in
      printMdRow ("4. pricing/pde1d CN-Rannacher-PSOR Put",
                  Int.toString nSolves ^ " x (200x100 grid)",
                  pdeMs,
                  fmtRate (ratePerSec (totalCells, pdeMs), "cell"),
                  fmt 2 (pdeMs / Real.fromInt nSolves) ^ " ms/solve, Amer=" ^ fmt 3 amerPx
                  ^ " > Euro=" ^ fmt 3 euroPx);
      pdeMs
    end

  fun benchMonteCarlo (market : Market.t, fixings : Market.fixings) : real =
    let
      val nPaths = 4096
      val ((pCnt, nSteps, avgSpx), simMs) = timeMs (fn () => runMcSimulateWork (market, nPaths, 12))
      val () = if pCnt = nPaths andalso Real.isFinite avgSpx then () else raise Fail "mc simulate error"
      val (est, prMs) = timeMs (fn () => runMcPriceContractWork (market, fixings, nPaths, 4))
      val () =
        if #effectivePaths est = nPaths andalso Real.isFinite (#amount (#mean est))
           andalso #stdError est > 0.0 then ()
        else raise Fail "mc priceContract error"
    in
      printMdRow ("5a. mc/simulate (HW1F+FX+3Eq CRN cube)",
                  "4,096 paths x " ^ Int.toString nSteps ^ " st",
                  simMs,
                  fmtRate (ratePerSec (Real.fromInt (nPaths * nSteps), simMs), "p*st"),
                  "antithetic, E[SPX_1Y]=" ^ fmt 1 avgSpx);
      printMdRow ("5b. mc/priceContract (2-asset basket)",
                  "4,096 antith. paths",
                  prMs,
                  fmtRate (ratePerSec (Real.fromInt nPaths, prMs), "path"),
                  "PV=" ^ fmt 2 (#amount (#mean est)) ^ " +/- " ^ fmt 2 (#stdError est) ^ " USD");
      simMs + prMs
    end

  fun benchPortfolioXva (market : Market.t, fixings : Market.fixings) : real =
    let
      val (lb, pf) = buildXvaFixture market
      val nPaths = 1024
      val (rep, xvaMs) = timeMs (fn () => runPortfolioXvaWork (market, fixings, lb, pf, nPaths, 8))
      val tot = #totals rep
      val () =
        if Vector.length (#nettingSets rep) = 4 andalso #cva tot < 0.0 andalso Real.isFinite (#adjustedValue tot)
        then ()
        else raise Fail "portfolio xva error"
    in
      printMdRow ("6. xva/valuePortfolioXva (FullLinearXva)",
                  "10T/4NS/CSA, 1024p",
                  xvaMs,
                  fmtRate (ratePerSec (Real.fromInt nPaths, xvaMs), "path"),
                  "CVA=" ^ fmt 0 (#cva tot) ^ ", DVA=" ^ fmt 0 (#dva tot)
                  ^ ", FVA=" ^ fmt 0 (#fva tot)
                  ^ ", netBen=" ^ fmt 1 (#nettingBenefitRatio rep * 100.0) ^ "%");
      xvaMs
    end

  fun benchRiskCacheSpeedup (market : Market.t, fixings : Market.fixings) : real =
    let
      val pf = buildTwentyTradePortfolio (market, true)
      val factors = benchRiskFactorPack market
      val nFac = List.length factors

      val (uncachedRes, uncMs) = timeMs (fn () =>
        runUncachedForwardSweep (Pricing.AutoMethod, forwardSweepBumps, market, fixings, pf, factors))

      val cache = Risk.newCache ()
      val (cachedRes, cacMs) = timeMs (fn () =>
        Risk.fairValueSensitivities {
          cache = SOME cache,
          method = Pricing.AutoMethod,
          bumps = forwardSweepBumps,
          factors = SOME factors
        } {market = market, fixings = fixings} pf)
      val stats = Risk.cacheStats cache
      val maxDiff = maxSensitivityDiff (uncachedRes, cachedRes)
      val () =
        if maxDiff < 1.0e~8 andalso #tradeHits stats > 0 andalso #curveRebuildsSaved stats > 0 then ()
        else raise Fail ("risk cache validation failed: maxDiff=" ^ fmt 9 maxDiff)
      val speedup = if cacMs > 0.001 then uncMs / cacMs else 0.0
      val totalLookups = #tradeHits stats + #tradeMisses stats
      val hitPct =
        if totalLookups > 0 then 100.0 * Real.fromInt (#tradeHits stats) / Real.fromInt totalLookups
        else 0.0
    in
      printMdRow ("7a. risk/bump-sweep UNCACHED (20T Auto)",
                  Int.toString nFac ^ " factors x 20T",
                  uncMs,
                  fmtRate (ratePerSec (Real.fromInt nFac, uncMs), "fac"),
                  "full recompute every bump (0 cache)");
      printMdRow ("7b. risk/bump-sweep CACHED (val_cache)",
                  Int.toString nFac ^ " factors x 20T",
                  cacMs,
                  fmtRate (ratePerSec (Real.fromInt nFac, cacMs), "fac"),
                  fmt 2 speedup ^ "x speedup, hits=" ^ Int.toString (#tradeHits stats)
                  ^ " (" ^ fmt 1 hitPct ^ "%), misses=" ^ Int.toString (#tradeMisses stats)
                  ^ ", rebuildsSaved=" ^ Int.toString (#curveRebuildsSaved stats)
                  ^ ", maxDiff=" ^ fmt 10 maxDiff);
      uncMs + cacMs
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val wantCat =
        has "curves" orelse has "vol" orelse has "analytical"
        orelse has "pde" orelse has "mc" orelse has "xva" orelse has "risk"
      fun doCat c = not wantCat orelse has c
      val {market, fixings} = getStdEnv ()
      val () = printMdHeader ()
      val t1 = if doCat "curves" then benchMultiCurveBootstrap () else 0.0
      val t2 = if doCat "vol" then benchCdsAndVolCalib market else 0.0
      val t3 = if doCat "analytical" then benchAnalyticalKernels () else 0.0
      val t4 = if doCat "pde" then benchPde1d (market, fixings) else 0.0
      val t5 = if doCat "mc" then benchMonteCarlo (market, fixings) else 0.0
      val t6 = if doCat "xva" then benchPortfolioXva (market, fixings) else 0.0
      val t7 = if doCat "risk" then benchRiskCacheSpeedup (market, fixings) else 0.0
      val total = t1 + t2 + t3 + t4 + t5 + t6 + t7
    in
      printMdRow ("TOTAL (all selected workloads)", "M14 suite", total,
                  "-", "deterministic zero-graphics lib/finance")
    end
end

structure FinanceBenchMain =
  Main (struct val name = "finance/bench" val tests = FinanceBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then FinanceBench.runBench args
    else FinanceBenchMain.main ()
  end
