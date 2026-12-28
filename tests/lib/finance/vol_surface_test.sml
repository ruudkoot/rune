(* libraries: test/unit calendar math/float stats/core finance *)
(* Unit tests for VolSurface: flatBlack/flatNormal, StrikeGrid PCHIP/linear/const,
   Gatheral SVI eval & calibration, Hagan SABR Black/Normal eval, ATM continuity &
   calibration, FX Delta 25D/10D smile inversion, Dupire local volatility,
   calendar/butterfly arbitrage diagnostics, parallelShiftVol, and validation. *)
structure VolSurfaceTests =
struct
  val check = Expect.that
  val asOfDate = CivilDate.fromYmd {year = 2026, month = 1, day = 1}
  val dc = BusinessCalendar.Act365Fixed
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isFinanceError (ex : exn) : bool =
    case ex of
      FinanceError.Error _ => true
    | _ => false

  fun testFlatAndConversions () =
    let
      val fb = VolSurface.flatBlack {id = "SPX-FLAT", asOf = asOfDate, dayCount = dc, vol = 0.20}
      val fnSurf = VolSurface.flatNormal {id = "SOFR-FLAT", asOf = asOfDate, dayCount = dc, normalVol = 0.0085}
      val expiry1Y = CivilDate.fromYmd {year = 2027, month = 1, day = 1}
      val vbAtm = VolSurface.impliedVolBlack fb {expiry = 1.0, forward = 100.0, strike = 100.0}
      val vbDate = VolSurface.impliedVolBlackAtDate fb {expiryDate = expiry1Y, forward = 100.0, strike = 110.0}
      val wAtm = VolSurface.totalVariance fb {expiry = 2.0, forward = 100.0, strike = 95.0}
      (* Cross-check Black -> Normal vs 50-digit mpmath exact Bachelier/Black-76 price match *)
      val vnAtm = VolSurface.impliedVolNormal fb {expiry = 1.0, forward = 100.0, strike = 100.0}
      val fb25 = VolSurface.flatBlack {id = "SPX-25", asOf = asOfDate, dayCount = dc, vol = 0.25}
      val vnOtm = VolSurface.impliedVolNormal fb25 {expiry = 2.0, forward = 100.0, strike = 85.0}
      (* Normal surface supports negative rates natively and converts to Black for F, K > 0 *)
      val vnNeg = VolSurface.impliedVolNormal fnSurf {expiry = 3.0, forward = ~0.005, strike = ~0.01}
      val vbFromN = VolSurface.impliedVolBlack fnSurf {expiry = 2.0, forward = 0.04, strike = 0.035}
      val fbRound = VolSurface.flatBlack {id = "RT", asOf = asOfDate, dayCount = dc, vol = vbFromN}
      val vnRound = VolSurface.impliedVolNormal fbRound {expiry = 2.0, forward = 0.04, strike = 0.035}
    in
      check ("flatBlack id", VolSurface.id fb = "SPX-FLAT");
      check ("flatBlack asOf", VolSurface.asOf fb = asOfDate);
      check ("flatBlack quoteType", VolSurface.quoteType fb = VolSurface.LognormalBlack);
      check ("flatNormal quoteType", VolSurface.quoteType fnSurf = VolSurface.NormalBachelier);
      check ("flatBlack exact vol", approx (1.0e~15, vbAtm, 0.20));
      check ("flatBlack impliedVolBlackAtDate", approx (1.0e~15, vbDate, 0.20));
      check ("flatBlack totalVariance", approx (1.0e~15, wAtm, 2.0 * 0.20 * 0.20));
      check ("Black->Normal ATM matches mpmath", approx (1.0e~10, vnAtm, 19.9667166072006802));
      check ("Black->Normal OTM matches mpmath", approx (1.0e~10, vnOtm, 22.9546443017913922));
      check ("flatNormal negative rates exact", approx (1.0e~15, vnNeg, 0.0085));
      check ("Normal->Black->Normal round-trip", approx (1.0e~11, vnRound, 0.0085))
    end

  fun testStrikeGrid () =
    let
      val expiries = Vector.fromList [0.5, 1.0, 2.0]
      val forwards = Vector.fromList [100.0, 102.0, 106.0]
      val strikes = Vector.fromList [80.0, 90.0, 100.0, 110.0, 120.0]
      val vols = Vector.fromList [
        Vector.fromList [0.28, 0.24, 0.20, 0.19, 0.21],
        Vector.fromList [0.27, 0.23, 0.20, 0.195, 0.215],
        Vector.fromList [0.26, 0.225, 0.205, 0.20, 0.22]
      ]
      val surf = VolSurface.fromStrikeGrid {
        id = "GRID-EQ",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.LognormalBlack,
        expiries = expiries,
        forwards = forwards,
        strikes = strikes,
        vols = vols
      }
      (* Exact knot recovery *)
      val v1_0 = VolSurface.impliedVolBlack surf {expiry = 0.5, forward = 100.0, strike = 80.0}
      val v2_2 = VolSurface.impliedVolBlack surf {expiry = 1.0, forward = 102.0, strike = 100.0}
      val v3_4 = VolSurface.impliedVolBlack surf {expiry = 2.0, forward = 106.0, strike = 120.0}
      (* Flat wing extrapolation *)
      val vLeftWing = VolSurface.impliedVolBlack surf {expiry = 0.5, forward = 100.0, strike = 50.0}
      val vRightWing = VolSurface.impliedVolBlack surf {expiry = 0.5, forward = 100.0, strike = 200.0}
      (* Constant vol extrapolation below T_0 *)
      val vShortT = VolSurface.impliedVolBlack surf {expiry = 0.1, forward = 100.0, strike = 100.0}
      (* Linear total-variance interpolation at T = 1.5 between T = 1.0 and T = 2.0 at k = 0 *)
      val w1 = VolSurface.totalVariance surf {expiry = 1.0, forward = 102.0, strike = 102.0}
      val w2 = VolSurface.totalVariance surf {expiry = 2.0, forward = 106.0, strike = 106.0}
      val wMid = VolSurface.totalVariance surf {expiry = 1.5, forward = 104.0, strike = 104.0}
      (* Flat forward variance extrapolation above T_last at T = 3.0 *)
      val wLong = VolSurface.totalVariance surf {expiry = 3.0, forward = 110.0, strike = 110.0}
      val expectedWLong = w2 + (w2 - w1) / (2.0 - 1.0) * (3.0 - 2.0)

      (* 2-strike linear grid & 1-strike constant grid *)
      val surf2 = VolSurface.fromStrikeGrid {
        id = "GRID-2",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.LognormalBlack,
        expiries = Vector.fromList [1.0],
        forwards = Vector.fromList [100.0],
        strikes = Vector.fromList [90.0, 110.0],
        vols = Vector.fromList [Vector.fromList [0.24, 0.20]]
      }
      val kMid2 = 0.5 * (Math.ln (90.0 / 100.0) + Math.ln (110.0 / 100.0))
      val wMid2 = VolSurface.totalVariance surf2 {expiry = 1.0, forward = 100.0, strike = 100.0 * Math.exp kMid2}
      val surf1 = VolSurface.fromStrikeGrid {
        id = "GRID-1",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.LognormalBlack,
        expiries = Vector.fromList [1.0],
        forwards = Vector.fromList [100.0],
        strikes = Vector.fromList [100.0],
        vols = Vector.fromList [Vector.fromList [0.22]]
      }
      val v1Const = VolSurface.impliedVolBlack surf1 {expiry = 2.5, forward = 100.0, strike = 140.0}

      (* NormalBachelier strike grid supporting negative rates *)
      val surfN = VolSurface.fromStrikeGrid {
        id = "GRID-NORM",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.NormalBachelier,
        expiries = Vector.fromList [1.0, 2.0],
        forwards = Vector.fromList [~0.005, 0.002],
        strikes = Vector.fromList [~0.02, 0.0, 0.02],
        vols = Vector.fromList [
          Vector.fromList [0.009, 0.0075, 0.0085],
          Vector.fromList [0.0095, 0.0080, 0.0090]
        ]
      }
      val vnKnot = VolSurface.impliedVolNormal surfN {expiry = 1.0, forward = ~0.005, strike = ~0.02}
    in
      check ("grid knot (0.5, 80)", approx (1.0e~13, v1_0, 0.28));
      check ("grid knot (1.0, 100)", approx (1.0e~13, v2_2, 0.20));
      check ("grid knot (2.0, 120)", approx (1.0e~13, v3_4, 0.22));
      check ("grid flat left wing", approx (1.0e~13, vLeftWing, 0.28));
      check ("grid flat right wing", approx (1.0e~13, vRightWing, 0.21));
      check ("grid constant vol below T_0", approx (1.0e~13, vShortT, 0.20));
      check ("grid linear total variance in T", approx (1.0e~13, wMid, 0.5 * (w1 + w2)));
      check ("grid flat forward variance above T_last", approx (1.0e~13, wLong, expectedWLong));
      check ("grid 2-strike linear in total variance", approx (1.0e~13, wMid2, 0.5 * (0.24 * 0.24 + 0.20 * 0.20)));
      check ("grid 1-strike constant vol", approx (1.0e~13, v1Const, 0.22));
      check ("normal grid negative rate knot", approx (1.0e~13, vnKnot, 0.009))
    end

  fun testSviEvalAndCalibration () =
    let
      val pTrue : VolSurface.svi_params = {a = 0.02, b = 0.12, rho = ~0.5, m = 0.05, sigma = 0.15}
      (* Cross-check vs 50-digit mpmath *)
      val wm03 = VolSurface.sviTotalVariance pTrue (~0.3)
      val w0 = VolSurface.sviTotalVariance pTrue 0.0
      val w005 = VolSurface.sviTotalVariance pTrue 0.05
      val w03 = VolSurface.sviTotalVariance pTrue 0.3

      (* Round-trip SVI calibration on synthetic SVI smile *)
      val forward = 100.0
      val expiry = 1.0
      val strikes = Vector.fromList [70.0, 80.0, 85.0, 90.0, 95.0, 100.0, 105.0, 110.0, 120.0, 130.0]
      val volsSvi = Vector.tabulate (Vector.length strikes, fn i =>
        let
          val k = Math.ln (Vector.sub (strikes, i) / forward)
          val w = VolSurface.sviTotalVariance pTrue k
        in Math.sqrt (w / expiry) end)
      val calSvi = VolSurface.calibrateSviSlice {
        expiry = expiry,
        forward = forward,
        strikes = strikes,
        blackVols = volsSvi
      }
      val pFit = #params calSvi
      val minWFit = #a pFit + #b pFit * #sigma pFit * Math.sqrt (1.0 - #rho pFit * #rho pFit)

      (* Cross-model calibration: fit SVI to a smooth SABR smile *)
      val sabrP : VolSurface.sabr_params = {alpha = 0.20, beta = 1.0, rho = ~0.40, nu = 0.50}
      val volsSabr = Vector.tabulate (Vector.length strikes, fn i =>
        VolSurface.sabrImpliedVolBlack sabrP {
          forward = forward, strike = Vector.sub (strikes, i), expiry = expiry
        })
      val calOnSabr = VolSurface.calibrateSviSlice {
        expiry = expiry,
        forward = forward,
        strikes = strikes,
        blackVols = volsSabr
      }

      (* Steep skewed SVI calibration round-trip (rho = -0.85, short expiry T = 0.1) *)
      val pSteep : VolSurface.svi_params = {a = 0.002, b = 0.04, rho = ~0.85, m = 0.02, sigma = 0.08}
      val volsSteep = Vector.tabulate (Vector.length strikes, fn i =>
        let
          val k = Math.ln (Vector.sub (strikes, i) / forward)
          val w = VolSurface.sviTotalVariance pSteep k
        in Math.sqrt (w / 0.1) end)
      val calSteep = VolSurface.calibrateSviSlice {
        expiry = 0.1,
        forward = forward,
        strikes = strikes,
        blackVols = volsSteep
      }

      (* Multi-slice SVI surface *)
      val p1 : VolSurface.svi_params = {a = 0.01, b = 0.06, rho = ~0.45, m = 0.02, sigma = 0.14}
      val p2 : VolSurface.svi_params = {a = 0.02, b = 0.12, rho = ~0.50, m = 0.05, sigma = 0.15}
      val sviSurf = VolSurface.fromSviSlices {
        id = "SVI-EQ",
        asOf = asOfDate,
        dayCount = dc,
        slices = Vector.fromList [
          {expiry = 0.5, forward = 100.0, params = p1},
          {expiry = 1.0, forward = 102.0, params = p2}
        ]
      }
      val wMid = VolSurface.totalVariance sviSurf {expiry = 0.75, forward = 101.0, strike = 101.0}
      val wExp = 0.5 * (VolSurface.sviTotalVariance p1 0.0 + VolSurface.sviTotalVariance p2 0.0)
      val sviShifted = VolSurface.parallelShiftVol (sviSurf, 0.015)
      val vBase = VolSurface.impliedVolBlack sviSurf {expiry = 0.75, forward = 101.0, strike = 95.0}
      val vShifted = VolSurface.impliedVolBlack sviShifted {expiry = 0.75, forward = 101.0, strike = 95.0}
    in
      check ("SVI k=-0.3 matches mpmath", approx (1.0e~14, wm03, 0.0866946386351834497));
      check ("SVI k=0.0 matches mpmath", approx (1.0e~14, w0, 0.041973665961010276));
      check ("SVI k=0.05 matches mpmath", approx (1.0e~14, w005, 0.038));
      check ("SVI k=0.3 matches mpmath", approx (1.0e~14, w03, 0.0399857113690718028));
      check ("SVI round-trip RMSE < 1e-6", #rmseVol calSvi < 1.0e~6);
      check ("SVI steep skew short-T RMSE < 1e-5", #rmseVol calSteep < 1.0e~5);
      check ("SVI fit b >= 0", #b pFit >= 0.0);
      check ("SVI fit |rho| <= 0.999", Real.abs (#rho pFit) <= 0.999);
      check ("SVI fit sigma >= 1e-4", #sigma pFit >= 1.0e~4);
      check ("SVI fit minW >= 1e-8", minWFit >= 1.0e~8 - 1.0e~14);
      check ("SVI fit to SABR smile RMSE < 1e-4", #rmseVol calOnSabr < 1.0e~4);
      check ("fromSviSlices linear total-variance interp", approx (1.0e~14, wMid, wExp));
      check ("fromSviSlices parallelShiftVol exact", approx (1.0e~14, vShifted - vBase, 0.015))
    end

  fun testSabrEvalContinuityAndCalibration () =
    let
      (* 1. Black SABR beta = 0.5 vs 50-digit mpmath *)
      val pB05 : VolSurface.sabr_params = {alpha = 0.05, beta = 0.5, rho = ~0.3, nu = 0.4}
      val b05_02 = VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = 0.02, expiry = 2.0}
      val b05_03 = VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = 0.03, expiry = 2.0}
      val b05_04 = VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = 0.04, expiry = 2.0}
      val b05_05 = VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = 0.05, expiry = 2.0}
      val b05_06 = VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = 0.06, expiry = 2.0}

      (* 2. Black SABR beta = 1.0 vs 50-digit mpmath *)
      val pB10 : VolSurface.sabr_params = {alpha = 0.20, beta = 1.0, rho = ~0.4, nu = 0.5}
      val b10_80 = VolSurface.sabrImpliedVolBlack pB10 {forward = 100.0, strike = 80.0, expiry = 1.0}
      val b10_100 = VolSurface.sabrImpliedVolBlack pB10 {forward = 100.0, strike = 100.0, expiry = 1.0}
      val b10_120 = VolSurface.sabrImpliedVolBlack pB10 {forward = 100.0, strike = 120.0, expiry = 1.0}

      (* 3. ATM continuity across K -> F (zero 0/0 cancellation) *)
      val bAtmP = VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = 0.04 * (1.0 + 1.0e~8), expiry = 2.0}
      val bAtmM = VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = 0.04 * (1.0 - 1.0e~8), expiry = 2.0}
      val bAtmAvg = 0.5 * (bAtmP + bAtmM)
      val bNuZero = VolSurface.sabrImpliedVolBlack {alpha = 0.20, beta = 1.0, rho = ~0.3, nu = 0.0}
        {forward = 100.0, strike = 95.0, expiry = 1.0}
      val bNuTiny = VolSurface.sabrImpliedVolBlack {alpha = 0.20, beta = 1.0, rho = ~0.3, nu = 1.0e~14}
        {forward = 100.0, strike = 95.0, expiry = 1.0}

      (* 4. Normal SABR beta = 0.0 with negative rates vs 50-digit mpmath *)
      val pN0 : VolSurface.sabr_params = {alpha = 0.008, beta = 0.0, rho = ~0.2, nu = 0.35}
      val n0_m015 = VolSurface.sabrImpliedVolNormal pN0 {forward = ~0.005, strike = ~0.015, expiry = 3.0}
      val n0_m005 = VolSurface.sabrImpliedVolNormal pN0 {forward = ~0.005, strike = ~0.005, expiry = 3.0}
      val n0_p005 = VolSurface.sabrImpliedVolNormal pN0 {forward = ~0.005, strike = 0.005, expiry = 3.0}
      val n0_p015 = VolSurface.sabrImpliedVolNormal pN0 {forward = ~0.005, strike = 0.015, expiry = 3.0}

      (* 5. Normal SABR beta = 0.5 and beta = 1.0 vs 50-digit mpmath *)
      val pN05 : VolSurface.sabr_params = {alpha = 0.05, beta = 0.5, rho = ~0.25, nu = 0.40}
      val n05_02 = VolSurface.sabrImpliedVolNormal pN05 {forward = 0.04, strike = 0.02, expiry = 2.0}
      val n05_04 = VolSurface.sabrImpliedVolNormal pN05 {forward = 0.04, strike = 0.04, expiry = 2.0}
      val n05_06 = VolSurface.sabrImpliedVolNormal pN05 {forward = 0.04, strike = 0.06, expiry = 2.0}
      val n05_atmP = VolSurface.sabrImpliedVolNormal pN05 {forward = 0.04, strike = 0.04 * (1.0 + 1.0e~8), expiry = 2.0}
      val n05_atmM = VolSurface.sabrImpliedVolNormal pN05 {forward = 0.04, strike = 0.04 * (1.0 - 1.0e~8), expiry = 2.0}

      val pN10 : VolSurface.sabr_params = {alpha = 0.25, beta = 1.0, rho = ~0.25, nu = 0.40}
      val n10_02 = VolSurface.sabrImpliedVolNormal pN10 {forward = 0.04, strike = 0.02, expiry = 2.0}
      val n10_04 = VolSurface.sabrImpliedVolNormal pN10 {forward = 0.04, strike = 0.04, expiry = 2.0}
      val n10_06 = VolSurface.sabrImpliedVolNormal pN10 {forward = 0.04, strike = 0.06, expiry = 2.0}
      val nNuZero = VolSurface.sabrImpliedVolNormal {alpha = 0.008, beta = 0.0, rho = ~0.2, nu = 0.0}
        {forward = ~0.005, strike = 0.01, expiry = 3.0}

      (* 6. SABR Calibration round-trip (Black beta = 0.5 and Normal beta = 0.0) *)
      val ksBlack = Vector.fromList [0.02, 0.025, 0.03, 0.035, 0.04, 0.045, 0.05, 0.06]
      val vsBlack = Vector.tabulate (Vector.length ksBlack, fn i =>
        VolSurface.sabrImpliedVolBlack pB05 {forward = 0.04, strike = Vector.sub (ksBlack, i), expiry = 2.0})
      val calB = VolSurface.calibrateSabrSlice {
        expiry = 2.0,
        forward = 0.04,
        beta = 0.5,
        strikes = ksBlack,
        vols = vsBlack,
        quoteType = VolSurface.LognormalBlack
      }

      val ksNorm = Vector.fromList [~0.02, ~0.015, ~0.01, ~0.005, 0.0, 0.005, 0.01, 0.015]
      val vsNorm = Vector.tabulate (Vector.length ksNorm, fn i =>
        VolSurface.sabrImpliedVolNormal pN0 {forward = ~0.005, strike = Vector.sub (ksNorm, i), expiry = 3.0})
      val calN = VolSurface.calibrateSabrSlice {
        expiry = 3.0,
        forward = ~0.005,
        beta = 0.0,
        strikes = ksNorm,
        vols = vsNorm,
        quoteType = VolSurface.NormalBachelier
      }
      val vsNorm05 = Vector.tabulate (Vector.length ksBlack, fn i =>
        VolSurface.sabrImpliedVolNormal pN05 {forward = 0.04, strike = Vector.sub (ksBlack, i), expiry = 2.0})
      val calN05 = VolSurface.calibrateSabrSlice {
        expiry = 2.0,
        forward = 0.04,
        beta = 0.5,
        strikes = ksBlack,
        vols = vsNorm05,
        quoteType = VolSurface.NormalBachelier
      }

      (* 7. fromSabrSlices surface (Black and Normal with negative rates) *)
      val sabrSurf = VolSurface.fromSabrSlices {
        id = "IR-SABR",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.LognormalBlack,
        slices = Vector.fromList [
          {expiry = 1.0, forward = 0.04, params = pB05},
          {expiry = 2.0, forward = 0.04, params = pB05}
        ]
      }
      val surfAt2 = VolSurface.impliedVolBlack sabrSurf {expiry = 2.0, forward = 0.04, strike = 0.03}
      val sabrNormSurf = VolSurface.fromSabrSlices {
        id = "EUR-SABR-N",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.NormalBachelier,
        slices = Vector.fromList [
          {expiry = 1.0, forward = ~0.005, params = pN0},
          {expiry = 3.0, forward = ~0.005, params = pN0}
        ]
      }
      val surfNormAt3 = VolSurface.impliedVolNormal sabrNormSurf {expiry = 3.0, forward = ~0.005, strike = ~0.015}
    in
      check ("SABR Black b=0.5 K=0.02 mpmath", approx (1.0e~13, b05_02, 0.366817547881561853));
      check ("SABR Black b=0.5 K=0.03 mpmath", approx (1.0e~13, b05_03, 0.296323683224924617));
      check ("SABR Black b=0.5 ATM mpmath", approx (1.0e~13, b05_04, 0.2542171875));
      check ("SABR Black b=0.5 K=0.05 mpmath", approx (1.0e~13, b05_05, 0.232258242166622703));
      check ("SABR Black b=0.5 K=0.06 mpmath", approx (1.0e~13, b05_06, 0.22419035254134035));
      check ("SABR Black b=1.0 K=80 mpmath", approx (1.0e~13, b10_80, 0.229369758041320113));
      check ("SABR Black b=1.0 ATM mpmath", approx (1.0e~13, b10_100, 0.201166666666666667));
      check ("SABR Black b=1.0 K=120 mpmath", approx (1.0e~13, b10_120, 0.189252529324983817));
      check ("SABR Black ATM smooth continuity", approx (1.0e~11, bAtmAvg, b05_04));
      check ("SABR Black nu=0 equals alpha", approx (1.0e~14, bNuZero, 0.20));
      check ("SABR Black nu=1e-14 smooth", approx (1.0e~12, bNuTiny, 0.20));
      check ("SABR Normal b=0 K=-0.015 mpmath", approx (1.0e~13, n0_m015, 0.00880309315155674511));
      check ("SABR Normal b=0 ATM mpmath", approx (1.0e~13, n0_m005, 0.0082303));
      check ("SABR Normal b=0 K=+0.005 mpmath", approx (1.0e~13, n0_p005, 0.00813147900992197803));
      check ("SABR Normal b=0 K=+0.015 mpmath", approx (1.0e~13, n0_p015, 0.00850943297119725304));
      check ("SABR Normal b=0.5 K=0.02 mpmath", approx (1.0e~13, n05_02, 0.0104084451283324563));
      check ("SABR Normal b=0.5 ATM mpmath", approx (1.0e~13, n05_04, 0.0101401041666666667));
      check ("SABR Normal b=0.5 K=0.06 mpmath", approx (1.0e~13, n05_06, 0.0112380208582571055));
      check ("SABR Normal b=0.5 ATM smooth continuity", approx (1.0e~11, 0.5 * (n05_atmP + n05_atmM), n05_04));
      check ("SABR Normal b=1.0 K=0.02 mpmath", approx (1.0e~13, n10_02, 0.00910139120712364396));
      check ("SABR Normal b=1.0 ATM mpmath", approx (1.0e~13, n10_04, 0.0100645833333333333));
      check ("SABR Normal b=1.0 K=0.06 mpmath", approx (1.0e~13, n10_06, 0.0122663773185443558));
      check ("SABR Normal nu=0 equals alpha", approx (1.0e~15, nNuZero, 0.008));
      check ("SABR Black calibration RMSE < 1e-6", #rmseVol calB < 1.0e~6);
      check ("SABR Black calibration recovers alpha", approx (1.0e~5, #alpha (#params calB), #alpha pB05));
      check ("SABR Black calibration recovers rho", approx (1.0e~4, #rho (#params calB), #rho pB05));
      check ("SABR Black calibration recovers nu", approx (1.0e~4, #nu (#params calB), #nu pB05));
      check ("SABR Normal b=0 calibration RMSE < 1e-7", #rmseVol calN < 1.0e~7);
      check ("SABR Normal b=0 calibration recovers alpha", approx (1.0e~6, #alpha (#params calN), #alpha pN0));
      check ("SABR Normal b=0.5 calibration RMSE < 1e-7", #rmseVol calN05 < 1.0e~7);
      check ("fromSabrSlices Black exact slice evaluation", approx (1.0e~13, surfAt2, b05_03));
      check ("fromSabrSlices Normal negative rates exact slice", approx (1.0e~13, surfNormAt3, n0_m015))
    end

  fun testFxDeltaSmile () =
    let
      val expiry = 1.0
      val forward = 1.10
      val atmVol = 0.105
      val rr25 = ~0.012
      val bf25 = 0.0035
      val z25 = Dist.quantile stdNormal 0.25
      val z10 = Dist.quantile stdNormal 0.10

      (* 1. 25D-only FX Delta slice *)
      val surf25 = VolSurface.fromFxDeltaSlices {
        id = "FX:EURUSD",
        asOf = asOfDate,
        dayCount = dc,
        slices = Vector.fromList [
          {
            expiry = expiry,
            forward = forward,
            atmVol = atmVol,
            rr25 = rr25,
            bf25 = bf25,
            rr10 = NONE,
            bf10 = NONE
          }
        ]
      }
      val v25C = atmVol + bf25 + 0.5 * rr25
      val v25P = atmVol + bf25 - 0.5 * rr25
      val k25C = forward * Math.exp (~z25 * v25C * Math.sqrt expiry + 0.5 * v25C * v25C * expiry)
      val k25P = forward * Math.exp (z25 * v25P * Math.sqrt expiry + 0.5 * v25P * v25P * expiry)
      val kAtm = forward * Math.exp (0.5 * atmVol * atmVol * expiry)
      val fit25C = VolSurface.impliedVolBlack surf25 {expiry = expiry, forward = forward, strike = k25C}
      val fit25P = VolSurface.impliedVolBlack surf25 {expiry = expiry, forward = forward, strike = k25P}
      val fitAtm = VolSurface.impliedVolBlack surf25 {expiry = expiry, forward = forward, strike = kAtm}
      fun fwdCallDelta (k, v) =
        let
          val sv = v * Math.sqrt expiry
          val d1 = (Math.ln (forward / k) + 0.5 * sv * sv) / sv
        in Dist.cdf stdNormal d1 end
      fun fwdPutAbsDelta (k, v) =
        let
          val sv = v * Math.sqrt expiry
          val d1 = (Math.ln (forward / k) + 0.5 * sv * sv) / sv
        in Dist.cdf stdNormal (~d1) end

      (* 2. 25D + 10D FX Delta slice built from a true SABR beta=1 smile so 5 quotes are consistent *)
      val refSabr : VolSurface.sabr_params = {alpha = 0.10, beta = 1.0, rho = ~0.25, nu = 0.45}
      fun solveDeltaStrike (d1Target : real) : real =
        let
          fun iter (i, v) =
            let
              val k = forward * Math.exp (~d1Target * v * Math.sqrt expiry + 0.5 * v * v * expiry)
              val vNext = VolSurface.sabrImpliedVolBlack refSabr {forward = forward, strike = k, expiry = expiry}
            in
              if i >= 20 orelse Real.abs (vNext - v) < 1.0e~14 then k
              else iter (i + 1, vNext)
            end
        in iter (0, 0.10) end
      val ks10P = solveDeltaStrike (~z10)
      val ks25P = solveDeltaStrike (~z25)
      val ksAtm = solveDeltaStrike 0.0
      val ks25C = solveDeltaStrike z25
      val ks10C = solveDeltaStrike z10
      val vs10P = VolSurface.sabrImpliedVolBlack refSabr {forward = forward, strike = ks10P, expiry = expiry}
      val vs25P = VolSurface.sabrImpliedVolBlack refSabr {forward = forward, strike = ks25P, expiry = expiry}
      val vsAtm = VolSurface.sabrImpliedVolBlack refSabr {forward = forward, strike = ksAtm, expiry = expiry}
      val vs25C = VolSurface.sabrImpliedVolBlack refSabr {forward = forward, strike = ks25C, expiry = expiry}
      val vs10C = VolSurface.sabrImpliedVolBlack refSabr {forward = forward, strike = ks10C, expiry = expiry}
      val surf5 = VolSurface.fromFxDeltaSlices {
        id = "FX:EURUSD-5",
        asOf = asOfDate,
        dayCount = dc,
        slices = Vector.fromList [
          {
            expiry = expiry,
            forward = forward,
            atmVol = vsAtm,
            rr25 = vs25C - vs25P,
            bf25 = 0.5 * (vs25C + vs25P) - vsAtm,
            rr10 = SOME (vs10C - vs10P),
            bf10 = SOME (0.5 * (vs10C + vs10P) - vsAtm)
          }
        ]
      }
      val fit5_10P = VolSurface.impliedVolBlack surf5 {expiry = expiry, forward = forward, strike = ks10P}
      val fit5_25P = VolSurface.impliedVolBlack surf5 {expiry = expiry, forward = forward, strike = ks25P}
      val fit5_Atm = VolSurface.impliedVolBlack surf5 {expiry = expiry, forward = forward, strike = ksAtm}
      val fit5_25C = VolSurface.impliedVolBlack surf5 {expiry = expiry, forward = forward, strike = ks25C}
      val fit5_10C = VolSurface.impliedVolBlack surf5 {expiry = expiry, forward = forward, strike = ks10C}

      (* 3. Flat FX delta slice (rr25 = 0, bf25 = 0) *)
      val surfFlatFx = VolSurface.fromFxDeltaSlices {
        id = "FX:FLAT",
        asOf = asOfDate,
        dayCount = dc,
        slices = Vector.fromList [{
          expiry = 1.0, forward = 1.10, atmVol = 0.09,
          rr25 = 0.0, bf25 = 0.0, rr10 = NONE, bf10 = NONE
        }]
      }
      val flatFxVol = VolSurface.impliedVolBlack surfFlatFx {expiry = 1.0, forward = 1.10, strike = 1.20}
    in
      check ("FX 25D vol_25C round-trip", approx (1.0e~9, fit25C, v25C));
      check ("FX 25D vol_25P round-trip", approx (1.0e~9, fit25P, v25P));
      check ("FX 25D atmVol round-trip", approx (1.0e~9, fitAtm, atmVol));
      check ("FX 25D Call forward delta = 0.25", approx (1.0e~9, fwdCallDelta (k25C, fit25C), 0.25));
      check ("FX 25D Put forward |delta| = 0.25", approx (1.0e~9, fwdPutAbsDelta (k25P, fit25P), 0.25));
      check ("FX 25D+10D 10P round-trip", approx (1.0e~7, fit5_10P, vs10P));
      check ("FX 25D+10D 25P round-trip", approx (1.0e~7, fit5_25P, vs25P));
      check ("FX 25D+10D ATM round-trip", approx (1.0e~7, fit5_Atm, vsAtm));
      check ("FX 25D+10D 25C round-trip", approx (1.0e~7, fit5_25C, vs25C));
      check ("FX 25D+10D 10C round-trip", approx (1.0e~7, fit5_10C, vs10C));
      check ("FX 10D Call forward delta = 0.10", approx (1.0e~6, fwdCallDelta (ks10C, fit5_10C), 0.10));
      check ("FX 10D Put forward |delta| = 0.10", approx (1.0e~6, fwdPutAbsDelta (ks10P, fit5_10P), 0.10));
      check ("FX flat smile zero RR/BF", approx (1.0e~8, flatFxVol, 0.09))
    end

  fun testDupireLocalVol () =
    let
      val fb = VolSurface.flatBlack {id = "FLAT-22", asOf = asOfDate, dayCount = dc, vol = 0.22}
      val lvFlatAtm = VolSurface.localVolDupire fb {expiry = 1.0, forward = 100.0, strike = 100.0}
      val lvFlatOtm = VolSurface.localVolDupire fb {expiry = 2.5, forward = 100.0, strike = 125.0}
      val lvFlatShort = VolSurface.localVolDupire fb {expiry = 0.0002, forward = 100.0, strike = 95.0}

      (* Analytical Dupire check on a linear-in-T SVI surface: w(k, T) = T * v(k) *)
      val p1 : VolSurface.svi_params = {a = 0.02, b = 0.08, rho = ~0.35, m = 0.0, sigma = 0.20}
      val p2 : VolSurface.svi_params = {a = 0.04, b = 0.16, rho = ~0.35, m = 0.0, sigma = 0.20}
      val sviSurf = VolSurface.fromSviSlices {
        id = "SVI-LOC",
        asOf = asOfDate,
        dayCount = dc,
        slices = Vector.fromList [
          {expiry = 1.0, forward = 100.0, params = p1},
          {expiry = 2.0, forward = 100.0, params = p2}
        ]
      }
      (* At T = 1.5, k = 0.0: w = 1.5 * w1, d_T w = w1, exact analytic w_k and w_kk *)
      val t = 1.5
      val w1_0 = VolSurface.sviTotalVariance p1 0.0
      val w = t * w1_0
      val wk = t * (#b p1 * #rho p1)
      val wkk = t * (#b p1 / #sigma p1)
      val gExact = 1.0 - 0.25 * wk * wk * (1.0 / w + 0.25) + 0.5 * wkk
      val lvExact = Math.sqrt (w1_0 / gExact)
      val lvNum = VolSurface.localVolDupire sviSurf {expiry = t, forward = 100.0, strike = 100.0}
    in
      check ("Dupire flat ATM matches sigma (< 1e-6)", approx (1.0e~6, lvFlatAtm, 0.22));
      check ("Dupire flat OTM matches sigma (< 1e-6)", approx (1.0e~6, lvFlatOtm, 0.22));
      check ("Dupire flat tiny T matches sigma (< 1e-6)", approx (1.0e~6, lvFlatShort, 0.22));
      check ("Dupire SVI matches analytical formula (< 1e-5)", approx (1.0e~5, lvNum, lvExact))
    end

  fun testArbitrageDiagnostics () =
    let
      val kGrid = Vector.fromList [~0.3, ~0.2, ~0.1, ~0.05, 0.0, 0.05, 0.1, 0.2, 0.3]

      (* 1. Clean arbitrage-free SVI surface *)
      val cleanSurf = VolSurface.fromSviSlices {
        id = "SVI-CLEAN",
        asOf = asOfDate,
        dayCount = dc,
        slices = Vector.fromList [
          {expiry = 0.5, forward = 100.0, params = {a = 0.015, b = 0.05, rho = ~0.30, m = 0.0, sigma = 0.20}},
          {expiry = 1.0, forward = 102.0, params = {a = 0.032, b = 0.09, rho = ~0.30, m = 0.0, sigma = 0.22}},
          {expiry = 2.0, forward = 106.0, params = {a = 0.068, b = 0.16, rho = ~0.30, m = 0.0, sigma = 0.25}}
        ]
      }
      val cleanRep = VolSurface.checkArbitrage cleanSurf {
        expiries = Vector.fromList [0.5, 1.0, 2.0],
        forwards = Vector.fromList [100.0, 102.0, 106.0],
        logMoneynessGrid = kGrid
      }

      (* 2. Planted calendar arbitrage: T = 0.5 has w = 0.5 * 0.40^2 = 0.08 > T = 1.0 w = 1.0 * 0.20^2 = 0.04 *)
      val calArbSurf = VolSurface.fromStrikeGrid {
        id = "CAL-ARB",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.LognormalBlack,
        expiries = Vector.fromList [0.5, 1.0],
        forwards = Vector.fromList [100.0, 100.0],
        strikes = Vector.fromList [80.0, 100.0, 120.0],
        vols = Vector.fromList [
          Vector.fromList [0.40, 0.40, 0.40],
          Vector.fromList [0.20, 0.20, 0.20]
        ]
      }
      val calRep = VolSurface.checkArbitrage calArbSurf {
        expiries = Vector.fromList [0.5, 1.0],
        forwards = Vector.fromList [100.0, 100.0],
        logMoneynessGrid = Vector.fromList [~0.1, 0.0, 0.1]
      }

      (* 3. Planted butterfly arbitrage: sharp concave spike at ATM making w''(0) << -2 *)
      val bflyArbSurf = VolSurface.fromStrikeGrid {
        id = "BFLY-ARB",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.LognormalBlack,
        expiries = Vector.fromList [1.0, 2.0],
        forwards = Vector.fromList [100.0, 100.0],
        strikes = Vector.fromList [85.0, 95.0, 100.0, 105.0, 115.0],
        vols = Vector.fromList [
          Vector.fromList [0.20, 0.22, 0.55, 0.22, 0.20],
          Vector.fromList [0.22, 0.24, 0.60, 0.24, 0.22]
        ]
      }
      val bflyRep = VolSurface.checkArbitrage bflyArbSurf {
        expiries = Vector.fromList [1.0, 2.0],
        forwards = Vector.fromList [100.0, 100.0],
        logMoneynessGrid = Vector.fromList [~0.10, ~0.05, 0.0, 0.05, 0.10]
      }

      (* 4. Valid raw SVI slice with Roger Lee wing violation causing Durrleman butterfly arbitrage *)
      val sviBflySurf = VolSurface.fromSviSlices {
        id = "SVI-BFLY",
        asOf = asOfDate,
        dayCount = dc,
        slices = Vector.fromList [
          {expiry = 1.0, forward = 100.0, params = {a = 0.01, b = 1.8, rho = 0.85, m = 0.0, sigma = 0.05}}
        ]
      }
      val sviBflyRep = VolSurface.checkArbitrage sviBflySurf {
        expiries = Vector.fromList [1.0],
        forwards = Vector.fromList [100.0],
        logMoneynessGrid = Vector.fromList [~0.2, 0.0, 0.2, 0.5, 1.0]
      }
    in
      check ("clean surface calendarFree", #calendarFree cleanRep);
      check ("clean surface butterflyFree", #butterflyFree cleanRep);
      check ("clean surface positive slope", #minTotalVarianceSlope cleanRep > 0.0);
      check ("clean surface positive density", #minDensityProxy cleanRep > 0.0);
      check ("clean surface no notes", List.null (#notes cleanRep));
      check ("calendar arbitrage detected", not (#calendarFree calRep));
      check ("calendar arbitrage negative slope", #minTotalVarianceSlope calRep < ~0.05);
      check ("calendar arbitrage butterfly still ok", #butterflyFree calRep);
      check ("calendar arbitrage has notes", not (List.null (#notes calRep)));
      check ("butterfly arbitrage detected", not (#butterflyFree bflyRep));
      check ("butterfly arbitrage negative density", #minDensityProxy bflyRep < 0.0);
      check ("butterfly arbitrage calendar ok", #calendarFree bflyRep);
      check ("butterfly arbitrage has notes", not (List.null (#notes bflyRep)));
      check ("SVI wing butterfly arbitrage detected", not (#butterflyFree sviBflyRep));
      check ("SVI wing butterfly negative density", #minDensityProxy sviBflyRep < 0.0)
    end

  fun testParallelShiftAndValidation () =
    let
      val s0 = VolSurface.flatBlack {id = "SHIFT", asOf = asOfDate, dayCount = dc, vol = 0.20}
      val sUp = VolSurface.parallelShiftVol (s0, 0.025)
      val sFloor = VolSurface.parallelShiftVol (s0, ~0.50)
      val sChain = VolSurface.parallelShiftVol (sFloor, 0.03)
      val sn0 = VolSurface.flatNormal {id = "NSHIFT", asOf = asOfDate, dayCount = dc, normalVol = 0.008}
      val snUp = VolSurface.parallelShiftVol (sn0, 0.002)
      val tooManySlices = Vector.tabulate (VolSurface.maxSlices + 1, fn i =>
        {
          expiry = Real.fromInt (i + 1) * 0.1,
          forward = 100.0,
          params = {a = 0.02, b = 0.05, rho = 0.0, m = 0.0, sigma = 0.2}
        })
    in
      check ("maxSlices = 128", VolSurface.maxSlices = 128);
      check ("parallelShiftVol up", approx (1.0e~15,
        VolSurface.impliedVolBlack sUp {expiry = 1.0, forward = 100.0, strike = 100.0}, 0.225));
      check ("parallelShiftVol floor at 1e-4", approx (1.0e~15,
        VolSurface.impliedVolBlack sFloor {expiry = 1.0, forward = 100.0, strike = 100.0}, 1.0e~4));
      check ("parallelShiftVol chained after floor", approx (1.0e~15,
        VolSurface.impliedVolBlack sChain {expiry = 1.0, forward = 100.0, strike = 100.0}, 0.0301));
      check ("parallelShiftVol on NormalBachelier", approx (1.0e~15,
        VolSurface.impliedVolNormal snUp {expiry = 1.0, forward = 0.0, strike = 0.0}, 0.010));
      Expect.raises ("flatBlack non-positive vol", isFinanceError, fn () =>
        VolSurface.flatBlack {id = "BAD", asOf = asOfDate, dayCount = dc, vol = 0.0});
      Expect.raises ("flatNormal negative vol", isFinanceError, fn () =>
        VolSurface.flatNormal {id = "BAD", asOf = asOfDate, dayCount = dc, normalVol = ~0.01});
      Expect.raises ("fromSviSlices > maxSlices", isFinanceError, fn () =>
        VolSurface.fromSviSlices {id = "BOMBS", asOf = asOfDate, dayCount = dc, slices = tooManySlices});
      Expect.raises ("SVI negative b rejected", isFinanceError, fn () =>
        VolSurface.sviTotalVariance {a = 0.04, b = ~0.1, rho = 0.0, m = 0.0, sigma = 0.2} 0.0);
      Expect.raises ("SVI |rho| >= 1 rejected", isFinanceError, fn () =>
        VolSurface.sviTotalVariance {a = 0.04, b = 0.1, rho = 1.0, m = 0.0, sigma = 0.2} 0.0);
      Expect.raises ("SVI minW < 0 rejected", isFinanceError, fn () =>
        VolSurface.sviTotalVariance {a = ~0.1, b = 0.1, rho = 0.0, m = 0.0, sigma = 0.2} 0.0);
      Expect.raises ("SABR alpha <= 0 rejected", isFinanceError, fn () =>
        VolSurface.sabrImpliedVolBlack {alpha = 0.0, beta = 0.5, rho = 0.0, nu = 0.2}
          {forward = 100.0, strike = 100.0, expiry = 1.0});
      Expect.raises ("SABR beta > 1 rejected", isFinanceError, fn () =>
        VolSurface.sabrImpliedVolBlack {alpha = 0.2, beta = 1.1, rho = 0.0, nu = 0.2}
          {forward = 100.0, strike = 100.0, expiry = 1.0});
      Expect.raises ("calibrateSviSlice < 3 quotes rejected", isFinanceError, fn () =>
        VolSurface.calibrateSviSlice {
          expiry = 1.0, forward = 100.0,
          strikes = Vector.fromList [90.0, 110.0],
          blackVols = Vector.fromList [0.22, 0.20]
        });
      Expect.raises ("calibrateSabrSlice < 3 quotes rejected", isFinanceError, fn () =>
        VolSurface.calibrateSabrSlice {
          expiry = 1.0, forward = 100.0, beta = 1.0,
          strikes = Vector.fromList [90.0, 110.0],
          vols = Vector.fromList [0.22, 0.20],
          quoteType = VolSurface.LognormalBlack
        });
      Expect.raises ("fromFxDeltaSlices mismatched rr10/bf10 rejected", isFinanceError, fn () =>
        VolSurface.fromFxDeltaSlices {
          id = "BAD-FX", asOf = asOfDate, dayCount = dc,
          slices = Vector.fromList [{
            expiry = 1.0, forward = 1.1, atmVol = 0.10,
            rr25 = 0.0, bf25 = 0.0, rr10 = SOME 0.01, bf10 = NONE
          }]
        });
      Expect.raises ("impliedVolBlackAtDate on or before asOf rejected", isFinanceError, fn () =>
        VolSurface.impliedVolBlackAtDate s0 {expiryDate = asOfDate, forward = 100.0, strike = 100.0})
    end

  fun testAuditRegressions () =
    let
      (* 1. SABR zOverX continuity across z = 1e-5 crossover without cancellation jump *)
      val sabrP = {alpha = 0.20, beta = 1.0, rho = ~0.70, nu = 0.50}
      val vBelow = VolSurface.sabrImpliedVolBlack sabrP {forward = 100.0, strike = 99.99961, expiry = 1.0}
      val vMid = VolSurface.sabrImpliedVolBlack sabrP {forward = 100.0, strike = 99.99960, expiry = 1.0}
      val vAbove = VolSurface.sabrImpliedVolBlack sabrP {forward = 100.0, strike = 99.99959, expiry = 1.0}
      val vAtm = VolSurface.sabrImpliedVolBlack sabrP {forward = 100.0, strike = 100.0, expiry = 1.0}

      (* 2. Extreme blackToNormalVol round-trip (large sigma * sqrt(T)) *)
      val fbHigh = VolSurface.flatBlack {id = "HIGH-B", asOf = asOfDate, dayCount = dc, vol = 1.5}
      val vnHigh = VolSurface.impliedVolNormal fbHigh {expiry = 10.0, forward = 100.0, strike = 50.0}
      val fnHigh = VolSurface.flatNormal {id = "HIGH-N", asOf = asOfDate, dayCount = dc, normalVol = vnHigh}
      val vbHighRt = VolSurface.impliedVolBlack fnHigh {expiry = 10.0, forward = 100.0, strike = 50.0}

      (* 3. Tiny normalToBlackVol (< 1e-8) not clamped at 1e-8 *)
      val fnTiny = VolSurface.flatNormal {id = "TINY-N", asOf = asOfDate, dayCount = dc, normalVol = 1.0e~10}
      val vbTiny = VolSurface.impliedVolBlack fnTiny {expiry = 1.0, forward = 100.0, strike = 100.0}
    in
      check ("SABR zOverX crossover at z=1e-5 is smooth and accurate",
        vBelow < vMid andalso vMid < vAbove
        andalso Real.abs (vBelow - 2.0 * vMid + vAbove) < 1.0e~13
        andalso approx (1.0e~6, vBelow, vAtm));
      check ("blackToNormalVol converges accurately for extreme variance (sigma=1.5, T=10)",
        approx (1.0e~5, vbHighRt, 1.5));
      check ("normalToBlackVol handles implied Black vol below 1e-8 without clamping",
        approx (1.0e~16, vbTiny, 1.0e~12))
    end

  val tests =
    Test.describe "finance/vol_surface" [
      Test.it "flat-and-conversions" testFlatAndConversions,
      Test.it "strike-grid" testStrikeGrid,
      Test.it "svi-eval-and-calibration" testSviEvalAndCalibration,
      Test.it "sabr-eval-continuity-and-calibration" testSabrEvalContinuityAndCalibration,
      Test.it "fx-delta-smile" testFxDeltaSmile,
      Test.it "dupire-local-vol" testDupireLocalVol,
      Test.it "arbitrage-diagnostics" testArbitrageDiagnostics,
      Test.it "parallel-shift-and-validation" testParallelShiftAndValidation,
      Test.it "audit-regressions" testAuditRegressions
    ]
end

structure VolSurfaceTestsMain =
  Main (struct val name = "finance/vol_surface" val tests = VolSurfaceTests.tests end)
val () = VolSurfaceTestsMain.main ()
