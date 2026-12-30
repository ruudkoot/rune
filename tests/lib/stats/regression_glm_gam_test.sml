(* libraries: test/unit collections random tensor math/float stats/core autograd stats *)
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

      (* Quantile IPM on NIST Filip (ill-conditioned) + Duality gap <= 1e-9 + KKT *)
      val filipDs = StatsDataset.nistFilip ()
      val qFilip = Regression.fitQuantile {
        tau = 0.5, seMethod = "nid", bootstrapReps = 20, seed = 0w1, alpha = 0.05
      } {x = #x filipDs, y = #y filipDs, featureNames = SOME (#featureNames filipDs)}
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
      check ("Quantile IPM dualityGap <= 1e-9, KKT & all 3 SE methods (incl. NIST Filip)",
        gap <= 1.0e~9
        andalso Regression.quantileDualityGap qKer <= 1.0e~9
        andalso Regression.quantileDualityGap qBoot <= 1.0e~9
        andalso Regression.quantileDualityGap qFilip <= 1.0e~9
        andalso Vector.length (Regression.quantileCoefTable qFilip) = 11
        andalso Vector.all (fn r => Real.isFinite (#estimate r)) (Regression.quantileCoefTable qFilip)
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

      (* Small maxIter = 1 must not clamp upward or report converged=true prematurely *)
      fun fitMaxIter1 (fam, yVec) =
        Glm.fit {
          family = fam, link = Glm.LinkCanonical, x = x, y = yVec,
          trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
          featureNames = NONE, covType = Regression.CovClassical,
          maxIter = 1, tol = 1.0e~9, alpha = 0.05
        }
      val fNb1 = fitMaxIter1 (Glm.FamNegBin NONE, yCnt)
      val fBeta1 = fitMaxIter1 (Glm.FamBeta, yUnit)
      val fZip1 = fitMaxIter1 (Glm.FamZeroInflatedPoisson, yZi)
      val ord1 = Glm.fitOrdinal {
        link = Glm.LinkLogit, x = xNoIc, y = yMulti, featureNames = NONE, maxIter = 1, tol = 1.0e~8
      }

      (* Verify Heckman MLE score ||grad||_inf <= 1e-8 *)
      val hkScoreInf =
        let
          val hkSm = Glm.heckmanSummary hkMle
          val hkRows = Glm.heckmanCoefTable hkMle
          val sigmaVal = #sigma hkSm
          val rhoVal = #rho hkSm
          val lnSig = Math.ln sigmaVal
          val oneMinusRho2 = 1.0 - rhoVal * rhoVal
          val sq1mR2 = Math.sqrt oneMinusRho2
          val halfLn2Pi = 0.5 * Math.ln (2.0 * Math.pi)
          fun invMills r = Math.exp (~0.5 * r * r - halfLn2Pi - Special.logNdtr r)
          val gOut = RealArray.array (2, 0.0)
          val gSel = RealArray.array (3, 0.0)
          val gLnSig = ref 0.0
          val gARho = ref 0.0
          fun loop i =
            if i >= n then ()
            else
              let
                val zg = Tensor.get (xSel, [i, 0]) * #estimate (Vector.sub (hkRows, 2))
                       + Tensor.get (xSel, [i, 1]) * #estimate (Vector.sub (hkRows, 3))
                       + Tensor.get (xSel, [i, 2]) * #estimate (Vector.sub (hkRows, 4))
                val sFlag = Int64.toInt (Tensor.get (sel, [i]))
              in
                if sFlag = 0 then
                  let
                    val lam = invMills (~zg)
                    val j0 = 0
                    fun upd j =
                      if j >= 3 then ()
                      else (RealArray.update (gSel, j, RealArray.sub (gSel, j) - lam * Tensor.get (xSel, [i, j])); upd (j + 1))
                  in
                    ignore j0;
                    upd 0;
                    loop (i + 1)
                  end
                else
                  let
                    val xb = Tensor.get (x, [i, 0]) * #estimate (Vector.sub (hkRows, 0))
                           + Tensor.get (x, [i, 1]) * #estimate (Vector.sub (hkRows, 1))
                    val u = (Tensor.get (yGauss, [i]) - xb) / sigmaVal
                    val r = (zg + rhoVal * u) / sq1mR2
                    val lam = invMills r
                    val dLlDU = ~u + lam * (rhoVal / sq1mR2)
                    val dLlDZg = lam / sq1mR2
                    val dLlDLnSig = ~1.0 - dLlDU * u
                    val dRDRho = (u + rhoVal * zg) / (oneMinusRho2 * sq1mR2)
                    val dLlDA = lam * dRDRho * oneMinusRho2
                    fun updO j =
                      if j >= 2 then ()
                      else (RealArray.update (gOut, j, RealArray.sub (gOut, j) + (~(1.0 / sigmaVal) * dLlDU) * Tensor.get (x, [i, j])); updO (j + 1))
                    fun updS j =
                      if j >= 3 then ()
                      else (RealArray.update (gSel, j, RealArray.sub (gSel, j) + dLlDZg * Tensor.get (xSel, [i, j])); updS (j + 1))
                  in
                    updO 0; updS 0;
                    gLnSig := !gLnSig + dLlDLnSig;
                    gARho := !gARho + dLlDA;
                    loop (i + 1)
                  end
              end
          val () = loop 0
          val mx0 = Real.max (Real.abs (RealArray.sub (gOut, 0)), Real.abs (RealArray.sub (gOut, 1)))
          val mx1 = Real.max (Real.abs (RealArray.sub (gSel, 0)),
                      Real.max (Real.abs (RealArray.sub (gSel, 1)), Real.abs (RealArray.sub (gSel, 2))))
          val atanhRho = 0.5 * Math.ln ((1.0 + rhoVal) / (1.0 - rhoVal))
          val mx2 =
            (if Real.abs lnSig >= 14.99 then 0.0 else Real.abs (!gLnSig))
          val mx3 =
            (if Real.abs atanhRho >= 7.99 then 0.0 else Real.abs (!gARho))
        in
          Real.max (Real.max (mx0, mx1), Real.max (mx2, mx3))
        end
    in
      check ("Canonical IRLS score ||grad||_inf <= 1e-8",
        scoreNormBin <= 1.0e~8 andalso scoreNormPois <= 1.0e~8);
      check ("GLM & Ordinal maxIter=1 respected (converged = false)",
        not (#converged (Glm.summary fNb1))
        andalso not (#converged (Glm.summary fBeta1))
        andalso not (#converged (Glm.summary fZip1))
        andalso not (#converged (Glm.ordinalSummary ord1)));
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
        andalso #converged (Glm.heckmanSummary hkMle)
        andalso hkScoreInf <= 1.0e~8)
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

      (* Poisson TensorProd GAM with REML: |REML fdGrad|_inf <= 1e-6 *)
      val yPoisGam = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let
          val u = Tensor.get (x1, [i])
          val v = Tensor.get (x2, [i])
        in
          Real.fromInt (1 + Real.round (2.0 + 1.5 * Math.sin (2.0 * Math.pi * u) + (v - 0.5) * (v - 0.5)))
        end
      | _ => 1.0)
      val gPoisTe = Gam.fitGam {
        family = Glm.FamPoisson, link = Glm.LinkCanonical,
        y = yPoisGam, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.TensorProd {name = "te(x1,x2)", x1 = x1, x2 = x2, k1 = 4, k2 = 4}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 80, tol = 1.0e~7, alpha = 0.05
      }
      val poisTeLam = #lambda (Vector.sub (Gam.smoothTable gPoisTe, 0))
      val poisRemlFdGradInf =
        let
          val h = 1.0e~5
          val m = Vector.length poisTeLam
          fun evalAt lamList =
            #reml (Gam.summary (Gam.fitGam {
              family = Glm.FamPoisson, link = Glm.LinkCanonical,
              y = yPoisGam, xParametric = NONE, parametricNames = NONE,
              smooths = [Gam.TensorProd {name = "te(x1,x2)", x1 = x1, x2 = x2, k1 = 4, k2 = 4}],
              weights = NONE, offset = NONE, criterion = Gam.CritReml,
              fixedLambda = SOME lamList, maxIter = 80, tol = 1.0e~8, alpha = 0.05
            }))
          fun maxGrad (j, mx) =
            if j >= m then mx
            else
              let
                val lj = Vector.sub (poisTeLam, j)
                val rj = Math.ln lj
                val loR = Math.ln 1.0e~8
                val hiR = Math.ln 1.0e8
                val lp = List.tabulate (m, fn k =>
                  if k = j then Math.exp (Real.min (hiR, rj + h)) else Vector.sub (poisTeLam, k))
                val lm = List.tabulate (m, fn k =>
                  if k = j then Math.exp (Real.max (loR, rj - h)) else Vector.sub (poisTeLam, k))
                val g = (evalAt lp - evalAt lm) / (2.0 * h)
                val atLo = rj <= loR + 1.0e~9 andalso g >= 0.0
                val atHi = rj >= hiR - 1.0e~9 andalso g <= 0.0
                val effG = if atLo orelse atHi then 0.0 else Real.abs g
              in
                maxGrad (j + 1, Real.max (mx, effG))
              end
        in
          maxGrad (0, 0.0)
        end

      (* GAM FamNegBin NONE respecting maxIter = 1 vs converging with maxIter = 80 *)
      val yNbGam = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        Real.fromInt (1 + (i mod 5) + (i div 10))
      | _ => 1.0)
      val gNb1 = Gam.fitGam {
        family = Glm.FamNegBin NONE, link = Glm.LinkCanonical,
        y = yNbGam, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(x1)", x = x1, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 1, tol = 1.0e~7, alpha = 0.05
      }
      val gNbOk = Gam.fitGam {
        family = Glm.FamNegBin NONE, link = Glm.LinkCanonical,
        y = yNbGam, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(x1)", x = x1, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 80, tol = 1.0e~7, alpha = 0.05
      }

      (* Gam.coefTable on near-saturated GAM where dfResid can hit 0 *)
      val xSmall = Tensor.fromList TensorDtype.f64 ([5], [0.0, 0.25, 0.5, 0.75, 1.0])
      val ySmall = Tensor.fromList TensorDtype.f64 ([5], [0.1, 0.4, 0.9, 0.5, 0.2])
      val gSat = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmall,
        xParametric = SOME (Tensor.ones TensorDtype.f64 [5, 1]),
        parametricNames = SOME (Vector.fromList ["(Intercept)"]),
        smooths = [Gam.Cubic {name = "s(x)", x = xSmall, k = 5}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = SOME [1.0e~8], maxIter = 40, tol = 1.0e~7, alpha = 0.05
      }
      val satRows = Gam.coefTable gSat
    in
      check ("GAM Cubic & Natural across GCV/UBRE/REML", critOk);
      check ("GAM Bspline, ThinPlate, TensorProd + parametric coefTable",
        #converged (Gam.summary gAllSmooths)
        andalso Vector.length (Gam.coefTable gAllSmooths) = 1
        andalso Vector.length (Gam.smoothTable gAllSmooths) = 3
        andalso Tensor.shape (#value prAll) = [n]);
      check ("GAM Poisson TensorProd REML |fdGrad|_inf <= 1e-6",
        #converged (Gam.summary gPoisTe)
        andalso Vector.length poisTeLam = 2
        andalso poisRemlFdGradInf <= 1.0e~6);
      check ("GAM FamNegBin NONE respects maxIter=1 & converges at maxIter=80",
        not (#converged (Gam.summary gNb1))
        andalso #converged (Gam.summary gNbOk));
      check ("GAM coefTable handles dfResid <= 0 cleanly",
        Vector.length satRows = 1
        andalso Real.isFinite (#estimate (Vector.sub (satRows, 0)))
        andalso Real.isFinite (#pValue (Vector.sub (satRows, 0))));
      Expect.raises ("GAM rejects negative Poisson y with StatsError.InvalidInput",
        isStatsErr StatsError.InvalidInput,
        fn () => Gam.fitGam {
          family = Glm.FamPoisson, link = Glm.LinkCanonical,
          y = Tensor.fromList TensorDtype.f64 ([5], [~1.0, 1.0, 2.0, 3.0, 4.0]),
          xParametric = NONE, parametricNames = NONE,
          smooths = [Gam.Cubic {name = "s(x)", x = xSmall, k = 4}],
          weights = NONE, offset = NONE, criterion = Gam.CritReml,
          fixedLambda = NONE, maxIter = 40, tol = 1.0e~7, alpha = 0.05
        })
    end

  fun testRegressionAuditEdgeCases () =
    let
      (* 1. Rank-deficient collinear X: df = n - rank and BOTH duplicate columns have VIF = +Inf *)
      val xCol = Tensor.fromList TensorDtype.f64 ([8, 4], [
        1.0, 1.0, 1.0, 0.2,
        1.0, 2.0, 2.0, 0.9,
        1.0, 3.0, 3.0, 0.1,
        1.0, 4.0, 4.0, 0.8,
        1.0, 5.0, 5.0, 0.3,
        1.0, 6.0, 6.0, 0.7,
        1.0, 7.0, 7.0, 0.4,
        1.0, 8.0, 8.0, 0.6
      ])
      val yCol = Tensor.fromList TensorDtype.f64 ([8], [3.2, 5.8, 7.1, 9.7, 11.4, 13.6, 15.5, 17.6])
      val fitCol = Regression.fitOls {
        x = xCol, y = yCol, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val smCol = Regression.summary fitCol
      val diagCol = Regression.diagnostics fitCol
      val vifCol = Tensor.toRealVector (#vif diagCol)

      (* 2. No-intercept OLS R^2 and Adj R^2 verified against R lm(y ~ 0 + x) *)
      val xNi = Tensor.fromList TensorDtype.f64 ([5, 1], [1.0, 2.0, 3.0, 4.0, 5.0])
      val yNi = Tensor.fromList TensorDtype.f64 ([5], [2.1, 3.9, 6.2, 7.8, 10.1])
      val fitNi = Regression.fitOls {
        x = xNi, y = yNi, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val smNi = Regression.summary fitNi
      val bNi = #estimate (Vector.sub (Regression.coefTable fitNi, 0))

      (* 3. Constant y (TSS = 0) yields R^2 = 1.0 and sigma = 0.0 *)
      val xConst = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 1.0, 1.0, 2.0, 1.0, 3.0, 1.0, 4.0, 1.0, 5.0, 1.0, 6.0
      ])
      val yConst = Tensor.fromList TensorDtype.f64 ([6], [5.0, 5.0, 5.0, 5.0, 5.0, 5.0])
      val fitConst = Regression.fitOls {
        x = xConst, y = yConst, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val smConst = Regression.summary fitConst

      (* 4. Saturated model (dfResid = 0) *)
      val xSat = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 1.0, 1.0])
      val ySat = Tensor.fromList TensorDtype.f64 ([2], [2.0, 5.0])
      val fitSat = Regression.fitOls {
        x = xSat, y = ySat, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val smSat = Regression.summary fitSat

      (* 5. Exact WLS VIF verified against R lm(x1 ~ x2, weights = w) *)
      val xWls = Tensor.fromList TensorDtype.f64 ([8, 3], [
        1.0, 1.0, 1.1,
        1.0, 2.0, 1.9,
        1.0, 3.0, 3.2,
        1.0, 4.0, 3.8,
        1.0, 5.0, 5.3,
        1.0, 6.0, 5.7,
        1.0, 7.0, 7.2,
        1.0, 8.0, 7.9
      ])
      val yWls = Tensor.fromList TensorDtype.f64 ([8], [2.0, 4.0, 5.0, 8.0, 9.0, 12.0, 13.0, 16.0])
      val wWls = Tensor.fromList TensorDtype.f64 ([8], [1.0, 4.0, 1.0, 9.0, 2.0, 1.0, 5.0, 3.0])
      val fitWls = Regression.fitOls {
        x = xWls, y = yWls, weights = SOME wWls, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val vifWls = Tensor.toRealVector (#vif (Regression.diagnostics fitWls))

      (* 6. Scale invariance for tiny (1e-13) and huge (1e8) predictor scaling *)
      val xTiny = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 1.0e~13, 1.0, 2.0e~13, 1.0, 3.0e~13, 1.0, 4.0e~13, 1.0, 5.0e~13, 1.0, 6.0e~13
      ])
      val xHuge = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 1.0e8, 1.0, 2.0e8, 1.0, 3.0e8, 1.0, 4.0e8, 1.0, 5.0e8, 1.0, 6.0e8
      ])
      val yScale = Tensor.fromList TensorDtype.f64 ([6], [3.1, 5.0, 6.9, 9.1, 11.0, 12.9])
      val fitTiny = Regression.fitOls {
        x = xTiny, y = yScale, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val fitHuge = Regression.fitOls {
        x = xHuge, y = yScale, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val bTiny = #estimate (Vector.sub (Regression.coefTable fitTiny, 1))
      val bHuge = #estimate (Vector.sub (Regression.coefTable fitHuge, 1))

      (* 7. Unit leverage (h_ii = 1) diagnostics have no NaN *)
      val xLev1 = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 0.0,
        1.0, 0.0,
        1.0, 0.0,
        1.0, 0.0,
        1.0, 0.0,
        0.0, 1.0
      ])
      val yLev1 = Tensor.fromList TensorDtype.f64 ([6], [1.0, 2.0, 1.5, 2.5, 1.8, 10.0])
      val fitLev1 = Regression.fitOls {
        x = xLev1, y = yLev1, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val diagLev1 = Regression.diagnostics fitLev1
      val noNanLev1 =
        RealVector.all (fn v => not (Real.isNan v)) (Tensor.toRealVector (#cooksD diagLev1))
        andalso RealVector.all (fn v => not (Real.isNan v)) (Tensor.toRealVector (#dffits diagLev1))
        andalso RealVector.all (fn v => not (Real.isNan v)) (Tensor.toRealVector (#studentizedResid diagLev1))

      (* 8. fitRobustMm on exact noiseless data terminates & recovers exact coefficients *)
      val xExact = Tensor.tabulate TensorDtype.f64 ([16, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt (i + 1)
      | _ => 0.0)
      val yExact = Tensor.tabulate TensorDtype.f64 ([16], fn [i] =>
        2.0 + 3.0 * Real.fromInt (i + 1)
      | _ => 0.0)
      val fitMmExact = Regression.fitRobustMm {seed = 0w7} {
        x = xExact, y = yExact, featureNames = NONE
      }
      val mmExactRows = Regression.robustCoefTable fitMmExact

      (* 9. Quantile regression extreme tau with "nid" and "ker" *)
      val xQ = Tensor.tabulate TensorDtype.f64 ([30, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt i / 29.0
      | _ => 0.0)
      val yQ = Tensor.tabulate TensorDtype.f64 ([30], fn [i] =>
        1.0 + 2.0 * (Real.fromInt i / 29.0) + 0.1 * Math.sin (Real.fromInt i)
      | _ => 0.0)
      val qNidExt = Regression.fitQuantile {
        tau = 1.0e~4, seMethod = "nid", bootstrapReps = 20, seed = 0w1, alpha = 0.05
      } {x = xQ, y = yQ, featureNames = NONE}
      val qKer = Regression.fitQuantile {
        tau = 0.5, seMethod = "ker", bootstrapReps = 20, seed = 0w1, alpha = 0.05
      } {x = xQ, y = yQ, featureNames = NONE}
      val qNidOk = Vector.all (fn r => Real.isFinite (#estimate r) andalso Real.isFinite (#se r))
                     (Regression.quantileCoefTable qNidExt)
      val qKerOk = Vector.all (fn r => Real.isFinite (#se r) andalso #se r > 0.0)
                     (Regression.quantileCoefTable qKer)

      (* 10. Single-cluster CovCluster1 (including zero-weighted second cluster) raises InsufficientData *)
      val grpSingleActive = Tensor.fromList TensorDtype.i64 ([6], [
        Int64.fromInt 0, Int64.fromInt 0, Int64.fromInt 0,
        Int64.fromInt 0, Int64.fromInt 0, Int64.fromInt 1
      ])
      val wDropLast = Tensor.fromList TensorDtype.f64 ([6], [1.0, 1.0, 1.0, 1.0, 1.0, 0.0])
    in
      check ("Collinear OLS df = n - rank and both duplicate columns have VIF = +Inf",
        #rank smCol = 3 andalso #dfResid smCol = 5
        andalso not (Real.isFinite (RealVector.sub (vifCol, 1))) andalso RealVector.sub (vifCol, 1) > 0.0
        andalso not (Real.isFinite (RealVector.sub (vifCol, 2))) andalso RealVector.sub (vifCol, 2) > 0.0
        andalso Real.isFinite (RealVector.sub (vifCol, 3)) andalso RealVector.sub (vifCol, 3) >= 1.0);
      check ("No-intercept OLS matches R uncentered R^2 and Adj R^2",
        approx (1.0e~9, #rSquared smNi, 0.999505351830)
        andalso approx (1.0e~9, #adjRSquared smNi, 0.999381689787)
        andalso approx (1.0e~9, bNi, 2.003636363636));
      check ("Constant y (TSS = 0) yields R^2 = 1.0 and sigma = 0.0",
        approx (1.0e~12, #rSquared smConst, 1.0)
        andalso approx (1.0e~12, #sigma smConst, 0.0));
      check ("Saturated OLS (dfResid = 0) produces finite parameters",
        #dfResid smSat = 0
        andalso approx (1.0e~12, #estimate (Vector.sub (Regression.coefTable fitSat, 0)), 2.0)
        andalso approx (1.0e~12, #estimate (Vector.sub (Regression.coefTable fitSat, 1)), 3.0));
      check ("WLS VIF matches exact R 1/(1 - R_w^2) = 138.2278062",
        relApprox (1.0e~7, RealVector.sub (vifWls, 1), 138.227806207273)
        andalso relApprox (1.0e~7, RealVector.sub (vifWls, 2), 138.227806207273));
      check ("OLS is scale-invariant for X * 1e-13 and X * 1e8",
        #rank (Regression.summary fitTiny) = 2
        andalso #rank (Regression.summary fitHuge) = 2
        andalso relApprox (1.0e~8, bTiny * 1.0e~13, bHuge * 1.0e8)
        andalso approx (1.0e~10, #rSquared (Regression.summary fitTiny), #rSquared (Regression.summary fitHuge)));
      check ("Diagnostics with unit leverage h_ii = 1 produce no NaN", noNanLev1);
      check ("fitRobustMm on exact noiseless data terminates & recovers exact beta",
        approx (1.0e~9, #estimate (Vector.sub (mmExactRows, 0)), 2.0)
        andalso approx (1.0e~9, #estimate (Vector.sub (mmExactRows, 1)), 3.0));
      check ("fitQuantile extreme tau nid and ker bandwidth SEs are finite", qNidOk andalso qKerOk);
      Expect.raises ("CovCluster1 with < 2 active clusters raises InsufficientData",
        isStatsErr StatsError.InsufficientData,
        fn () => Regression.fitOls {
          x = xConst, y = yScale, weights = SOME wDropLast, featureNames = NONE,
          covType = Regression.CovCluster1 grpSingleActive, alpha = 0.05
        })
    end

  fun testGlmAuditEdgeCases () =
    let
      (* 1. Complete separation in Binomial GLM across Logit, Probit, Cloglog *)
      val xSep = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, ~2.0,
        1.0, ~1.0,
        1.0, 1.0,
        1.0, 2.0
      ])
      val ySep = Tensor.fromList TensorDtype.f64 ([4], [0.0, 0.0, 1.0, 1.0])
      val sepLinks = [Glm.LinkLogit, Glm.LinkProbit, Glm.LinkCloglog]
      val sepOk = List.all (fn lnk =>
        let
          val f = Glm.fit {
            family = Glm.FamBinomial, link = lnk, x = xSep, y = ySep,
            trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
            featureNames = NONE, covType = Regression.CovClassical,
            maxIter = 50, tol = 1.0e~8, alpha = 0.05
          }
          val s = Glm.summary f
        in
          Real.isFinite (#deviance s) andalso #deviance s >= 0.0 andalso #deviance s < 1.0e~4
          andalso Real.isFinite (#logLik s) andalso #logLik s <= 0.0
          andalso RealVector.all Real.isFinite (Tensor.toRealVector (Glm.residuals Glm.ResidDeviance f))
        end) sepLinks

      (* 2. Precision-weighted Gamma and InverseGaussian logLik weight-scaling invariance *)
      val xG = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 1.0, 1.0, 2.0, 1.0, 3.0, 1.0, 4.0, 1.0, 5.0, 1.0, 6.0
      ])
      val yG = Tensor.fromList TensorDtype.f64 ([6], [1.5, 2.2, 3.8, 4.1, 6.5, 8.0])
      val w1 = Tensor.fromList TensorDtype.f64 ([6], [1.0, 2.0, 3.0, 1.0, 2.0, 3.0])
      val w5 = Tensor.fromList TensorDtype.f64 ([6], [5.0, 10.0, 15.0, 5.0, 10.0, 15.0])
      fun checkWeightScaleInv fam =
        let
          val f1 = Glm.fit {
            family = fam, link = Glm.LinkLog, x = xG, y = yG,
            trials = NONE, weights = SOME w1, offset = NONE, xInflate = NONE,
            featureNames = NONE, covType = Regression.CovClassical,
            maxIter = 60, tol = 1.0e~10, alpha = 0.05
          }
          val f5 = Glm.fit {
            family = fam, link = Glm.LinkLog, x = xG, y = yG,
            trials = NONE, weights = SOME w5, offset = NONE, xInflate = NONE,
            featureNames = NONE, covType = Regression.CovClassical,
            maxIter = 60, tol = 1.0e~10, alpha = 0.05
          }
        in
          relApprox (1.0e~9, #logLik (Glm.summary f1), #logLik (Glm.summary f5))
        end

      (* 3. Offset in Poisson GLM fit and predict *)
      val offP = Tensor.fromList TensorDtype.f64 ([6], [0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
      val yP = Tensor.fromList TensorDtype.f64 ([6], [2.0, 3.0, 5.0, 7.0, 10.0, 14.0])
      val fOff = Glm.fit {
        family = Glm.FamPoisson, link = Glm.LinkLog, x = xG, y = yP,
        trials = NONE, weights = NONE, offset = SOME offP, xInflate = NONE,
        featureNames = NONE, covType = Regression.CovClassical,
        maxIter = 60, tol = 1.0e~10, alpha = 0.05
      }
      val prOff0 = Glm.predict fOff {xNew = xG, offsetNew = NONE, kind = "link"}
      val prOff1 = Glm.predict fOff {xNew = xG, offsetNew = SOME offP, kind = "link"}
      val offShiftOk =
        approx (1.0e~12,
          Tensor.get (#value prOff1, [5]) - Tensor.get (#value prOff0, [5]), 1.0)

      (* 4. Zero-dispersion Gaussian GLM profileCi raises SingularMatrix *)
      val yExactG = Tensor.fromList TensorDtype.f64 ([6], [2.0, 4.0, 6.0, 8.0, 10.0, 12.0])
      val fZeroDisp = Glm.fit {
        family = Glm.FamGaussian, link = Glm.LinkIdentity, x = xG, y = yExactG,
        trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
        featureNames = NONE, covType = Regression.CovClassical,
        maxIter = 30, tol = 1.0e~10, alpha = 0.05
      }

      (* 5. Out-of-domain inverse link on predict raises InvalidInput *)
      val fGamSqrt = Glm.fit {
        family = Glm.FamGamma, link = Glm.LinkSqrt, x = xG, y = yG,
        trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
        featureNames = NONE, covType = Regression.CovClassical,
        maxIter = 60, tol = 1.0e~9, alpha = 0.05
      }
      val xBadPred = Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, ~1000.0])

      (* 6. Ordinal regression with Cloglog & tail-accurate ordinalPredict *)
      val xOrd = Tensor.fromList TensorDtype.f64 ([12, 1], [
        ~3.0, ~2.5, ~2.0, ~1.5, ~0.5, 0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0
      ])
      val yOrd = Tensor.fromList TensorDtype.i64 ([12], [
        Int64.fromInt 0, Int64.fromInt 0, Int64.fromInt 0, Int64.fromInt 0,
        Int64.fromInt 1, Int64.fromInt 1, Int64.fromInt 1, Int64.fromInt 1,
        Int64.fromInt 2, Int64.fromInt 2, Int64.fromInt 2, Int64.fromInt 2
      ])
      val fOrd = Glm.fitOrdinal {
        link = Glm.LinkCloglog, x = xOrd, y = yOrd,
        featureNames = NONE, maxIter = 80, tol = 1.0e~8
      }
      val prOrdTail = Glm.ordinalPredict fOrd (Tensor.fromList TensorDtype.f64 ([2, 1], [~20.0, 20.0]))
      val prOrdV = Tensor.toRealVector (#probs prOrdTail)
      val ordTailOk =
        RealVector.all (fn v => Real.isFinite v andalso v >= 0.0 andalso v <= 1.0) prOrdV
        andalso approx (1.0e~10, RealVector.sub (prOrdV, 0) + RealVector.sub (prOrdV, 1) + RealVector.sub (prOrdV, 2), 1.0)
        andalso approx (1.0e~10, RealVector.sub (prOrdV, 3) + RealVector.sub (prOrdV, 4) + RealVector.sub (prOrdV, 5), 1.0)

      (* 7. ZIP marginalEffects "ame" uses observation-specific xInflate (differs from "mem") *)
      val xZip = Tensor.tabulate TensorDtype.f64 ([24, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt i / 23.0
      | _ => 0.0)
      val zZip = Tensor.tabulate TensorDtype.f64 ([24, 2], fn [i, j] =>
        if j = 0 then 1.0 else if i mod 2 = 0 then ~1.5 else 1.5
      | _ => 0.0)
      val yZip = Tensor.fromList TensorDtype.f64 ([24], [
        0.0, 0.0, 1.0, 0.0, 2.0, 0.0, 1.0, 1.0,
        3.0, 0.0, 2.0, 0.0, 4.0, 0.0, 3.0, 2.0,
        5.0, 0.0, 6.0, 1.0, 7.0, 0.0, 8.0, 3.0
      ])
      val fZip = Glm.fit {
        family = Glm.FamZeroInflatedPoisson, link = Glm.LinkLog, x = xZip, y = yZip,
        trials = NONE, weights = NONE, offset = NONE, xInflate = SOME zZip,
        featureNames = NONE, covType = Regression.CovClassical,
        maxIter = 100, tol = 1.0e~7, alpha = 0.05
      }
      val meAme = Glm.marginalEffects {kind = "ame"} fZip
      val meMem = Glm.marginalEffects {kind = "mem"} fZip
      val meOk =
        Vector.length meAme = 2 andalso Vector.length meMem = 2
        andalso Real.isFinite (#estimate (Vector.sub (meAme, 1)))
        andalso Real.isFinite (#se (Vector.sub (meAme, 1)))
        andalso Real.abs (#estimate (Vector.sub (meAme, 1)) - #estimate (Vector.sub (meMem, 1))) > 1.0e~4

      val grpOne = Tensor.fromList TensorDtype.i64 ([6], [
        Int64.fromInt 0, Int64.fromInt 0, Int64.fromInt 0,
        Int64.fromInt 0, Int64.fromInt 0, Int64.fromInt 0
      ])
      val yHugeLabel = Tensor.fromList TensorDtype.i64 ([4], [
        Int64.fromInt 0, Int64.fromInt 1, Int64.fromInt 0, Int64.fromInt 100000000
      ])
      val xOrd4 = Tensor.fromList TensorDtype.f64 ([4, 1], [~2.0, ~1.0, 1.0, 2.0])
    in
      check ("Binomial GLM complete separation (Logit, Probit, Cloglog) yields small finite deviance and no NaN", sepOk);
      check ("Precision-weighted Gamma & InverseGaussian logLik invariant under weight scaling",
        checkWeightScaleInv Glm.FamGamma andalso checkWeightScaleInv Glm.FamInverseGaussian);
      check ("Poisson GLM offset propagates identically to link predictions", offShiftOk);
      check ("Ordinal Cloglog tail predictions remain finite and sum to 1", ordTailOk);
      check ("ZIP marginalEffects ame uses per-row xInflate and differs from mem", meOk);
      Expect.raises ("GLM profileCi on zero-dispersion Gaussian raises SingularMatrix",
        isStatsErr StatsError.SingularMatrix,
        fn () => Glm.profileCi {paramIdx = 1, alpha = 0.05} fZeroDisp);
      Expect.raises ("GLM predict out-of-domain inverse link raises InvalidInput",
        isStatsErr StatsError.InvalidInput,
        fn () => Glm.predict fGamSqrt {xNew = xBadPred, offsetNew = NONE, kind = "response"});
      Expect.raises ("GLM CovCluster1 with G = 1 raises InsufficientData",
        isStatsErr StatsError.InsufficientData,
        fn () => Glm.fit {
          family = Glm.FamGaussian, link = Glm.LinkIdentity, x = xG, y = yG,
          trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
          featureNames = NONE, covType = Regression.CovCluster1 grpOne,
          maxIter = 30, tol = 1.0e~8, alpha = 0.05
        });
      Expect.raises ("fitMultinomialLogit rejects huge out-of-range class label without OOM",
        isStatsErr StatsError.InvalidInput,
        fn () => Glm.fitMultinomialLogit {
          x = xSep, y = yHugeLabel, featureNames = NONE, maxIter = 20, tol = 1.0e~6
        });
      Expect.raises ("fitOrdinal rejects huge out-of-range class label without OOM",
        isStatsErr StatsError.InvalidInput,
        fn () => Glm.fitOrdinal {
          link = Glm.LinkLogit, x = xOrd4, y = yHugeLabel, featureNames = NONE, maxIter = 20, tol = 1.0e~6
        })
    end

  fun testGamAuditEdgeCases () =
    let
      val n = 24
      val z = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => Real.fromInt i / Real.fromInt (n - 1) | _ => 0.0)
      val xLin = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => Real.fromInt ((i * 7) mod n) / Real.fromInt n | _ => 0.0)

      (* 1. Collinear xParametric [1, x, x] must NOT split slope 50/50 and predictGam must match coefTable *)
      val xParCol = Tensor.tabulate TensorDtype.f64 ([n, 3], fn [i, j] =>
        if j = 0 then 1.0 else Tensor.get (xLin, [i])
      | _ => 0.0)
      val yParCol = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let val zi = Tensor.get (z, [i]) val xi = Tensor.get (xLin, [i])
        in 1.0 + 4.0 * xi + 0.5 * Math.sin (2.0 * Math.pi * zi) end
      | _ => 0.0)
      val gCol = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = yParCol, xParametric = SOME xParCol, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(z)", x = z, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 60, tol = 1.0e~8, alpha = 0.05
      }
      val ctCol = Gam.coefTable gCol
      val r1 = Vector.sub (ctCol, 1)
      val r2 = Vector.sub (ctCol, 2)
      val (activeIdx, activeEst) =
        if #aliased r2 andalso not (#aliased r1) then (1, #estimate r1)
        else if #aliased r1 andalso not (#aliased r2) then (2, #estimate r2)
        else (0, ~999.0)
      val xNewCheck = Tensor.fromList TensorDtype.f64 ([1, 3],
        if activeIdx = 1 then [1.0, 2.0, 0.0] else [1.0, 0.0, 2.0])
      val xNewDup = Tensor.fromList TensorDtype.f64 ([1, 3], [1.0, 2.0, 2.0])
      val zOne = Tensor.fromList TensorDtype.f64 ([1], [0.5])
      val prCheck = Gam.predictGam gCol {
        xParametricNew = SOME xNewCheck, smoothNew = [Gam.PredVec zOne], offsetNew = NONE, kind = "response"
      }
      val prDup = Gam.predictGam gCol {
        xParametricNew = SOME xNewDup, smoothNew = [Gam.PredVec zOne], offsetNew = NONE, kind = "response"
      }
      val colOk =
        activeIdx > 0
        andalso approx (0.1, activeEst, 4.0)
        andalso approx (1.0e~10, Tensor.get (#value prCheck, [0]), Tensor.get (#value prDup, [0]))

      (* 2. Scale invariance for tiny (1e-12) and huge (1e6) predictors in Cubic & ThinPlate *)
      val zTiny = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => 1.0e~12 * Tensor.get (z, [i]) | _ => 0.0)
      val zHuge = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => 1.0e6 * Tensor.get (z, [i]) | _ => 0.0)
      val ySmooth = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let val zi = Tensor.get (z, [i]) in Math.sin (2.0 * Math.pi * zi) + 0.05 * Real.fromInt ((i mod 3) - 1) end
      | _ => 0.0)
      val gTiny = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmooth, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(zTiny)", x = zTiny, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 60, tol = 1.0e~7, alpha = 0.05
      }
      val gHuge = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmooth, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(zHuge)", x = zHuge, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 60, tol = 1.0e~7, alpha = 0.05
      }
      val gTpsTiny = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmooth, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.ThinPlate {name = "tp(zTiny)", x = zTiny, k = 6, m = NONE}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 60, tol = 1.0e~7, alpha = 0.05
      }
      val gTpsHuge = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmooth, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.ThinPlate {name = "tp(zHuge)", x = zHuge, k = 6, m = NONE}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 60, tol = 1.0e~7, alpha = 0.05
      }
      val scaleGamOk =
        #converged (Gam.summary gTiny) andalso #converged (Gam.summary gHuge)
        andalso #converged (Gam.summary gTpsTiny) andalso #converged (Gam.summary gTpsHuge)
        andalso approx (1.0e~3, #edf (Gam.summary gTiny), #edf (Gam.summary gHuge))
        andalso approx (1.0e~3, #edf (Gam.summary gTpsTiny), #edf (Gam.summary gTpsHuge))

      (* 3. Natural cubic spline extreme linear extrapolation without cubic cancellation *)
      val yQuad = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let val zi = Tensor.get (z, [i]) in zi * zi end
      | _ => 0.0)
      val gNat = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = yQuad, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Natural {name = "ns(z)", x = z, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = SOME [1.0e~6], maxIter = 40, tol = 1.0e~8, alpha = 0.05
      }
      val prNatExt = Gam.predictGam gNat {
        xParametricNew = NONE,
        smoothNew = [Gam.PredVec (Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 1.0e6]))],
        offsetNew = NONE, kind = "response"
      }
      val yAt1 = Tensor.get (#value prNatExt, [0])
      val yAt2 = Tensor.get (#value prNatExt, [1])
      val yAt1e6 = Tensor.get (#value prNatExt, [2])
      val expectedAt1e6 = yAt1 + (yAt2 - yAt1) * (1.0e6 - 1.0)

      (* 4. fixedLambda with 0.0 on Cubic and TensorProd [0.0, 1.0] / [0.0, 0.0] does not crash *)
      val gZeroLam1 = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmooth, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(z)", x = z, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = SOME [0.0], maxIter = 40, tol = 1.0e~8, alpha = 0.05
      }
      val gTeHalfZero = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmooth, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.TensorProd {name = "te", x1 = z, x2 = xLin, k1 = 3, k2 = 3}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = SOME [0.0, 1.0], maxIter = 40, tol = 1.0e~8, alpha = 0.05
      }
      val gTeBothZero = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = ySmooth, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.TensorProd {name = "te", x1 = z, x2 = xLin, k1 = 3, k2 = 3}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = SOME [0.0, 0.0], maxIter = 40, tol = 1.0e~8, alpha = 0.05
      }
      val zeroLamOk =
        Real.isFinite (#gcv (Gam.summary gZeroLam1))
        andalso Real.isFinite (#gcv (Gam.summary gTeHalfZero))
        andalso Real.isFinite (#reml (Gam.summary gTeHalfZero))
        andalso Real.isFinite (#gcv (Gam.summary gTeBothZero))

      (* 5. Binomial GAM complete separation (Logit & Cloglog) produces finite logLik <= 0 (no 0*log(0)=NaN) *)
      val yBinSep = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => if i < n div 2 then 0.0 else 1.0 | _ => 0.0)
      val binGamOk = List.all (fn lnk =>
        let
          val gB = Gam.fitGam {
            family = Glm.FamBinomial, link = lnk,
            y = yBinSep, xParametric = NONE, parametricNames = NONE,
            smooths = [Gam.Cubic {name = "s(z)", x = z, k = 5}],
            weights = NONE, offset = NONE, criterion = Gam.CritReml,
            fixedLambda = SOME [1.0e~3], maxIter = 60, tol = 1.0e~7, alpha = 0.05
          }
          val s = Gam.summary gB
        in
          Real.isFinite (#deviance s) andalso #deviance s >= 0.0
          andalso Real.isFinite (#logLik s) andalso #logLik s <= 0.0
        end) [Glm.LinkLogit, Glm.LinkCloglog]

      (* 6. Precision-weighted Gamma GAM logLik weight-scaling invariance *)
      val yGamPos = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let val zi = Tensor.get (z, [i]) in Math.exp (0.5 + 0.8 * zi + 0.12 * Math.sin (3.0 * Math.pi * zi)) end
      | _ => 1.0)
      val wG1 = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => Real.fromInt (1 + (i mod 3)) | _ => 1.0)
      val wG5 = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => 5.0 * Real.fromInt (1 + (i mod 3)) | _ => 5.0)
      val gGamW1 = Gam.fitGam {
        family = Glm.FamGamma, link = Glm.LinkLog,
        y = yGamPos, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(z)", x = z, k = 5}],
        weights = SOME wG1, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = SOME [1.0], maxIter = 60, tol = 1.0e~8, alpha = 0.05
      }
      val gGamW5 = Gam.fitGam {
        family = Glm.FamGamma, link = Glm.LinkLog,
        y = yGamPos, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(z)", x = z, k = 5}],
        weights = SOME wG5, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = SOME [5.0], maxIter = 60, tol = 1.0e~8, alpha = 0.05
      }

      (* 7. ThinPlate combinatorial DoS guard (d = 20, k = 30 => C(30,20) >> k) *)
      val xHighD = Tensor.tabulate TensorDtype.f64 ([n, 20], fn [i, j] =>
        Real.fromInt ((i + 1) * (j + 1)) / 100.0
      | _ => 0.0)
    in
      check ("GAM collinear xParametric yields full slope & consistent predictGam", colOk);
      check ("GAM Cubic & ThinPlate scale invariance across 1e-12 and 1e6", scaleGamOk);
      check ("GAM Natural spline extreme extrapolation at x = 1e6 is cancellation-free",
        relApprox (1.0e~10, yAt1e6, expectedAt1e6));
      check ("GAM fixedLambda with 0.0 on Cubic and TensorProd does not crash", zeroLamOk);
      check ("GAM Binomial complete separation (Logit & Cloglog) has finite logLik <= 0", binGamOk);
      check ("GAM Gamma precision-weighted logLik invariant under (w, lambda) -> 5*(w, lambda)",
        relApprox (1.0e~8, #logLik (Gam.summary gGamW1), #logLik (Gam.summary gGamW5)));
      Expect.raises ("ThinPlate rejects combinatorial nullspace explosion before enumerating",
        isStatsErr StatsError.InvalidConfig,
        fn () => Gam.fitGam {
          family = Glm.FamGaussian, link = Glm.LinkCanonical,
          y = ySmooth, xParametric = NONE, parametricNames = NONE,
          smooths = [Gam.ThinPlate {name = "tp20", x = xHighD, k = 30, m = NONE}],
          weights = NONE, offset = NONE, criterion = Gam.CritReml,
          fixedLambda = NONE, maxIter = 20, tol = 1.0e~6, alpha = 0.05
        })
    end

  val tests =
    Test.describe "stats/regression_glm_gam"
      [Test.it "nist-strd-and-sandwiches" testNistStrdAndSandwiches,
       Test.it "robust-and-quantile" testRobustAndQuantile,
       Test.it "glm-all-families-and-discrete-choice" testGlmAllFamiliesAndDiscreteChoice,
       Test.it "gam-smooths-and-criteria" testGam,
       Test.it "regression-audit-edge-cases" testRegressionAuditEdgeCases,
       Test.it "glm-audit-edge-cases" testGlmAuditEdgeCases,
       Test.it "gam-audit-edge-cases" testGamAuditEdgeCases]
end

structure StatsRegressionGlmGamTestsMain =
  Main (struct val name = "stats/regression_glm_gam" val tests = StatsRegressionGlmGamTests.tests end)
val () = StatsRegressionGlmGamTestsMain.main ()
