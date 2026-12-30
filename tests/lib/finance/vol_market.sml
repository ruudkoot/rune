(* libraries: test/unit random digest calendar math/float stats/core tensor finance *)
(* Unit tests for Market (fixings, PSD correlations & Higham 2002 repair,
   FX spot graph & forwards, equity forwards, recipes, cycle detection,
   Sha256 component fingerprints, selective applyBump, rollAsOf) and
   SyntheticMarket (NSS curves, SVI/SABR arbitrage-free surfaces, 7-tier CDS,
   PSD correlations, OU/GBM fixing histories, and standardMultiCurrency). *)
structure VolMarketTests =
struct
  val check = Expect.that
  val asOfDate = CivilDate.fromYmd {year = 2026, month = 6, day = 15}
  val dc = BusinessCalendar.Act365Fixed
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isFinanceError (ex : exn) : bool =
    case ex of
      FinanceError.Error _ => true
    | _ => false

  fun isLowerTriangular (m : Tensor.f64) : bool =
    let
      val shp = Tensor.shape m
      val n = Tensor.dim (m, 0)
      fun go (i, j) =
        if i >= n then true
        else if j >= n then go (i + 1, i + 2)
        else if Real.abs (Tensor.get (m, [i, j])) > 1.0e~15 then false
        else go (i, j + 1)
    in
      List.length shp = 2 andalso List.nth (shp, 0) = List.nth (shp, 1) andalso go (0, 1)
    end

  fun maxAbsDiffMat (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val r = Tensor.dim (a, 0)
      val c = Tensor.dim (a, 1)
      fun go (i, j, best) =
        if i >= r then best
        else if j >= c then go (i + 1, 0, best)
        else
          let val d = Real.abs (Tensor.get (a, [i, j]) - Tensor.get (b, [i, j]))
          in go (i, j + 1, Real.max (best, d)) end
    in
      go (0, 0, 0.0)
    end

  fun checkCholeskyReconstruction (cm : Market.correlation_matrix) : real =
    let
      val sigma = Market.correlationMatrix cm
      val l = Market.choleskyFactor cm
      val recon = Blas.matmul (l, Tensor.transpose l)
    in
      maxAbsDiffMat (recon, sigma)
    end

  fun isValidHex64 (s : string) : bool =
    String.size s = 64
    andalso CharVector.all (fn ch =>
      (ch >= #"0" andalso ch <= #"9") orelse (ch >= #"a" andalso ch <= #"f")) s

  fun matFromLists (rows : real list list) : Tensor.f64 =
    let
      val r = List.length rows
      val c = case rows of [] => 0 | row :: _ => List.length row
    in
      Tensor.fromList TensorDtype.f64 ([r, c], List.concat rows)
    end

  (* ---- 1. Fixings Store & Bump Isolation ---- *)

  fun testFixingsAndIsolation () =
    let
      val d1 = CivilDate.fromYmd {year = 2026, month = 1, day = 2}
      val d2 = CivilDate.fromYmd {year = 2026, month = 1, day = 5}
      val d3 = CivilDate.fromYmd {year = 2026, month = 1, day = 6}
      val fx0 = Market.emptyFixings
      val fx1 = Market.addFixing (fx0, "USD-SOFR", d1, 0.0425)
      val fx2 = Market.addFixings (fx1, "USD-SOFR", [(d2, 0.0430), (d3, 0.0428)])
      val fx3 = Market.recordDefault (fx2, "DEFAULTED-CO", {defaultDate = d2, realizedRecovery = 0.32})
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val m0 = Market.empty asOfDate
      val m1 = Market.withYieldCurve (m0, YieldCurve.flat {
        id = "USD-SOFR", currency = Money.usd, asOf = asOfDate, continuousRate = 0.04, dayCount = dc
      })
      val (_, _) = Market.applyBump (m1, (Money.RatePillar {curveId = "USD-SOFR", tenor = "ALL"}, Market.ShiftAbsolute 0.005))
    in
      check ("emptyFixings lookup is NONE", not (Option.isSome (Market.lookupFixing (fx0, "USD-SOFR", d1))));
      check ("addFixing lookup exact",
        case Market.lookupFixing (fx1, "USD-SOFR", d1) of
          SOME v => approx (1.0e~15, v, 0.0425)
        | NONE => false);
      check ("addFixings requireFixing d2", approx (1.0e~15, Market.requireFixing (fx2, "USD-SOFR", d2), 0.0430));
      check ("addFixings requireFixing d3", approx (1.0e~15, Market.requireFixing (fx2, "USD-SOFR", d3), 0.0428));
      check ("recordDefault lookupDefault",
        case Market.lookupDefault (fx3, "DEFAULTED-CO") of
          SOME {defaultDate, realizedRecovery} =>
            defaultDate = d2 andalso approx (1.0e~15, realizedRecovery, 0.32)
        | NONE => false);
      check ("lookupDefault missing is NONE", not (Option.isSome (Market.lookupDefault (fx3, "ALIVE-CO"))));
      check ("fixings isolated from Market.applyBump",
        approx (1.0e~15, Market.requireFixing (fx3, "USD-SOFR", d1), 0.0425));
      Expect.raises ("requireFixing missing raises", isFinanceError, fn () =>
        Market.requireFixing (fx2, "USD-SOFR", asOfDate));
      check ("requireFixing missing error zero-pads 4-digit year in ISO date",
        (ignore (Market.requireFixing (fx0, "USD-SOFR", CivilDate.fromYmd {year = 42, month = 3, day = 5})); false)
        handle FinanceError.Error {message, ...} => String.isSubstring "0042-03-05" message);
      Expect.raises ("addFixing NaN raises", isFinanceError, fn () =>
        Market.addFixing (fx0, "USD-SOFR", d1, nanVal));
      Expect.raises ("addFixing Inf raises", isFinanceError, fn () =>
        Market.addFixing (fx0, "USD-SOFR", d1, infVal));
      Expect.raises ("addFixing empty indexId raises", isFinanceError, fn () =>
        Market.addFixing (fx0, "", d1, 0.04));
      Expect.raises ("recordDefault recovery < 0 raises", isFinanceError, fn () =>
        Market.recordDefault (fx0, "BAD", {defaultDate = d1, realizedRecovery = ~0.01}));
      Expect.raises ("recordDefault recovery > 1 raises", isFinanceError, fn () =>
        Market.recordDefault (fx0, "BAD", {defaultDate = d1, realizedRecovery = 1.01}))
    end

  (* ---- 2. Correlations, Rank-Deficient PSD, Higham (2002) & FX Sign-Flip ---- *)

  fun testCorrelationsAndHigham () =
    let
      val f0 = Vector.fromList ([] : string list)
      val cm0 = Market.identityCorrelation f0
      val f3 = Vector.fromList ["FX:EUR/USD", "EQ:SPX", "CR:ACME"]
      val cmId = Market.identityCorrelation f3

      (* Strictly positive definite 3x3 *)
      val spdMat = matFromLists [
        [1.0, 0.45, ~0.30],
        [0.45, 1.0, ~0.55],
        [~0.30, ~0.55, 1.0]
      ]
      val cmSpd = Market.correlationFromMatrix (f3, spdMat)
      val lSpd = Market.choleskyFactor cmSpd
      val errSpd = checkCholeskyReconstruction cmSpd

      (* Exact rank-1 singular PSD matrix: all correlations = 1.0 *)
      val rank1Mat = matFromLists [
        [1.0, 1.0, 1.0],
        [1.0, 1.0, 1.0],
        [1.0, 1.0, 1.0]
      ]
      val cmRank1 = Market.correlationFromMatrix (f3, rank1Mat)
      val lRank1 = Market.choleskyFactor cmRank1
      val errRank1 = checkCholeskyReconstruction cmRank1

      (* Rank-2 singular PSD 4x4 matrix *)
      val f4 = Vector.fromList ["A", "B", "C", "D"]
      val rank2Mat = matFromLists [
        [1.0, 0.6, 1.0, ~0.6],
        [0.6, 1.0, 0.6, ~1.0],
        [1.0, 0.6, 1.0, ~0.6],
        [~0.6, ~1.0, ~0.6, 1.0]
      ]
      val cmRank2 = Market.correlationFromMatrix (f4, rank2Mat)
      val lRank2 = Market.choleskyFactor cmRank2
      val errRank2 = checkCholeskyReconstruction cmRank2

      (* Blatantly non-PSD 3x3 matrix repaired via Higham (2002) *)
      val badMat = matFromLists [
        [1.0, 0.9, 0.9],
        [0.9, 1.0, ~0.9],
        [0.9, ~0.9, 1.0]
      ]
      val cmFixed = Market.nearestCorrelationMatrix {maxIters = 200, tol = 1.0e~12} (f3, badMat)
      val fixedMat = Market.correlationMatrix cmFixed
      val lFixed = Market.choleskyFactor cmFixed
      val errFixed = checkCholeskyReconstruction cmFixed
      (* Exact Higham (2002) optimum for [[1,0.9,0.9],[0.9,1,-0.9],[0.9,-0.9,1]] is [[1,0.5,0.5],[0.5,1,-0.5],[0.5,-0.5,1]] *)
      val exactHigham3 = matFromLists [
        [1.0, 0.5, 0.5],
        [0.5, 1.0, ~0.5],
        [0.5, ~0.5, 1.0]
      ]
      val highamOptErr = maxAbsDiffMat (fixedMat, exactHigham3)
      (* Must pass strict correlationFromMatrix validation *)
      val _ = Market.correlationFromMatrix (f3, fixedMat)

      (* Asymmetric + non-PSD 5x5 matrix repaired via Higham (2002) *)
      val f5 = Vector.fromList ["F1", "F2", "F3", "F4", "F5"]
      val badMat5 = matFromLists [
        [1.0,  0.95, 0.85, 0.80, ~0.70],
        [0.91, 1.0,  0.90, ~0.85, 0.75],
        [0.85, 0.90, 1.0,  0.80,  0.80],
        [0.80, ~0.85, 0.80, 1.0, ~0.90],
        [~0.70, 0.75, 0.80, ~0.90, 1.0]
      ]
      val cmFixed5 = Market.nearestCorrelationMatrix {maxIters = 300, tol = 1.0e~12} (f5, badMat5)
      val fixedMat5 = Market.correlationMatrix cmFixed5
      val errFixed5 = checkCholeskyReconstruction cmFixed5
      val _ = Market.correlationFromMatrix (f5, fixedMat5)

      fun checkSymUnitBounds (m : Tensor.f64) : bool =
        let
          val n = Tensor.dim (m, 0)
          fun go (i, j) =
            if i >= n then true
            else if j >= n then go (i + 1, 0)
            else
              let
                val aij = Tensor.get (m, [i, j])
                val aji = Tensor.get (m, [j, i])
              in
                if i = j then Real.abs (aij - 1.0) <= 1.0e~14 andalso go (i, j + 1)
                else Real.abs (aij - aji) <= 1.0e~14
                     andalso aij >= ~1.0 andalso aij <= 1.0
                     andalso go (i, j + 1)
              end
        in
          go (0, 0)
        end
    in
      check ("empty identityCorrelation 0x0",
        Vector.length (Market.correlationFactors cm0) = 0
        andalso Tensor.shape (Market.correlationMatrix cm0) = [0, 0]);
      check ("identityCorrelation diagonal 1 and off-diag 0",
        approx (1.0e~15, Market.correlationOf (cmId, "EQ:SPX", "EQ:SPX"), 1.0)
        andalso approx (1.0e~15, Market.correlationOf (cmId, "EQ:SPX", "CR:ACME"), 0.0));
      check ("SPD Cholesky lower triangular", isLowerTriangular lSpd);
      check ("SPD ||L*L^T - Sigma||_inf < 1e-12", errSpd < 1.0e~12);
      check ("Rank-1 PSD Cholesky lower triangular", isLowerTriangular lRank1);
      check ("Rank-1 PSD ||L*L^T - Sigma||_inf < 1e-12", errRank1 < 1.0e~12);
      check ("Rank-2 PSD Cholesky lower triangular", isLowerTriangular lRank2);
      check ("Rank-2 PSD ||L*L^T - Sigma||_inf < 1e-12", errRank2 < 1.0e~12);
      check ("Higham 3x3 symmetric unit-diag bounds", checkSymUnitBounds fixedMat);
      check ("Higham 3x3 matches exact analytical optimum < 1e-11", highamOptErr < 1.0e~11);
      check ("Higham 3x3 Cholesky lower triangular", isLowerTriangular lFixed);
      check ("Higham 3x3 ||L*L^T - Sigma||_inf < 1e-12", errFixed < 1.0e~12);
      check ("Higham 5x5 symmetric unit-diag bounds", checkSymUnitBounds fixedMat5);
      check ("Higham 5x5 ||L*L^T - Sigma||_inf < 1e-12", errFixed5 < 1.0e~12);
      (* Cross-module factor name conventions *)
      check ("FX:EUR/USD vs FX:USD/EUR = -1.0 (present)",
        approx (1.0e~15, Market.correlationOf (cmSpd, "FX:EUR/USD", "FX:USD/EUR"), ~1.0));
      check ("FX:GBP/JPY vs FX:JPY/GBP = -1.0 (absent)",
        approx (1.0e~15, Market.correlationOf (cmSpd, "FX:GBP/JPY", "FX:JPY/GBP"), ~1.0));
      check ("FX inverse sign flip vs EQ:SPX",
        approx (1.0e~15, Market.correlationOf (cmSpd, "FX:USD/EUR", "EQ:SPX"), ~0.45));
      check ("EQ alias SPX resolves to EQ:SPX",
        approx (1.0e~15, Market.correlationOf (cmSpd, "SPX", "FX:EUR/USD"), 0.45));
      check ("CR alias ACME resolves to CR:ACME",
        approx (1.0e~15, Market.correlationOf (cmSpd, "ACME", "SPX"), ~0.55));
      check ("unknown factor correlation = 0.0",
        approx (1.0e~15, Market.correlationOf (cmSpd, "EQ:SPX", "EQ:UNKNOWN"), 0.0));
      Expect.raises ("non-PSD rejected by correlationFromMatrix", isFinanceError, fn () =>
        Market.correlationFromMatrix (f3, badMat));
      Expect.raises ("duplicate factor rejected", isFinanceError, fn () =>
        Market.identityCorrelation (Vector.fromList ["A", "B", "A"]));
      Expect.raises ("asymmetric rejected by correlationFromMatrix", isFinanceError, fn () =>
        Market.correlationFromMatrix (Vector.fromList ["A", "B"], matFromLists [[1.0, 0.2], [0.3, 1.0]]));
      Expect.raises ("non-unit diagonal rejected", isFinanceError, fn () =>
        Market.correlationFromMatrix (Vector.fromList ["A", "B"], matFromLists [[1.0, 0.2], [0.2, 0.9]]));
      Expect.raises ("out-of-range entry rejected", isFinanceError, fn () =>
        Market.correlationFromMatrix (Vector.fromList ["A", "B"], matFromLists [[1.0, 1.2], [1.2, 1.0]]));
      Expect.raises ("nearestCorrelationMatrix maxIters = 0 rejected", isFinanceError, fn () =>
        Market.nearestCorrelationMatrix {maxIters = 0, tol = 1.0e~12} (f3, badMat));
      Expect.raises ("nearestCorrelationMatrix 1x1 NaN rejected", isFinanceError, fn () =>
        Market.nearestCorrelationMatrix {maxIters = 10, tol = 1.0e~12}
          (Vector.fromList ["X"], matFromLists [[0.0 / 0.0]]))
    end

  (* ---- 3. FX Spot Graph & Covered Interest Parity Forward ---- *)

  fun testFxGraphAndForwards () =
    let
      val cUsd = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOfDate, continuousRate = 0.05, dayCount = dc}
      val cEur = YieldCurve.flat {id = "EUR-OIS", currency = Money.eur, asOf = asOfDate, continuousRate = 0.03, dayCount = dc}
      val cGbp = YieldCurve.flat {id = "GBP-OIS", currency = Money.gbp, asOf = asOfDate, continuousRate = 0.045, dayCount = dc}
      val cJpy = YieldCurve.flat {id = "JPY-OIS", currency = Money.jpy, asOf = asOfDate, continuousRate = 0.005, dayCount = dc}

      val m0 = Market.empty asOfDate
      val m1 = Market.withYieldCurve (m0, cUsd)
      val m2 = Market.withYieldCurve (m1, cEur)
      val m3 = Market.withYieldCurve (m2, cGbp)
      val m4 = Market.withYieldCurve (m3, cJpy)
      val m5 = Market.withCurrencyDiscountCurve (m4, Money.usd, "USD-OIS")
      val m6 = Market.withCurrencyDiscountCurve (m5, Money.eur, "EUR-OIS")
      val m7 = Market.withCurrencyDiscountCurve (m6, Money.gbp, "GBP-OIS")
      val m8 = Market.withCurrencyDiscountCurve (m7, Money.jpy, "JPY-OIS")
      val m9 = Market.withFxSpot (m8, Money.eur, Money.usd, 1.08)
      val m10 = Market.withFxSpot (m9, Money.gbp, Money.usd, 1.27)
      val m = Market.withFxSpot (m10, Money.usd, Money.jpy, 152.0)

      val mat1Y = CivilDate.addDays (asOfDate, 365)
      val fwdEurUsd = Market.fxForward (m, Money.eur, Money.usd, mat1Y)
      val expectedFwd = 1.08 * Math.exp (~0.03 * 1.0) / Math.exp (~0.05 * 1.0)
      val fwdEurJpy = Market.fxForward (m, Money.eur, Money.jpy, mat1Y)
      val expectedEurJpy = (1.08 * 152.0) * Math.exp (~0.03 * 1.0) / Math.exp (~0.005 * 1.0)
      val fwdAtAsOf = Market.fxForward (m, Money.eur, Money.usd, asOfDate)
      val fwdPast = Market.fxForward (m, Money.eur, Money.usd, CivilDate.addDays (asOfDate, ~10))

      (* Overwriting inverse edge replaces without contradiction *)
      val mOver = Market.withFxSpot (m, Money.usd, Money.eur, 0.90)
    in
      check ("fxSpot same ccy = 1.0", approx (1.0e~15, Market.fxSpot (m, Money.usd, Money.usd), 1.0));
      check ("fxSpot direct EUR/USD", approx (1.0e~15, Market.fxSpot (m, Money.eur, Money.usd), 1.08));
      check ("fxSpot inverse USD/EUR", approx (1.0e~15, Market.fxSpot (m, Money.usd, Money.eur), 1.0 / 1.08));
      check ("fxSpot cross EUR/GBP via USD", approx (1.0e~14, Market.fxSpot (m, Money.eur, Money.gbp), 1.08 / 1.27));
      check ("fxSpot cross EUR/JPY via USD", approx (1.0e~13, Market.fxSpot (m, Money.eur, Money.jpy), 1.08 * 152.0));
      check ("fxSpot cross GBP/JPY via USD", approx (1.0e~13, Market.fxSpot (m, Money.gbp, Money.jpy), 1.27 * 152.0));
      check ("fxSpot inverse overwrite consistency", approx (1.0e~14, Market.fxSpot (mOver, Money.eur, Money.usd), 1.0 / 0.90));
      check ("fxForward CIP EUR/USD exact", approx (1.0e~14, fwdEurUsd, expectedFwd));
      check ("fxForward CIP EUR/JPY exact", approx (1.0e~12, fwdEurJpy, expectedEurJpy));
      check ("fxForward at asOf = spot", approx (1.0e~15, fwdAtAsOf, 1.08));
      check ("fxForward before asOf = spot", approx (1.0e~15, fwdPast, 1.08));
      check ("fxForward same ccy = 1.0", approx (1.0e~15, Market.fxForward (m, Money.eur, Money.eur, mat1Y), 1.0));
      Expect.raises ("fxSpot disconnected currency raises", isFinanceError, fn () =>
        Market.fxSpot (m, Money.eur, Money.chf));
      Expect.raises ("withFxSpot same currency raises", isFinanceError, fn () =>
        Market.withFxSpot (m, Money.usd, Money.usd, 1.0));
      Expect.raises ("withFxSpot non-positive rate raises", isFinanceError, fn () =>
        Market.withFxSpot (m, Money.eur, Money.chf, 0.0))
    end

  (* ---- 4. Equity Forward (Continuous Yield & Discrete Ex-Date Dividends) ---- *)

  fun testEquityForwards () =
    let
      val cUsd = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOfDate, continuousRate = 0.05, dayCount = dc}
      val dPast = CivilDate.addDays (asOfDate, ~5)
      val dAsOf = asOfDate
      val dDiv1 = CivilDate.addDays (asOfDate, 90)
      val dDiv2 = CivilDate.addDays (asOfDate, 270)
      val dMat = CivilDate.addDays (asOfDate, 365)
      val dAfter = CivilDate.addDays (asOfDate, 450)

      val m0 = Market.withYieldCurve (Market.empty asOfDate, cUsd)
      val m1 = Market.withEquity (m0, {
        ticker = "CONT",
        currency = Money.usd,
        spot = 100.0,
        dividendYield = 0.02,
        discreteDividends = [],
        discountCurveId = "USD-OIS",
        volSurfaceId = "V"
      })
      val m2 = Market.withEquity (m1, {
        ticker = "DISC",
        currency = Money.usd,
        spot = 100.0,
        dividendYield = 0.0,
        discreteDividends = [
          {exDate = dPast, cashAmount = 5.0},
          {exDate = dAsOf, cashAmount = 5.0},
          {exDate = dDiv1, cashAmount = 2.0},
          {exDate = dDiv2, cashAmount = 3.0},
          {exDate = dAfter, cashAmount = 4.0}
        ],
        discountCurveId = "USD-OIS",
        volSurfaceId = "V"
      })
      val m3 = Market.withEquity (m2, {
        ticker = "BOTH",
        currency = Money.usd,
        spot = 200.0,
        dividendYield = 0.01,
        discreteDividends = [{exDate = dDiv1, cashAmount = 1.5}],
        discountCurveId = "USD-OIS",
        volSurfaceId = "V"
      })

      val pT = Math.exp (~0.05 * 1.0)
      val p1 = Math.exp (~0.05 * (90.0 / 365.0))
      val p2 = Math.exp (~0.05 * (270.0 / 365.0))
      val expCont = 100.0 * Math.exp (~0.02 * 1.0) / pT
      val expDisc = (100.0 - (2.0 * p1 + 3.0 * p2)) / pT
      val expBoth = (200.0 * Math.exp (~0.01 * 1.0) - 1.5 * p1) / pT
    in
      check ("equityForward continuous div yield exact",
        approx (1.0e~12, Market.equityForward (m3, "CONT", dMat), expCont));
      check ("equityForward discrete dividends exact (ignores <= asOf and > mat)",
        approx (1.0e~12, Market.equityForward (m3, "DISC", dMat), expDisc));
      check ("equityForward combined q + discrete div exact",
        approx (1.0e~12, Market.equityForward (m3, "BOTH", dMat), expBoth));
      check ("equityForward at asOf = spot",
        approx (1.0e~15, Market.equityForward (m3, "DISC", asOfDate), 100.0));
      Expect.raises ("withEquity non-positive spot raises", isFinanceError, fn () =>
        Market.withEquity (m0, {
          ticker = "BAD", currency = Money.usd, spot = 0.0, dividendYield = 0.0,
          discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "V"
        }));
      Expect.raises ("withEquity negative dividend raises", isFinanceError, fn () =>
        Market.withEquity (m0, {
          ticker = "BAD", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
          discreteDividends = [{exDate = dDiv1, cashAmount = ~1.0}],
          discountCurveId = "USD-OIS", volSurfaceId = "V"
        }))
    end

  (* ---- 5. Bootstrapped Recipes, Cycle Rejection & Sha256 Fingerprints ---- *)

  fun testRecipesCycleAndFingerprints () =
    let
      val rng0 = Random.fromSeed 0w42
      val (hsOis, rng1) = SyntheticMarket.genYieldHelpers {
        asOf = asOfDate, currency = Money.usd, calendar = BusinessCalendar.usFederal,
        shape = SyntheticMarket.NormalUpward, iborBasisBps = NONE, jitterBps = 0.0
      } rng0
      val (hsProj, _) = SyntheticMarket.genYieldHelpers {
        asOf = asOfDate, currency = Money.usd, calendar = BusinessCalendar.usFederal,
        shape = SyntheticMarket.NormalUpward, iborBasisBps = SOME 15.0, jitterBps = 0.0
      } rng1

      val m0 = Market.empty asOfDate
      val m1 = Market.withBootstrappedDiscountCurve (m0, {
        id = "A", currency = Money.usd, dayCount = dc, interp = YieldCurve.LogLinearDiscount, helpers = hsOis
      })
      val m2 = Market.withBootstrappedProjectionCurve (m1, {
        id = "B", currency = Money.usd, dayCount = dc, interp = YieldCurve.LogLinearDiscount,
        discountCurveId = "A", helpers = hsProj
      })

      val fp1 = Market.fingerprint m2
      val fpA = Market.componentFingerprint (m2, Money.YieldCurveId "A")
      val fpB = Market.componentFingerprint (m2, Money.YieldCurveId "B")
      val fpMissing = Market.componentFingerprint (m2, Money.YieldCurveId "NO-SUCH-CURVE")
    in
      check ("fingerprint is 64-char Sha256 hex", isValidHex64 fp1);
      check ("componentFingerprint A is 64-char Sha256 hex", isValidHex64 fpA);
      check ("distinct curves have distinct fingerprints", fpA <> fpB andalso fpA <> fpMissing);
      Expect.raises ("self-cycle projection curve rejected", isFinanceError, fn () =>
        Market.withBootstrappedProjectionCurve (m1, {
          id = "A", currency = Money.usd, dayCount = dc, interp = YieldCurve.LogLinearDiscount,
          discountCurveId = "A", helpers = hsProj
        }));
      Expect.raises ("2-node cycle A -> B -> A rejected", isFinanceError, fn () =>
        Market.withBootstrappedProjectionCurve (m2, {
          id = "A", currency = Money.usd, dayCount = dc, interp = YieldCurve.LogLinearDiscount,
          discountCurveId = "B", helpers = hsProj
        }));
      Expect.raises ("missing discount curve rejected", isFinanceError, fn () =>
        Market.withBootstrappedProjectionCurve (m0, {
          id = "B", currency = Money.usd, dayCount = dc, interp = YieldCurve.LogLinearDiscount,
          discountCurveId = "MISSING", helpers = hsProj
        }))
    end

  (* ---- 6. Selective applyBump & Dependency Propagation ---- *)

  fun testSelectiveApplyBump () =
    let
      val {market = m, ...} = SyntheticMarket.standardMultiCurrency asOfDate (Random.fromSeed 0w20261208)

      (* 6a. Bump USD-SOFR 5Y pillar by +1 bp *)
      val zUsd5Before = YieldCurve.zeroRateAtTime (Market.yieldCurve (m, "USD-SOFR"), 5.0)
      val fpEurBefore = Market.componentFingerprint (m, Money.YieldCurveId "EUR-ESTR")
      val fpGbpBefore = Market.componentFingerprint (m, Money.YieldCurveId "GBP-SONIA")
      val fpJpyBefore = Market.componentFingerprint (m, Money.YieldCurveId "JPY-TONA")
      val fpEuroFinBefore = Market.componentFingerprint (m, Money.CreditCurveId "EURO-FIN")
      val fpBritIndBefore = Market.componentFingerprint (m, Money.CreditCurveId "BRIT-IND")
      val fpSpxBefore = Market.componentFingerprint (m, Money.EquitySpotId "SPX")
      val fpSpxVolBefore = Market.componentFingerprint (m, Money.VolSurfaceId "SPX-VOL")
      val fpEurUsdVolBefore = Market.componentFingerprint (m, Money.VolSurfaceId "EURUSD-VOL")
      val fpCorrBefore = Market.componentFingerprint (m, Money.CorrelationMatrixId)
      val fpUsdSofrBefore = Market.componentFingerprint (m, Money.YieldCurveId "USD-SOFR")
      val fpUsdLiborBefore = Market.componentFingerprint (m, Money.YieldCurveId "USD-LIBOR3M")
      val fpAcmeBefore = Market.componentFingerprint (m, Money.CreditCurveId "ACME-CORP")

      val (mUsdBump, dirtyUsd) = Market.applyBump (m, (
        Money.RatePillar {curveId = "USD-SOFR", tenor = "5Y"},
        Market.ShiftAbsolute 0.0001
      ))
      val zUsd5After = YieldCurve.zeroRateAtTime (Market.yieldCurve (mUsdBump, "USD-SOFR"), 5.0)

      (* 6b. Bump USD-LIBOR3M 3Y pillar: must dirty ONLY USD-LIBOR3M *)
      val (mProjBump, dirtyProj) = Market.applyBump (m, (
        Money.RatePillar {curveId = "USD-LIBOR3M", tenor = "3Y"},
        Market.ShiftAbsolute 0.0001
      ))

      (* 6c. Bump SPX spot +1% relative: must dirty ONLY EquitySpotId "SPX" *)
      val fpSpxDivBefore = Market.componentFingerprint (m, Money.DividendCurveId "SPX")
      val (mSpxBump, dirtySpx) = Market.applyBump (m, (
        Money.EquitySpotFactor {ticker = "SPX"},
        Market.ShiftRelative 0.01
      ))

      (* 6d. Bump SPX dividend yield +10 bps *)
      val (mDivBump, dirtyDiv) = Market.applyBump (m, (
        Money.DividendFactor {ticker = "SPX"},
        Market.ShiftAbsolute 0.001
      ))

      (* 6e. Bump EUR/USD spot +1% relative: GBP/USD & USD/JPY remain clean *)
      val fpGbpUsdBefore = Market.componentFingerprint (m, Money.FxSpotId (Money.gbp, Money.usd))
      val fpUsdJpyBefore = Market.componentFingerprint (m, Money.FxSpotId (Money.usd, Money.jpy))
      val fpEurGbpBefore = Market.componentFingerprint (m, Money.FxSpotId (Money.eur, Money.gbp))
      val (mFxBump, dirtyFx) = Market.applyBump (m, (
        Money.FxSpotFactor {base = Money.eur, quote = Money.usd},
        Market.ShiftRelative 0.01
      ))

      (* 6f. Bump SPX-VOL parallel +1% vol & localized 1Y ATM node *)
      val vSpx1YBefore = VolSurface.impliedVolBlack (Market.volSurface (m, "SPX-VOL")) {expiry = 1.0, forward = 100.0, strike = 100.0}
      val vSpx5YBefore = VolSurface.impliedVolBlack (Market.volSurface (m, "SPX-VOL")) {expiry = 5.0, forward = 100.0, strike = 100.0}
      val (mVolPar, dirtyVolPar) = Market.applyBump (m, (
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "ALL", strikeOrDelta = "ALL"},
        Market.ShiftAbsolute 0.01
      ))
      val vSpx1YPar = VolSurface.impliedVolBlack (Market.volSurface (mVolPar, "SPX-VOL")) {expiry = 1.0, forward = 100.0, strike = 100.0}
      val (mVolNode, dirtyVolNode) = Market.applyBump (m, (
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "1Y", strikeOrDelta = "ATM"},
        Market.ShiftAbsolute 0.01
      ))
      val vSpx1YNode = VolSurface.impliedVolBlack (Market.volSurface (mVolNode, "SPX-VOL")) {expiry = 1.0, forward = 100.0, strike = 100.0}
      val vSpx5YNode = VolSurface.impliedVolBlack (Market.volSurface (mVolNode, "SPX-VOL")) {expiry = 5.0, forward = 100.0, strike = 100.0}

      (* 6g. Bump ACME-CORP 5Y CDS +1 bp *)
      val sAcme5Before = CreditCurve.survivalAtTime (Market.creditCurve (m, "ACME-CORP"), 5.0)
      val fpRuneBankBefore = Market.componentFingerprint (m, Money.CreditCurveId "RUNE-BANK")
      val (mCdsBump, dirtyCds) = Market.applyBump (m, (
        Money.CreditPillar {entityId = "ACME-CORP", tenor = "5Y"},
        Market.ShiftAbsolute 0.0001
      ))
      val sAcme5After = CreditCurve.survivalAtTime (Market.creditCurve (mCdsBump, "ACME-CORP"), 5.0)

      (* 6h. Bump correlation pair with reversed FX sign *)
      val cBefore = Market.correlationOf (Market.correlations m, "EQ:SPX", "FX:USD/EUR")
      val (mCorrBump, dirtyCorr) = Market.applyBump (m, (
        Money.CorrelationFactor {factorA = "EQ:SPX", factorB = "FX:USD/EUR"},
        Market.ShiftAbsolute 0.05
      ))
      val cAfter = Market.correlationOf (Market.correlations mCorrBump, "EQ:SPX", "FX:USD/EUR")

      (* 6i. Parallel USD-SOFR bump *)
      val (mParRate, dirtyParRate) = Market.applyBump (m, (
        Money.RatePillar {curveId = "USD-SOFR", tenor = "ALL"},
        Market.ShiftAbsolute 0.0001
      ))
      val zUsd10Before = YieldCurve.zeroRateAtTime (Market.yieldCurve (m, "USD-SOFR"), 10.0)
      val zUsd10After = YieldCurve.zeroRateAtTime (Market.yieldCurve (mParRate, "USD-SOFR"), 10.0)

      (* 6j. NormalBachelier vol surface ShiftAbsolute, ShiftRelative, OverrideValue *)
      val vSwpt0 = VolSurface.impliedVolNormal (Market.volSurface (m, "USD-SWPT-VOL")) {expiry = 2.0, forward = 0.04, strike = 0.04}
      val (mSwptAbs, _) = Market.applyBump (m, (
        Money.VolFactor {surfaceId = "USD-SWPT-VOL", expiry = "ALL", strikeOrDelta = "ALL"},
        Market.ShiftAbsolute 0.001
      ))
      val vSwptAbs = VolSurface.impliedVolNormal (Market.volSurface (mSwptAbs, "USD-SWPT-VOL")) {expiry = 2.0, forward = 0.04, strike = 0.04}
      val (mSwptRel, _) = Market.applyBump (m, (
        Money.VolFactor {surfaceId = "USD-SWPT-VOL", expiry = "ALL", strikeOrDelta = "ALL"},
        Market.ShiftRelative 0.10
      ))
      val vSwptRel = VolSurface.impliedVolNormal (Market.volSurface (mSwptRel, "USD-SWPT-VOL")) {expiry = 2.0, forward = 0.04, strike = 0.04}
      val (mSwptOvr, _) = Market.applyBump (m, (
        Money.VolFactor {surfaceId = "USD-SWPT-VOL", expiry = "ALL", strikeOrDelta = "ALL"},
        Market.OverrideValue 0.012
      ))
      val vSwptOvr = VolSurface.impliedVolNormal (Market.volSurface (mSwptOvr, "USD-SWPT-VOL")) {expiry = 2.0, forward = 0.04, strike = 0.04}

      (* 6k. Pre-built yield & credit curve ShiftRelative and OverrideValue *)
      val mPre = Market.withCreditCurve (
        Market.withYieldCurve (Market.empty asOfDate,
          YieldCurve.flat {id = "FLAT-Y", currency = Money.usd, asOf = asOfDate, continuousRate = 0.04, dayCount = dc}),
        CreditCurve.flat {entityId = "FLAT-C", currency = Money.usd, asOf = asOfDate, hazardRate = 0.02, recoveryRate = 0.4, dayCount = dc})
      val (mPreYRel, _) = Market.applyBump (mPre, (Money.RatePillar {curveId = "FLAT-Y", tenor = "ALL"}, Market.ShiftRelative 0.25))
      val (mPreYOvr, _) = Market.applyBump (mPre, (Money.RatePillar {curveId = "FLAT-Y", tenor = "ALL"}, Market.OverrideValue 0.06))
      val (mPreCRel, _) = Market.applyBump (mPre, (Money.CreditPillar {entityId = "FLAT-C", tenor = "ALL"}, Market.ShiftRelative 0.50))
      val (mPreCOvr, _) = Market.applyBump (mPre, (Money.CreditPillar {entityId = "FLAT-C", tenor = "ALL"}, Market.OverrideValue 0.05))
    in
      check ("USD-SOFR 5Y bump increases 5Y zero rate", zUsd5After > zUsd5Before + 5.0e~5);
      check ("USD-SOFR bump dirties USD-SOFR", Money.idMember (dirtyUsd, Money.YieldCurveId "USD-SOFR"));
      check ("USD-SOFR bump dirties dependent USD-LIBOR3M", Money.idMember (dirtyUsd, Money.YieldCurveId "USD-LIBOR3M"));
      check ("USD-SOFR bump dirties USD credit curves",
        Money.idMember (dirtyUsd, Money.CreditCurveId "ACME-CORP")
        andalso Money.idMember (dirtyUsd, Money.CreditCurveId "RUNE-BANK")
        andalso Money.idMember (dirtyUsd, Money.CreditCurveId "SOV-AAA")
        andalso Money.idMember (dirtyUsd, Money.CreditCurveId "HIGH-YIELD"));
      check ("USD-SOFR bump does NOT dirty non-USD curves/credits/eq/vol/corr",
        not (Money.idMember (dirtyUsd, Money.YieldCurveId "EUR-ESTR"))
        andalso not (Money.idMember (dirtyUsd, Money.YieldCurveId "EUR-EURIBOR6M"))
        andalso not (Money.idMember (dirtyUsd, Money.YieldCurveId "GBP-SONIA"))
        andalso not (Money.idMember (dirtyUsd, Money.YieldCurveId "JPY-TONA"))
        andalso not (Money.idMember (dirtyUsd, Money.CreditCurveId "EURO-FIN"))
        andalso not (Money.idMember (dirtyUsd, Money.CreditCurveId "BRIT-IND"))
        andalso not (Money.idMember (dirtyUsd, Money.EquitySpotId "SPX"))
        andalso not (Money.idMember (dirtyUsd, Money.VolSurfaceId "EURUSD-VOL"))
        andalso not (Money.idMember (dirtyUsd, Money.CorrelationMatrixId)));
      check ("USD-SOFR bump changes dirty component fingerprints",
        Market.componentFingerprint (mUsdBump, Money.YieldCurveId "USD-SOFR") <> fpUsdSofrBefore
        andalso Market.componentFingerprint (mUsdBump, Money.YieldCurveId "USD-LIBOR3M") <> fpUsdLiborBefore
        andalso Market.componentFingerprint (mUsdBump, Money.CreditCurveId "ACME-CORP") <> fpAcmeBefore);
      check ("USD-SOFR bump keeps all unaffected component fingerprints identical",
        Market.componentFingerprint (mUsdBump, Money.YieldCurveId "EUR-ESTR") = fpEurBefore
        andalso Market.componentFingerprint (mUsdBump, Money.YieldCurveId "GBP-SONIA") = fpGbpBefore
        andalso Market.componentFingerprint (mUsdBump, Money.YieldCurveId "JPY-TONA") = fpJpyBefore
        andalso Market.componentFingerprint (mUsdBump, Money.CreditCurveId "EURO-FIN") = fpEuroFinBefore
        andalso Market.componentFingerprint (mUsdBump, Money.CreditCurveId "BRIT-IND") = fpBritIndBefore
        andalso Market.componentFingerprint (mUsdBump, Money.EquitySpotId "SPX") = fpSpxBefore
        andalso Market.componentFingerprint (mUsdBump, Money.VolSurfaceId "SPX-VOL") = fpSpxVolBefore
        andalso Market.componentFingerprint (mUsdBump, Money.VolSurfaceId "EURUSD-VOL") = fpEurUsdVolBefore
        andalso Market.componentFingerprint (mUsdBump, Money.CorrelationMatrixId) = fpCorrBefore);
      check ("USD-LIBOR3M bump dirties ONLY USD-LIBOR3M",
        Money.idsToList dirtyProj = [Money.YieldCurveId "USD-LIBOR3M"]
        andalso Market.componentFingerprint (mProjBump, Money.YieldCurveId "USD-SOFR") = fpUsdSofrBefore);
      check ("SPX spot bump dirties ONLY EquitySpotId SPX",
        Money.idsToList dirtySpx = [Money.EquitySpotId "SPX"]
        andalso approx (1.0e~10, #spot (Market.equity (mSpxBump, "SPX")), 5454.0)
        andalso Market.componentFingerprint (mSpxBump, Money.DividendCurveId "SPX") = fpSpxDivBefore);
      check ("SPX dividend bump dirties EquitySpotId & DividendCurveId SPX",
        Money.idMember (dirtyDiv, Money.DividendCurveId "SPX")
        andalso Money.idMember (dirtyDiv, Money.EquitySpotId "SPX")
        andalso List.length (Money.idsToList dirtyDiv) = 2
        andalso approx (1.0e~14, #dividendYield (Market.equity (mDivBump, "SPX")), 0.016));
      check ("EUR/USD bump dirties EUR/USD and EUR/GBP, keeps GBP/USD & USD/JPY clean",
        Money.idMember (dirtyFx, Money.FxSpotId (Money.eur, Money.usd))
        andalso Money.idMember (dirtyFx, Money.FxSpotId (Money.eur, Money.gbp))
        andalso not (Money.idMember (dirtyFx, Money.FxSpotId (Money.gbp, Money.usd)))
        andalso not (Money.idMember (dirtyFx, Money.FxSpotId (Money.usd, Money.jpy)))
        andalso Market.componentFingerprint (mFxBump, Money.FxSpotId (Money.eur, Money.gbp)) <> fpEurGbpBefore
        andalso Market.componentFingerprint (mFxBump, Money.FxSpotId (Money.gbp, Money.usd)) = fpGbpUsdBefore
        andalso Market.componentFingerprint (mFxBump, Money.FxSpotId (Money.usd, Money.jpy)) = fpUsdJpyBefore);
      check ("SPX-VOL parallel bump shifts vol by +0.01 and dirties ONLY SPX-VOL",
        Money.idsToList dirtyVolPar = [Money.VolSurfaceId "SPX-VOL"]
        andalso approx (1.0e~12, vSpx1YPar - vSpx1YBefore, 0.01));
      check ("SPX-VOL 1Y ATM node bump shifts 1Y ATM and leaves 5Y ATM unchanged",
        Money.idsToList dirtyVolNode = [Money.VolSurfaceId "SPX-VOL"]
        andalso approx (1.0e~10, vSpx1YNode - vSpx1YBefore, 0.01)
        andalso approx (1.0e~10, vSpx5YNode, vSpx5YBefore));
      check ("ACME-CORP 5Y CDS bump dirties ONLY ACME-CORP and reduces survival",
        Money.idsToList dirtyCds = [Money.CreditCurveId "ACME-CORP"]
        andalso sAcme5After < sAcme5Before
        andalso Market.componentFingerprint (mCdsBump, Money.CreditCurveId "RUNE-BANK") = fpRuneBankBefore
        andalso Market.componentFingerprint (mCdsBump, Money.YieldCurveId "USD-SOFR") = fpUsdSofrBefore);
      check ("CorrelationFactor bump with FX inverse updates correlation and stays PSD",
        Money.idsToList dirtyCorr = [Money.CorrelationMatrixId]
        andalso cAfter > cBefore + 0.01
        andalso checkCholeskyReconstruction (Market.correlations mCorrBump) < 1.0e~12);
      check ("Parallel RatePillar ALL bumps curve and propagates",
        zUsd10After > zUsd10Before + 5.0e~5
        andalso Money.idMember (dirtyParRate, Money.YieldCurveId "USD-LIBOR3M"));
      check ("NormalBachelier vol ShiftAbsolute/ShiftRelative/OverrideValue",
        approx (1.0e~12, vSwptAbs - vSwpt0, 0.001)
        andalso approx (1.0e~5, vSwptRel, vSwpt0 * 1.10)
        andalso approx (1.0e~12, vSwptOvr, 0.012));
      check ("Pre-built yield/credit curve ShiftRelative and OverrideValue",
        approx (1.0e~12, YieldCurve.zeroRateAtTime (Market.yieldCurve (mPreYRel, "FLAT-Y"), 1.0), 0.05)
        andalso approx (1.0e~12, YieldCurve.zeroRateAtTime (Market.yieldCurve (mPreYOvr, "FLAT-Y"), 1.0), 0.06)
        andalso approx (1.0e~12, CreditCurve.hazardRateAtTime (Market.creditCurve (mPreCRel, "FLAT-C"), 1.0), 0.03)
        andalso approx (1.0e~12, CreditCurve.hazardRateAtTime (Market.creditCurve (mPreCOvr, "FLAT-C"), 1.0), 0.05));
      Expect.raises ("unknown pillar raises", isFinanceError, fn () =>
        Market.applyBump (m, (Money.RatePillar {curveId = "USD-SOFR", tenor = "99Y"}, Market.ShiftAbsolute 0.0001)));
      Expect.raises ("unknown equity raises", isFinanceError, fn () =>
        Market.applyBump (m, (Money.EquitySpotFactor {ticker = "NOPE"}, Market.ShiftRelative 0.01)));
      Expect.raises ("negative equity spot override raises", isFinanceError, fn () =>
        Market.applyBump (m, (Money.EquitySpotFactor {ticker = "SPX"}, Market.OverrideValue ~10.0)));
      Expect.raises ("correlation override > 1.0 raises", isFinanceError, fn () =>
        Market.applyBump (m, (Money.CorrelationFactor {factorA = "EQ:SPX", factorB = "IR:USD"}, Market.OverrideValue 1.5)))
    end

  (* ---- 7. rollAsOf (Theta) ---- *)

  fun testRollAsOf () =
    let
      val {market = m, ...} = SyntheticMarket.standardMultiCurrency asOfDate (Random.fromSeed 0w77)
      val mSame = Market.rollAsOf (m, asOfDate)
      val newAsOf = CivilDate.addDays (asOfDate, 30)
      val mRolled = Market.rollAsOf (m, newAsOf)

      val z1Old = YieldCurve.zeroRateAtTime (Market.yieldCurve (m, "USD-SOFR"), 1.0)
      val z1New = YieldCurve.zeroRateAtTime (Market.yieldCurve (mRolled, "USD-SOFR"), 1.0)
      val z5Old = YieldCurve.zeroRateAtTime (Market.yieldCurve (m, "USD-SOFR"), 5.0)
      val z5New = YieldCurve.zeroRateAtTime (Market.yieldCurve (mRolled, "USD-SOFR"), 5.0)

      val s5Old = CreditCurve.survivalAtTime (Market.creditCurve (m, "ACME-CORP"), 5.0)
      val s5New = CreditCurve.survivalAtTime (Market.creditCurve (mRolled, "ACME-CORP"), 5.0)

      val vOld = VolSurface.impliedVolBlack (Market.volSurface (m, "SPX-VOL")) {expiry = 1.0, forward = 100.0, strike = 95.0}
      val vNew = VolSurface.impliedVolBlack (Market.volSurface (mRolled, "SPX-VOL")) {expiry = 1.0, forward = 100.0, strike = 95.0}

      (* Bumping the rolled market still works cleanly *)
      val (mRolledBump, dirtyRolled) = Market.applyBump (mRolled, (
        Money.RatePillar {curveId = "USD-SOFR", tenor = "5Y"},
        Market.ShiftAbsolute 0.0001
      ))

      (* Rolling past a discrete dividend ex-date drops that dividend from equityForward *)
      val dEx = CivilDate.addDays (asOfDate, 10)
      val dMatEq = CivilDate.addDays (asOfDate, 100)
      val mDiv0 = Market.withEquity (
        Market.withYieldCurve (Market.empty asOfDate,
          YieldCurve.flat {id = "Y", currency = Money.usd, asOf = asOfDate, continuousRate = 0.05, dayCount = dc}),
        {ticker = "D", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
         discreteDividends = [{exDate = dEx, cashAmount = 5.0}],
         discountCurveId = "Y", volSurfaceId = "V"})
      val mDivRolled = Market.rollAsOf (mDiv0, CivilDate.addDays (asOfDate, 20))
      val fwdBeforeRoll = Market.equityForward (mDiv0, "D", dMatEq)
      val fwdAfterRoll = Market.equityForward (mDivRolled, "D", dMatEq)
    in
      check ("rollAsOf equal date preserves fingerprint", Market.fingerprint mSame = Market.fingerprint m);
      check ("rollAsOf updates market asOf", Market.asOf mRolled = newAsOf);
      check ("rollAsOf updates curve asOf", YieldCurve.asOf (Market.yieldCurve (mRolled, "USD-SOFR")) = newAsOf);
      check ("rollAsOf updates credit asOf", CreditCurve.asOf (Market.creditCurve (mRolled, "ACME-CORP")) = newAsOf);
      check ("rollAsOf updates vol surface asOf", VolSurface.asOf (Market.volSurface (mRolled, "SPX-VOL")) = newAsOf);
      check ("rollAsOf preserves 1Y residual zero rate", approx (1.0e~12, z1Old, z1New));
      check ("rollAsOf preserves 5Y residual zero rate", approx (1.0e~12, z5Old, z5New));
      check ("rollAsOf preserves 5Y credit survival", approx (1.0e~12, s5Old, s5New));
      check ("rollAsOf preserves residual implied vol", approx (1.0e~4, vOld, vNew));
      check ("rolled market supports subsequent applyBump",
        Money.idMember (dirtyRolled, Money.YieldCurveId "USD-SOFR")
        andalso Market.fingerprint mRolledBump <> Market.fingerprint mRolled);
      check ("rollAsOf past ex-date drops paid dividend from equityForward",
        fwdBeforeRoll < 100.0 andalso fwdAfterRoll > 100.0);
      Expect.raises ("rollAsOf backwards date raises", isFinanceError, fn () =>
        Market.rollAsOf (m, CivilDate.addDays (asOfDate, ~1)))
    end

  (* ---- 8. SyntheticMarket Generators ---- *)

  fun testSyntheticMarketGenerators () =
    let
      val rng0 = Random.fromSeed 0w123456

      (* 8a. All 4 NSS curve shapes *)
      val shapes = [
        SyntheticMarket.NormalUpward,
        SyntheticMarket.InvertedCurve,
        SyntheticMarket.HumpedCurve,
        SyntheticMarket.LowRateCurve
      ]
      val nssZeroLimitOk =
        List.all (fn sh =>
          let
            val p = SyntheticMarket.defaultNss sh
            val z0 = SyntheticMarket.nssZeroRate p 0.0
            val zTiny = SyntheticMarket.nssZeroRate p 1.0e~8
            val expected = #beta0 p + #beta1 p
          in
            approx (1.0e~14, z0, expected) andalso approx (1.0e~7, zTiny, expected)
          end) shapes

      val pNorm = SyntheticMarket.defaultNss SyntheticMarket.NormalUpward
      val pInv = SyntheticMarket.defaultNss SyntheticMarket.InvertedCurve
      val pHump = SyntheticMarket.defaultNss SyntheticMarket.HumpedCurve
      val pLow = SyntheticMarket.defaultNss SyntheticMarket.LowRateCurve

      (* Bootstrap all 4 shapes with jitter *)
      val (bootAllOk, rng1) =
        List.foldl (fn (sh, (ok, g)) =>
          let
            val (hs, g1) = SyntheticMarket.genYieldHelpers {
              asOf = asOfDate, currency = Money.usd, calendar = BusinessCalendar.usFederal,
              shape = sh, iborBasisBps = NONE, jitterBps = 2.0
            } g
            val c = YieldCurve.bootstrapDiscount {
              id = "TEST", currency = Money.usd, asOf = asOfDate,
              dayCount = dc, interp = YieldCurve.MonotonePchipZero, helpers = hs
            }
            val df10 = YieldCurve.discountAtTime (c, 10.0)
          in
            (ok andalso df10 > 0.0 andalso df10 < 1.5, g1)
          end) (true, rng0) shapes

      (* 8b. Equity SVI surface arbitrage-free check *)
      val (eqSurf, rng2) = SyntheticMarket.genEquitySviSurface {
        id = "EQ-SYN", asOf = asOfDate, spot = 100.0, rate = 0.04, divYield = 0.015,
        atmVol1Y = 0.22, skew = ~0.25
      } rng1
      val eqAtm1Y = VolSurface.impliedVolBlack eqSurf {expiry = 1.0, forward = 102.5, strike = 102.5}
      val eqDownVol = VolSurface.impliedVolBlack eqSurf {expiry = 1.0, forward = 102.5, strike = 102.5 * Math.exp (~0.2)}
      val eqUpVol = VolSurface.impliedVolBlack eqSurf {expiry = 1.0, forward = 102.5, strike = 102.5 * Math.exp 0.2}
      val eqExps = Vector.fromList [0.25, 0.5, 1.0, 2.0, 3.0, 5.0]
      val eqFwds = Vector.map (fn t => 100.0 * Math.exp (0.025 * t)) eqExps
      val eqKGrid = Vector.fromList [~0.5, ~0.35, ~0.2, ~0.1, 0.0, 0.1, 0.2, 0.35, 0.5]
      val eqArb = VolSurface.checkArbitrage eqSurf {expiries = eqExps, forwards = eqFwds, logMoneynessGrid = eqKGrid}

      (* 8c. FX SABR surface arbitrage-free + 1Y smile match *)
      val (fxSurf, rng3) = SyntheticMarket.genFxSabrSurface {
        id = "FX-SYN", asOf = asOfDate, spot = 1.10, domRate = 0.045, forRate = 0.03,
        atmVol1Y = 0.09, rr25 = ~0.010, bf25 = 0.004
      } rng2
      val fxF1 = 1.10 * Math.exp 0.015
      val z25 = Dist.quantile stdNormal 0.25
      val v25CExp = 0.09 + 0.004 + 0.5 * (~0.010)
      val v25PExp = 0.09 + 0.004 - 0.5 * (~0.010)
      val kAtm1 = fxF1 * Math.exp (0.5 * 0.09 * 0.09)
      val k25C1 = fxF1 * Math.exp (~z25 * v25CExp + 0.5 * v25CExp * v25CExp)
      val k25P1 = fxF1 * Math.exp (z25 * v25PExp + 0.5 * v25PExp * v25PExp)
      val fxAtmFit = VolSurface.impliedVolBlack fxSurf {expiry = 1.0, forward = fxF1, strike = kAtm1}
      val fx25CFit = VolSurface.impliedVolBlack fxSurf {expiry = 1.0, forward = fxF1, strike = k25C1}
      val fx25PFit = VolSurface.impliedVolBlack fxSurf {expiry = 1.0, forward = fxF1, strike = k25P1}
      val fxFwds = Vector.map (fn t => 1.10 * Math.exp (0.015 * t)) eqExps
      val fxKGrid = Vector.fromList [~0.35, ~0.25, ~0.15, ~0.05, 0.0, 0.05, 0.15, 0.25, 0.35]
      val fxArb = VolSurface.checkArbitrage fxSurf {expiries = eqExps, forwards = fxFwds, logMoneynessGrid = fxKGrid}

      (* 8d. All 7 CDS tiers bootstrap cleanly with monotone 5Y survival *)
      val discUsd = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOfDate, continuousRate = 0.04, dayCount = dc}
      val allTiers = [
        SyntheticMarket.TierAAA,
        SyntheticMarket.TierAA,
        SyntheticMarket.TierA,
        SyntheticMarket.TierBBB,
        SyntheticMarket.TierBB,
        SyntheticMarket.TierB,
        SyntheticMarket.TierCCC
      ]
      val (survListRev, rng4) =
        List.foldl (fn (tier, (acc, g)) =>
          let
            val ({recoveryRate, quotes}, g1) = SyntheticMarket.genCdsQuotes {
              asOf = asOfDate, calendar = BusinessCalendar.usFederal, tier = tier, jitterBps = 2.0
            } g
            val cc = CreditCurve.bootstrapCds {
              entityId = "TIER-TEST", currency = Money.usd, asOf = asOfDate,
              recoveryRate = recoveryRate, discountCurve = discUsd, quotes = quotes
            }
          in
            (CreditCurve.survivalAtTime (cc, 5.0) :: acc, g1)
          end) ([], rng3) allTiers
      val survList = List.rev survListRev
      fun strictlyDecreasing xs =
        case xs of
          [] => true
        | [_] => true
        | a :: (rest as b :: _) => a > b andalso strictlyDecreasing rest

      (* 8e. Factor-structured PSD correlation matrix *)
      val corrF = Vector.fromList ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8"]
      val (cmGen, rng5) = SyntheticMarket.genCorrelationMatrix {factors = corrF, numLatentFactors = 3} rng4
      val errCmGen = checkCholeskyReconstruction cmGen

      (* 8f. Fixing history repeatability (OU and GBM) *)
      val hStart = CivilDate.fromYmd {year = 2025, month = 6, day = 15}
      val hEnd = CivilDate.fromYmd {year = 2026, month = 6, day = 14}
      val (ou1, _) = SyntheticMarket.genFixingHistory {
        indexId = "USD-SOFR", calendar = BusinessCalendar.usFederal,
        startDate = hStart, endDate = hEnd, initialValue = 0.04,
        meanRevertLevel = 0.042, speed = 1.5, vol = 0.008, lognormal = false
      } rng5
      val (ou2, _) = SyntheticMarket.genFixingHistory {
        indexId = "USD-SOFR", calendar = BusinessCalendar.usFederal,
        startDate = hStart, endDate = hEnd, initialValue = 0.04,
        meanRevertLevel = 0.042, speed = 1.5, vol = 0.008, lognormal = false
      } rng5
      val (gbm1, _) = SyntheticMarket.genFixingHistory {
        indexId = "SPX", calendar = BusinessCalendar.usNyse,
        startDate = hStart, endDate = hEnd, initialValue = 5200.0,
        meanRevertLevel = 5400.0, speed = 0.5, vol = 0.18, lognormal = true
      } rng5
      fun isChronological rows =
        case rows of
          [] => true
        | [_] => true
        | (d1, _) :: (rest as (d2, _) :: _) =>
            CivilDate.compare (d1, d2) = LESS andalso isChronological rest
      fun eqRows (xs, ys) =
        case (xs, ys) of
          ([], []) => true
        | ((d1, v1) :: xt, (d2, v2) :: yt) =>
            d1 = d2 andalso Real.== (v1, v2) andalso eqRows (xt, yt)
        | _ => false
    in
      check ("NSS t=0 exact limit beta0 + beta1 across all 4 shapes", nssZeroLimitOk);
      check ("NSS NormalUpward is upward sloping",
        SyntheticMarket.nssZeroRate pNorm 10.0 > SyntheticMarket.nssZeroRate pNorm 0.25);
      check ("NSS InvertedCurve is inverted",
        SyntheticMarket.nssZeroRate pInv 0.25 > SyntheticMarket.nssZeroRate pInv 10.0);
      check ("NSS HumpedCurve peaks in mid-belly",
        SyntheticMarket.nssZeroRate pHump 3.0 > SyntheticMarket.nssZeroRate pHump 0.25
        andalso SyntheticMarket.nssZeroRate pHump 3.0 > SyntheticMarket.nssZeroRate pHump 30.0);
      check ("NSS LowRateCurve has near-zero short end",
        SyntheticMarket.nssZeroRate pLow 0.25 < 0.01 andalso SyntheticMarket.nssZeroRate pLow 0.25 > 0.0);
      check ("genYieldHelpers bootstraps cleanly on all 4 shapes", bootAllOk);
      check ("genEquitySviSurface 1Y ATM vol exact", approx (1.0e~12, eqAtm1Y, 0.22));
      check ("genEquitySviSurface negative downside skew", eqDownVol > eqUpVol);
      check ("genEquitySviSurface calendar- and butterfly-arbitrage-free",
        #calendarFree eqArb andalso #butterflyFree eqArb);
      check ("genFxSabrSurface 1Y ATM vol match", approx (5.0e~4, fxAtmFit, 0.09));
      check ("genFxSabrSurface 1Y 25D RR match", approx (5.0e~4, fx25CFit - fx25PFit, ~0.010));
      check ("genFxSabrSurface 1Y 25D BF match", approx (5.0e~4, 0.5 * (fx25CFit + fx25PFit) - fxAtmFit, 0.004));
      check ("genFxSabrSurface calendar- and butterfly-arbitrage-free",
        #calendarFree fxArb andalso #butterflyFree fxArb);
      check ("all 7 credit tiers bootstrap with strictly decreasing 5Y survival",
        List.length survList = 7 andalso strictlyDecreasing survList);
      check ("genCorrelationMatrix ||L*L^T - Sigma||_inf < 1e-12", errCmGen < 1.0e~12);
      check ("genFixingHistory OU deterministic & chronological (~250 bus days)",
        List.length ou1 >= 240 andalso List.length ou1 <= 265
        andalso isChronological ou1 andalso eqRows (ou1, ou2));
      check ("genFixingHistory GBM strictly positive & chronological",
        List.length gbm1 >= 240 andalso isChronological gbm1
        andalso List.all (fn (_, v) => Real.isFinite v andalso v > 0.0) gbm1)
    end

  (* ---- 9. standardMultiCurrency Full Environment & Determinism ---- *)

  fun testStandardMultiCurrency () =
    let
      val r1 = SyntheticMarket.standardMultiCurrency asOfDate (Random.fromSeed 0w20261208)
      val r2 = SyntheticMarket.standardMultiCurrency asOfDate (Random.fromSeed 0w20261208)
      val rDiff = SyntheticMarket.standardMultiCurrency asOfDate (Random.fromSeed 0w999999)
      val m = #market r1
      val fx = #fixings r1

      val fp1 = Market.fingerprint m
      val fp2 = Market.fingerprint (#market r2)
      val fpDiff = Market.fingerprint (#market rDiff)

      val cm = Market.correlations m
      val errCm = checkCholeskyReconstruction cm

      val exps = Vector.fromList [0.25, 0.5, 1.0, 2.0, 3.0, 5.0]
      val kGrid = Vector.fromList [~0.35, ~0.2, ~0.1, 0.0, 0.1, 0.2, 0.35]
      val fwdsUnit = Vector.tabulate (Vector.length exps, fn _ => 1.0)
      val blackSurfs = ["SPX-VOL", "AAPL-VOL", "SX5E-VOL", "UKX-VOL", "NKY-VOL",
                        "EURUSD-VOL", "GBPUSD-VOL", "USDJPY-VOL"]
      val allArbFree =
        List.all (fn sid =>
          let
            val rep = VolSurface.checkArbitrage (Market.volSurface (m, sid)) {
              expiries = exps, forwards = fwdsUnit, logMoneynessGrid = kGrid
            }
          in
            #calendarFree rep andalso #butterflyFree rep
          end) blackSurfs

      val swptVol = Market.volSurface (m, "USD-SWPT-VOL")
      val swptN = VolSurface.impliedVolNormal swptVol {expiry = 2.0, forward = 0.04, strike = 0.04}

      val prevBusUsd = BusinessCalendar.prevBusinessDay (BusinessCalendar.usFederal, asOfDate)
      val prevBusEur = BusinessCalendar.prevBusinessDay (BusinessCalendar.target2, asOfDate)
      val prevBusNyse = BusinessCalendar.prevBusinessDay (BusinessCalendar.usNyse, asOfDate)
      val factors = Market.riskFactors m
    in
      check ("standardMultiCurrency deterministic fingerprint", fp1 = fp2 andalso isValidHex64 fp1);
      check ("standardMultiCurrency deterministic nextGen",
        Random.toString (#nextGen r1) = Random.toString (#nextGen r2));
      check ("different seed produces different fingerprint", fp1 <> fpDiff);
      check ("4 currency discount curves bound",
        YieldCurve.id (Market.discountCurveForCurrency (m, Money.usd)) = "USD-SOFR"
        andalso YieldCurve.id (Market.discountCurveForCurrency (m, Money.eur)) = "EUR-ESTR"
        andalso YieldCurve.id (Market.discountCurveForCurrency (m, Money.gbp)) = "GBP-SONIA"
        andalso YieldCurve.id (Market.discountCurveForCurrency (m, Money.jpy)) = "JPY-TONA");
      check ("projection curves calibrated above OIS",
        YieldCurve.zeroRateAtTime (Market.yieldCurve (m, "USD-LIBOR3M"), 5.0)
        > YieldCurve.zeroRateAtTime (Market.yieldCurve (m, "USD-SOFR"), 5.0));
      check ("cross FX rates resolve cleanly",
        approx (1.0e~12, Market.fxSpot (m, Money.eur, Money.gbp), 1.08 / 1.27)
        andalso approx (1.0e~12, Market.fxSpot (m, Money.eur, Money.jpy), 1.08 * 152.0));
      check ("5 equities installed with positive 1Y forwards",
        List.all (fn tkr =>
          Market.equityForward (m, tkr, CivilDate.addDays (asOfDate, 365)) > 0.0)
          ["SPX", "AAPL", "SX5E", "UKX", "NKY"]);
      check ("6 credit curves installed with valid 5Y survival in (0, 1)",
        List.all (fn eid =>
          let val s = CreditCurve.survivalAtTime (Market.creditCurve (m, eid), 5.0)
          in s > 0.0 andalso s < 1.0 end)
          ["RUNE-BANK", "ACME-CORP", "EURO-FIN", "BRIT-IND", "SOV-AAA", "HIGH-YIELD"]);
      check ("all 8 Black equity/FX surfaces arbitrage-free", allArbFree);
      check ("USD-SWPT-VOL normal Bachelier vol positive",
        VolSurface.quoteType swptVol = VolSurface.NormalBachelier andalso swptN > 0.005);
      check ("18-factor cross-asset correlation matrix exact Cholesky",
        Vector.length (Market.correlationFactors cm) = 18 andalso errCm < 1.0e~12);
      check ("historical fixings populated strictly prior to asOf",
        Option.isSome (Market.lookupFixing (fx, "USD-SOFR", prevBusUsd))
        andalso Option.isSome (Market.lookupFixing (fx, "EUR-ESTR", prevBusEur))
        andalso Option.isSome (Market.lookupFixing (fx, "EUR/USD", prevBusEur))
        andalso Option.isSome (Market.lookupFixing (fx, "SPX", prevBusNyse))
        andalso Option.isSome (Market.lookupFixing (fx, "AAPL", prevBusNyse))
        andalso not (Option.isSome (Market.lookupFixing (fx, "USD-SOFR", asOfDate))));
      check ("riskFactors returns rich canonical bump set", List.length factors > 150)
    end

  fun testAuditRegressions () =
    let
      val vs = VolSurface.fromStrikeGrid {
        id = "GRID-VOL",
        asOf = asOfDate,
        dayCount = dc,
        quoteType = VolSurface.LognormalBlack,
        expiries = Vector.fromList [0.5, 1.0],
        forwards = Vector.fromList [100.0, 100.0],
        strikes = Vector.fromList [90.0, 100.0, 110.0],
        vols = Vector.fromList [
          Vector.fromList [0.20, 0.20, 0.20],
          Vector.fromList [0.20, 0.20, 0.20]
        ]
      }
      val m0 = Market.withVolSurface (Market.empty asOfDate, vs)

      (* Single-axis expiry slice bump (1Y, ALL): bumps 1Y row only, leaves 6M row untouched *)
      val (mExpSlice, _) = Market.applyBump (m0, (
        Money.VolFactor {surfaceId = "GRID-VOL", expiry = "1Y", strikeOrDelta = "ALL"},
        Market.ShiftAbsolute 0.02
      ))
      val sExp = Market.volSurface (mExpSlice, "GRID-VOL")
      val v6m90 = VolSurface.impliedVolBlack sExp {expiry = 0.5, forward = 100.0, strike = 90.0}
      val v6m100 = VolSurface.impliedVolBlack sExp {expiry = 0.5, forward = 100.0, strike = 100.0}
      val v1y90 = VolSurface.impliedVolBlack sExp {expiry = 1.0, forward = 100.0, strike = 90.0}
      val v1y110 = VolSurface.impliedVolBlack sExp {expiry = 1.0, forward = 100.0, strike = 110.0}

      (* Single-axis strike slice bump (ALL, ATM): bumps ATM column only, leaves wings untouched *)
      val (mStrSlice, _) = Market.applyBump (m0, (
        Money.VolFactor {surfaceId = "GRID-VOL", expiry = "ALL", strikeOrDelta = "ATM"},
        Market.ShiftAbsolute 0.03
      ))
      val sStr = Market.volSurface (mStrSlice, "GRID-VOL")
      val vs6mAtm = VolSurface.impliedVolBlack sStr {expiry = 0.5, forward = 100.0, strike = 100.0}
      val vs1yAtm = VolSurface.impliedVolBlack sStr {expiry = 1.0, forward = 100.0, strike = 100.0}
      val vs1yWing = VolSurface.impliedVolBlack sStr {expiry = 1.0, forward = 100.0, strike = 80.0}
    in
      check ("Market.applyBump (1Y, ALL) shifts only the 1Y expiry slice",
        approx (1.0e~12, v6m90, 0.20)
        andalso approx (1.0e~12, v6m100, 0.20)
        andalso approx (1.0e~12, v1y90, 0.22)
        andalso approx (1.0e~12, v1y110, 0.22));
      check ("Market.applyBump (ALL, ATM) shifts only the ATM strike slice",
        approx (1.0e~12, vs6mAtm, 0.23)
        andalso approx (1.0e~12, vs1yAtm, 0.23)
        andalso approx (1.0e~12, vs1yWing, 0.20));
      Expect.raises ("Market.applyBump rejects non-finite expiry tag infY", isFinanceError, fn () =>
        Market.applyBump (m0, (
          Money.VolFactor {surfaceId = "GRID-VOL", expiry = "infY", strikeOrDelta = "ATM"},
          Market.ShiftAbsolute 0.01
        )))
    end

  val tests =
    Test.describe "finance/vol_market" [
      Test.it "fixings-and-isolation" testFixingsAndIsolation,
      Test.it "correlations-and-higham" testCorrelationsAndHigham,
      Test.it "fx-graph-and-forwards" testFxGraphAndForwards,
      Test.it "equity-forwards" testEquityForwards,
      Test.it "recipes-cycle-and-fingerprints" testRecipesCycleAndFingerprints,
      Test.it "selective-apply-bump" testSelectiveApplyBump,
      Test.it "roll-as-of" testRollAsOf,
      Test.it "synthetic-market-generators" testSyntheticMarketGenerators,
      Test.it "standard-multi-currency" testStandardMultiCurrency,
      Test.it "audit-regressions" testAuditRegressions
    ]
end

structure VolMarketTestsMain =
  Main (struct val name = "finance/vol_market" val tests = VolMarketTests.tests end)
val () = VolMarketTestsMain.main ()
