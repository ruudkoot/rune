(* libraries: test/unit collections random tensor math/float math/stats autograd stats *)
(* Unit tests for Regression (NIST StRD, sandwiches, diagnostics, robust M/MM,
   Quantile IPM + KKT), Glm (all 14 families, discrete choice/censored, profileCi,
   marginalEffects, IRLS score), and Gam (all 5 smooth specs + GCV/UBRE/REML). *)
structure StatsRegressionGlmGamTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.abs b)

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun testNistStrdAndSandwiches () =
    let
      fun checkNist (tolBeta : real, tolSe : real, ds : StatsDataset.nist_reg) : bool =
        let
          val fit = Regression.fitOls {
            x = #x ds, y = #y ds, weights = NONE,
            featureNames = SOME (#featureNames ds),
            covType = Regression.CovClassical, alpha = 0.05
          }
          val rows = Regression.coefTable fit
          val sm = Regression.summary fit
          val p = Vector.length (#beta ds)
          fun loop j =
            if j >= p then true
            else
              let
                val r = Vector.sub (rows, j)
                val bCert = Vector.sub (#beta ds, j)
                val seCert = Vector.sub (#se ds, j)
              in
                relApprox (tolBeta, #estimate r, bCert)
                andalso relApprox (tolSe, #se r, seCert)
                andalso loop (j + 1)
              end
        in
          #rank sm = p
          andalso relApprox (tolBeta, #rSquared sm, #rSquared ds)
          andalso relApprox (tolBeta, #sigma sm, #residualSd ds)
          andalso loop 0
        end

      val norrisOk = checkNist (1.0e~12, 1.0e~12, StatsDataset.nistNorris ())
      val pontiusOk = checkNist (1.0e~11, 1.0e~11, StatsDataset.nistPontius ())
      val longleyOk = checkNist (1.0e~10, 1.0e~10, StatsDataset.nistLongley ())
      val filipOk = checkNist (1.0e~7, 1.0e~6, StatsDataset.nistFilip ())
      val wamplerOk = checkNist (1.0e~11, 1.0e~11, StatsDataset.nistWampler1 ())

      (* AtmWtAg via 2-group OLS indicator *)
      val atm = StatsDataset.nistAtmWtAg ()
      val xAtm = Tensor.tabulate TensorDtype.f64 ([48, 2], fn [i, j] =>
        if j = 0 then 1.0 else if Int64.toInt (Tensor.get (#group atm, [i])) = 1 then 1.0 else 0.0
      | _ => 0.0)
      val fitAtm = Regression.fitOls {
        x = xAtm, y = #y atm, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val smAtm = Regression.summary fitAtm

      (* Sandwiches, GLS, diagnostics, specification tests *)
      val lin = StatsDataset.makeLinearInference {
        nSamples = 40, nFeatures = 3, noiseStd = 0.6, colinear = 0.2, seed = 0w42
      }
      val xDesign = Tensor.concat {axis = 1} [Tensor.ones TensorDtype.f64 [40, 1], #x lin]
      val fitOls = Regression.fitOls {
        x = xDesign, y = #y lin, weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1", "x2", "x3"]),
        covType = Regression.CovClassical, alpha = 0.05
      }
      val grp1 = Tensor.tabulate TensorDtype.i64 ([40], fn [i] => Int64.fromInt (i div 4) | _ => Int64.fromInt 0)
      val grp2 = Tensor.tabulate TensorDtype.i64 ([40], fn [i] => Int64.fromInt (i mod 5) | _ => Int64.fromInt 0)
      val timeIdx = Tensor.tabulate TensorDtype.i64 ([40], fn [i] => Int64.fromInt (i mod 10) | _ => Int64.fromInt 0)
      val covKinds = [
        Regression.CovHC0,
        Regression.CovHC1,
        Regression.CovHC2,
        Regression.CovHC3,
        Regression.CovHC4,
        Regression.CovHAC {maxLag = SOME 3, kernel = "bartlett"},
        Regression.CovHAC {maxLag = NONE, kernel = "parzen"},
        Regression.CovHAC {maxLag = SOME 2, kernel = "qs"},
        Regression.CovCluster1 grp1,
        Regression.CovCluster2 (grp1, grp2),
        Regression.CovDriscollKraay {timeIdx = timeIdx, maxLag = SOME 2}
      ]
      val sandOk = List.all (fn ct =>
        let
          val f = Regression.withCovType ct fitOls
          val rows = Regression.coefTable f
        in
          Vector.length rows = 4
          andalso Vector.all (fn r => Real.isFinite (#se r) andalso #se r > 0.0) rows
        end) covKinds

      val sigmaGls = Tensor.identity TensorDtype.f64 40
      val fitGls = Regression.fitGls {
        x = xDesign, y = #y lin, sigma = sigmaGls, featureNames = NONE, alpha = 0.05
      }
      val pred = Regression.predict fitOls {
        xNew = Tensor.slice (xDesign, [Tensor.Range {start = SOME 0, stop = SOME 5, step = NONE}, Tensor.All]),
        alpha = 0.05
      }
      val diag = Regression.diagnostics fitOls
      val bp = Regression.breuschPagan fitOls
      val wt = Regression.whiteTest fitOls
      val rst = Regression.ramseyReset {power = 3} fitOls
      val bg = Regression.breuschGodfrey {lags = 2} fitOls
      val wald = Regression.waldLinear {
        rMat = Tensor.fromList TensorDtype.f64 ([1, 4], [0.0, 1.0, ~1.0, 0.0]),
        qVec = Tensor.fromList TensorDtype.f64 ([1], [0.0])
      } fitOls
    in
      check ("NIST Norris, Pontius, Longley, Filip, Wampler1",
        norrisOk andalso pontiusOk andalso longleyOk andalso filipOk andalso wamplerOk);
      check ("NIST AtmWtAg via OLS F-stat & R2",
        relApprox (1.0e~6, #fStat smAtm, #fStat atm)
        andalso relApprox (1.0e~6, #rSquared smAtm, #rSquared atm));
      check ("All sandwich/HAC/Cluster/DK covariances & GLS",
        sandOk
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (Regression.params fitOls, Regression.params fitGls));
      check ("Predict, diagnostics, BP, White, RESET, BG, Wald",
        Tensor.shape (#mean pred) = [5]
        andalso Tensor.shape (#leverage diag) = [40]
        andalso #durbinWatson diag > 0.5 andalso #durbinWatson diag < 3.5
        andalso #pValue bp >= 0.0 andalso #pValue wt >= 0.0
        andalso #pValue rst >= 0.0 andalso #pValue bg >= 0.0
        andalso #pValue wald >= 0.0)
    end

  fun testRobustAndQuantile () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([12, 2], [
        1.0, 1.0,  1.0, 2.0,  1.0, 3.0,  1.0, 4.0,
        1.0, 5.0,  1.0, 6.0,  1.0, 7.0,  1.0, 8.0,
        1.0, 9.0,  1.0, 10.0, 1.0, 11.0, 1.0, 12.0
      ])
      (* Outlier at row 11 *)
      val y = Tensor.fromList TensorDtype.f64 ([12], [
        3.0, 5.0, 7.0, 9.0, 11.0, 13.0, 15.0, 17.0, 19.0, 21.0, 23.0, 80.0
      ])
      val norms = [
        Regression.NormHuber 1.345,
        Regression.NormTukey 4.685,
        Regression.NormAndrews 1.339,
        Regression.NormHampel (1.5, 3.0, 6.0)
      ]
      val robOk = List.all (fn nm =>
        let
          val f = Regression.fitRobustM {norm = nm, maxIter = 100, tol = 1.0e~8}
            {x = x, y = y, featureNames = NONE}
          val rows = Regression.robustCoefTable f
        in
          Vector.length rows = 2
          andalso Real.abs (#estimate (Vector.sub (rows, 1)) - 2.0) < 0.3
        end) norms
      val mm = Regression.fitRobustMm {seed = 0w42} {x = x, y = y, featureNames = NONE}
      val mmSlope = #estimate (Vector.sub (Regression.robustCoefTable mm, 1))

      (* Quantile IPM + Duality gap <= 1e-9 + KKT *)
      val qNid = Regression.fitQuantile {
        tau = 0.5, seMethod = "nid", bootstrapReps = 20, seed = 0w1, alpha = 0.05
      } {x = x, y = y, featureNames = NONE}
      val qKer = Regression.fitQuantile {
        tau = 0.25, seMethod = "ker", bootstrapReps = 20, seed = 0w1, alpha = 0.05
      } {x = x, y = y, featureNames = NONE}
      val qBoot = Regression.fitQuantile {
        tau = 0.75, seMethod = "boot", bootstrapReps = 30, seed = 0w7, alpha = 0.05
      } {x = x, y = y, featureNames = NONE}
      val gap = Regression.quantileDualityGap qNid
      val qPred = Regression.quantilePredict qNid x
      val resid = Tensor.sub (y, qPred)
      (* KKT subgradient check for median tau = 0.5: sum_{r > 0} (tau) * x_i + sum_{r < 0} (tau - 1) * x_i bounded by sum_{r = 0} |x_i| *)
      val tau = 0.5
      val (kktLhs0, kktLhs1, kktZeroBound0, kktZeroBound1) =
        let
          fun lp (i, s0, s1, b0, b1) =
            if i >= 12 then (Real.abs s0, Real.abs s1, b0, b1)
            else
              let
                val ri = Tensor.get (resid, [i])
                val x0 = Tensor.get (x, [i, 0])
                val x1 = Tensor.get (x, [i, 1])
              in
                if ri > 1.0e~7 then
                  lp (i + 1, s0 + tau * x0, s1 + tau * x1, b0, b1)
                else if ri < ~1.0e~7 then
                  lp (i + 1, s0 + (tau - 1.0) * x0, s1 + (tau - 1.0) * x1, b0, b1)
                else
                  lp (i + 1, s0, s1, b0 + Real.max (tau, 1.0 - tau) * Real.abs x0,
                      b1 + Real.max (tau, 1.0 - tau) * Real.abs x1)
              end
        in
          lp (0, 0.0, 0.0, 0.0, 0.0)
        end
    in
      check ("Robust M (Huber/Tukey/Andrews/Hampel) & MM",
        robOk andalso approx (0.2, mmSlope, 2.0));
      check ("Quantile IPM dualityGap <= 1e-9, KKT & all 3 SE methods",
        gap <= 1.0e~9
        andalso Regression.quantileDualityGap qKer <= 1.0e~9
        andalso Regression.quantileDualityGap qBoot <= 1.0e~9
        andalso Vector.length (Regression.quantileCoefTable qNid) = 2
        andalso approx (0.15, #estimate (Vector.sub (Regression.quantileCoefTable qNid, 1)), 2.0)
        andalso kktLhs0 <= kktZeroBound0 + 1.0e~6
        andalso kktLhs1 <= kktZeroBound1 + 1.0e~6)
    end

  fun testGlmAllFamiliesAndDiscreteChoice () =
    let
      val n = 40
      val x = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else (Real.fromInt i - 20.0) / 10.0
      | _ => 0.0)
      val yGauss = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.5 + 0.8 * Tensor.get (x, [i, 1]) + (if i mod 2 = 0 then 0.2 else ~0.2)
      | _ => 0.0)
      val yBin = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        if i >= 20 then 1.0 else if i mod 3 = 0 then 1.0 else 0.0
      | _ => 0.0)
      val yCnt = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        Real.fromInt (1 + (i div 8) + (i mod 3))
      | _ => 0.0)
      val yZi = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        if i mod 4 = 0 then 0.0 else Real.fromInt (1 + (i div 10) + (i mod 2))
      | _ => 0.0)
      val yPos = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        Math.exp (0.3 + 0.4 * Tensor.get (x, [i, 1]))
      | _ => 1.0)
      val yUnit = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        0.2 + 0.6 * (Real.fromInt i / Real.fromInt (n - 1))
      | _ => 0.5)

      fun fitOne (fam, yVec) =
        Glm.fit {
          family = fam, link = Glm.LinkCanonical, x = x, y = yVec,
          trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
          featureNames = NONE, covType = Regression.CovClassical,
          maxIter = 100, tol = 1.0e~9, alpha = 0.05
        }

      val famSpecs = [
        ("Gaussian", Glm.FamGaussian, yGauss),
        ("Binomial", Glm.FamBinomial, yBin),
        ("QuasiBinomial", Glm.FamQuasiBinomial, yBin),
        ("Poisson", Glm.FamPoisson, yCnt),
        ("QuasiPoisson", Glm.FamQuasiPoisson, yCnt),
        ("NegBinFixed", Glm.FamNegBin (SOME 5.0), yCnt),
        ("NegBinMle", Glm.FamNegBin NONE, yCnt),
        ("Gamma", Glm.FamGamma, yPos),
        ("InvGauss", Glm.FamInverseGaussian, yPos),
        ("Tweedie", Glm.FamTweedie 1.5, yPos),
        ("Beta", Glm.FamBeta, yUnit),
        ("ZIP", Glm.FamZeroInflatedPoisson, yZi),
        ("ZINB", Glm.FamZeroInflatedNegBin, yZi),
        ("HurdleP", Glm.FamHurdlePoisson, yZi),
        ("HurdleNB", Glm.FamHurdleNegBin, yZi)
      ]
      val () = List.app (fn (nm, fam, yVec) =>
        let
          val f = fitOne (fam, yVec)
          val s = Glm.summary f
          val isQuasi =
            case fam of
              Glm.FamQuasiBinomial => true
            | Glm.FamQuasiPoisson => true
            | _ => false
          val llOk = if isQuasi then Real.isFinite (#deviance s) else Real.isFinite (#logLik s)
        in
          check ("glm-family-" ^ nm, #converged s andalso llOk)
        end) famSpecs

      (* Check IRLS score ||X^T (y - mu)||_inf <= 1e-8 for canonical Poisson/Binomial *)
      val fBin = fitOne (Glm.FamBinomial, yBin)
      val rBin = Glm.residuals Glm.ResidResponse fBin
      val scoreBin = Blas.mv (Tensor.transpose2d x, rBin)
      val scoreNormBin = Tensor.item (Tensor.max {axes = NONE, keepdims = false} (Tensor.abs scoreBin))

      val fPois = fitOne (Glm.FamPoisson, yCnt)
      val rPois = Glm.residuals Glm.ResidResponse fPois
      val scorePois = Blas.mv (Tensor.transpose2d x, rPois)
      val scoreNormPois = Tensor.item (Tensor.max {axes = NONE, keepdims = false} (Tensor.abs scorePois))

      val profCi = Glm.profileCi {paramIdx = 1, alpha = 0.05} fBin
      val ame = Glm.marginalEffects {kind = "ame"} fBin
      val mem = Glm.marginalEffects {kind = "mem"} fBin
      val fBinNull = Glm.fit {
        family = Glm.FamBinomial, link = Glm.LinkCanonical,
        x = Tensor.ones TensorDtype.f64 [n, 1], y = yBin,
        trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
        featureNames = NONE, covType = Regression.CovClassical,
        maxIter = 100, tol = 1.0e~9, alpha = 0.05
      }
      val lrt = Glm.likelihoodRatioTest (fBinNull, fBin)
      val resKinds = [
        Glm.ResidResponse, Glm.ResidPearson, Glm.ResidDeviance,
        Glm.ResidWorking, Glm.ResidAnscombe, Glm.ResidQuantile
      ]
      val resOk = List.all (fn rk => Tensor.shape (Glm.residuals rk fBin) = [n]) resKinds
      val predBin = Glm.predict fBin {xNew = x, offsetNew = NONE, kind = "response"}

      (* Discrete choice & censored *)
      val yMulti = Tensor.tabulate TensorDtype.i64 ([n], fn [i] =>
        Int64.fromInt (if i < 13 then 0 else if i < 27 then 1 else 2)
      | _ => Int64.fromInt 0)
      val mnl = Glm.fitMultinomialLogit {
        x = x, y = yMulti, featureNames = NONE, maxIter = 80, tol = 1.0e~8
      }
      val mnlPred = Glm.mnlogitPredict mnl x

      val xNoIc = Tensor.slice (x, [Tensor.All, Tensor.Range {start = SOME 1, stop = SOME 2, step = NONE}])
      val ord = Glm.fitOrdinal {
        link = Glm.LinkLogit, x = xNoIc, y = yMulti, featureNames = NONE, maxIter = 80, tol = 1.0e~8
      }
      val ordPred = Glm.ordinalPredict ord xNoIc

      val yTob = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        Real.max (0.0, 0.2 + 0.9 * Tensor.get (x, [i, 1]) + (if i mod 2 = 0 then 0.2 else ~0.2))
      | _ => 0.0)
      val tob = Glm.fitTobit {
        lower = SOME 0.0, upper = NONE, x = x, y = yTob, featureNames = NONE
      }
      val tobPred = Glm.tobitPredict tob x

      val xSel = Tensor.tabulate TensorDtype.f64 ([n, 3], fn [i, j] =>
        if j = 0 then 1.0
        else if j = 1 then Tensor.get (x, [i, 1])
        else if i mod 3 = 0 then 1.0 else ~0.5
      | _ => 0.0)
      val sel = Tensor.tabulate TensorDtype.i64 ([n], fn [i] =>
        Int64.fromInt (if i >= 12 orelse i mod 2 = 0 then 1 else 0)
      | _ => Int64.fromInt 1)
      val hk2 = Glm.fitHeckman {
        method = "twostep", xOutcome = x, yOutcome = yGauss, xSelect = xSel, selected = sel
      }
      val hkMle = Glm.fitHeckman {
        method = "mle", xOutcome = x, yOutcome = yGauss, xSelect = xSel, selected = sel
      }
    in
      check ("Canonical IRLS score ||grad||_inf <= 1e-8",
        scoreNormBin <= 1.0e~8 andalso scoreNormPois <= 1.0e~8);
      check ("profileCi, marginalEffects, LRT, 6 residuals, predict",
        #1 profCi < #2 profCi
        andalso Vector.length ame = 2 andalso Vector.length mem = 2
        andalso #df lrt = 1 andalso #pValue lrt >= 0.0
        andalso resOk
        andalso Tensor.shape (#value predBin) = [n]);
      check ("Multinomial Logit, Ordinal, Tobit, Heckman 2-step & MLE",
        #converged (Glm.mnlogitSummary mnl) andalso Tensor.shape (#probs mnlPred) = [n, 3]
        andalso #converged (Glm.ordinalSummary ord) andalso Tensor.shape (#probs ordPred) = [n, 3]
        andalso #converged (Glm.tobitSummary tob) andalso Tensor.shape (#expected tobPred) = [n]
        andalso #converged (Glm.heckmanSummary hk2)
        andalso #converged (Glm.heckmanSummary hkMle))
    end

  fun testGam () =
    let
      val n = 45
      val x1 = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        Real.fromInt i / Real.fromInt (n - 1)
      | _ => 0.0)
      val x2 = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        Real.fromInt ((i * 7) mod n) / Real.fromInt (n - 1)
      | _ => 0.0)
      val y = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let
          val u = Tensor.get (x1, [i])
          val v = Tensor.get (x2, [i])
        in
          Math.sin (2.0 * Math.pi * u) + 0.5 * (v - 0.5) * (v - 0.5) + (if i mod 2 = 0 then 0.05 else ~0.05)
        end
      | _ => 0.0)
      val x2d = Tensor.stack {axis = 1} [x1, x2]
      val crits = [Gam.CritGcv, Gam.CritUbre, Gam.CritReml]
      val critOk = List.all (fn crit =>
        let
          val g = Gam.fitGam {
            family = Glm.FamGaussian, link = Glm.LinkCanonical,
            y = y, xParametric = NONE, parametricNames = NONE,
            smooths = [
              Gam.Cubic {name = "s(x1)", x = x1, k = 8},
              Gam.Natural {name = "ns(x2)", x = x2, k = 6}
            ],
            weights = NONE, offset = NONE, criterion = crit,
            fixedLambda = NONE, maxIter = 80, tol = 1.0e~7, alpha = 0.05
          }
          val s = Gam.summary g
          val pr = Gam.predictGam g {
            xParametricNew = NONE,
            smoothNew = [Gam.PredVec x1, Gam.PredVec x2],
            offsetNew = NONE, kind = "response"
          }
        in
          #converged s
          andalso #devianceExplained s > 0.85
          andalso Gam.effectiveDf g > 2.0
          andalso Vector.length (Gam.smoothTable g) = 2
          andalso Tensor.shape (#value pr) = [n]
        end) crits

      val gAllSmooths = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = y,
        xParametric = SOME (Tensor.ones TensorDtype.f64 [n, 1]),
        parametricNames = SOME (Vector.fromList ["(Intercept)"]),
        smooths = [
          Gam.Bspline {name = "bs(x1)", x = x1, k = 7, degree = 3, penaltyOrder = 2},
          Gam.ThinPlate {name = "tp(x1,x2)", x = x2d, k = 10, m = NONE},
          Gam.TensorProd {name = "te(x1,x2)", x1 = x1, x2 = x2, k1 = 4, k2 = 4}
        ],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 80, tol = 1.0e~6, alpha = 0.05
      }
      val prAll = Gam.predictGam gAllSmooths {
        xParametricNew = SOME (Tensor.ones TensorDtype.f64 [n, 1]),
        smoothNew = [Gam.PredVec x1, Gam.PredVec x2d, Gam.PredPair (x1, x2)],
        offsetNew = NONE, kind = "link"
      }
    in
      check ("GAM Cubic & Natural across GCV/UBRE/REML", critOk);
      check ("GAM Bspline, ThinPlate, TensorProd + parametric coefTable",
        #converged (Gam.summary gAllSmooths)
        andalso Vector.length (Gam.coefTable gAllSmooths) = 1
        andalso Vector.length (Gam.smoothTable gAllSmooths) = 3
        andalso Tensor.shape (#value prAll) = [n])
    end

  val tests =
    Test.describe "stats/regression_glm_gam"
      [Test.it "nist-strd-and-sandwiches" testNistStrdAndSandwiches,
       Test.it "robust-and-quantile" testRobustAndQuantile,
       Test.it "glm-all-families-and-discrete-choice" testGlmAllFamiliesAndDiscreteChoice,
       Test.it "gam-smooths-and-criteria" testGam]
end

structure StatsRegressionGlmGamTestsMain =
  Main (struct val name = "stats/regression_glm_gam" val tests = StatsRegressionGlmGamTests.tests end)
val () = StatsRegressionGlmGamTestsMain.main ()
