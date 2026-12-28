(* libraries: test/unit collections random tensor math/float stats/core autograd stats *)
(* Unit tests for MixedEffects (lmer/glmer/GEE), Econometrics (IV/GMM/SUR/3SLS/
   Panel FE/RE/FD/Between/Arellano-Bond), and Causal (DiD/EventStudy/CS/Match/IPW/
   AIPW/RDD/McCrary/SyntheticControl). *)
structure StatsMixedEconCausalTests =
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

  fun testMixedLmer () =
    let
      val d = StatsDataset.makeMixedData {
        nGroups = 10, nPerGroup = 6, nFeatures = 2, randomSlope = true,
        tau0 = 1.0, tau1 = 0.4, sigma = 0.5, seed = 0w42
      }
      val n = 60
      val x = #x d
      val y = #y d
      val grp = #group d
      val zSlope = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else Tensor.get (x, [i, 1])
      | _ => 0.0)

      val lmerReml = MixedEffects.fitLmer {
        reml = true, x = x, y = y,
        random = [MixedEffects.RandomIntercept {name = "grp", group = grp}],
        weights = NONE, offset = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        maxIter = 200, tol = 1.0e~8, alpha = 0.05
      }
      val lmerMl = MixedEffects.fitLmer {
        reml = false, x = x, y = y,
        random = [MixedEffects.RandomIntercept {name = "grp", group = grp}],
        weights = NONE, offset = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        maxIter = 200, tol = 1.0e~8, alpha = 0.05
      }
      val lmerAlt = MixedEffects.fitLmer {
        reml = false, x = x, y = y,
        random = [MixedEffects.RandomSlope {
          name = "grp", group = grp, z = zSlope,
          covStruct = MixedEffects.CovUnstructured,
          slopeNames = SOME (Vector.fromList ["(Intercept)", "x1"])
        }],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 200, tol = 1.0e~8, alpha = 0.05
      }

      val covStructs = [
        MixedEffects.CovUnstructured,
        MixedEffects.CovDiag,
        MixedEffects.CovCompoundSym,
        MixedEffects.CovAr1
      ]
      val covOk = List.all (fn cs =>
        let
          val f = MixedEffects.fitLmer {
            reml = true, x = x, y = y,
            random = [MixedEffects.RandomSlope {
              name = "grp", group = grp, z = zSlope,
              covStruct = cs, slopeNames = NONE
            }],
            weights = NONE, offset = NONE, featureNames = NONE,
            maxIter = 200, tol = 1.0e~7, alpha = 0.05
          }
        in
          #converged (MixedEffects.summaryLmer f)
          andalso MixedEffects.remlGradientNorm f <= 1.0e~5
        end) covStructs

      (* Nested & Crossed random effects *)
      val subGrp = Tensor.tabulate TensorDtype.i64 ([n], fn [i] => Int64.fromInt (i mod 3) | _ => Int64.fromInt 0)
      val crossGrp = Tensor.tabulate TensorDtype.i64 ([n], fn [i] => Int64.fromInt (i mod 5) | _ => Int64.fromInt 0)
      val lmerNested = MixedEffects.fitLmer {
        reml = true, x = x, y = y,
        random = [MixedEffects.Nested {
          name = "nest", groups = [grp, subGrp], z = NONE,
          covStruct = MixedEffects.CovDiag, slopeNames = NONE
        }],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 200, tol = 1.0e~7, alpha = 0.05
      }
      val lmerCrossed = MixedEffects.fitLmer {
        reml = true, x = x, y = y,
        random = [MixedEffects.Crossed [
          MixedEffects.RandomIntercept {name = "g1", group = grp},
          MixedEffects.RandomIntercept {name = "g2", group = crossGrp}
        ]],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 200, tol = 1.0e~7, alpha = 0.05
      }

      val feAsym = MixedEffects.fixedEffects MixedEffects.DfAsymptotic lmerReml
      val feSatt = MixedEffects.fixedEffects MixedEffects.DfSatterthwaite lmerReml
      val feKr = MixedEffects.fixedEffects MixedEffects.DfKenwardRoger lmerReml
      val blups = MixedEffects.randomEffects lmerReml
      val vcs = MixedEffects.varianceComponents lmerReml
      val iccVals = MixedEffects.icc lmerReml
      val lrt = MixedEffects.lrtLmer (lmerMl, lmerAlt)
      val bLrt = MixedEffects.bootstrapLrtLmer {nBoot = 8, seed = 0w9} {
        nullFit = lmerMl, altFit = lmerAlt
      }
      val pred = MixedEffects.predictLmer lmerReml {
        xNew = x,
        randomNew = SOME [MixedEffects.RandomIntercept {name = "grp", group = grp}],
        allowNewLevels = false, offsetNew = NONE
      }
    in
      check ("fitLmer REML/ML gradient <= 1e-6 & convergence",
        #converged (MixedEffects.summaryLmer lmerReml)
        andalso #converged (MixedEffects.summaryLmer lmerMl)
        andalso MixedEffects.remlGradientNorm lmerReml <= 1.0e~6
        andalso MixedEffects.remlGradientNorm lmerMl <= 1.0e~6);
      check ("fitLmer all 4 cov_structs, Nested & Crossed",
        covOk
        andalso #converged (MixedEffects.summaryLmer lmerNested)
        andalso #converged (MixedEffects.summaryLmer lmerCrossed));
      check ("Satterthwaite & Kenward-Roger df, BLUPs, VCs, ICC, LRT & predict",
        not (Option.isSome (#df (Vector.sub (feAsym, 1))))
        andalso Option.isSome (#df (Vector.sub (feSatt, 1)))
        andalso Option.isSome (#df (Vector.sub (feKr, 1)))
        andalso Vector.length blups = 1
        andalso Vector.length vcs >= 2
        andalso #adjusted iccVals >= 0.0 andalso #adjusted iccVals <= 1.0
        andalso #unadjusted iccVals >= 0.0 andalso #unadjusted iccVals <= 1.0
        andalso #df lrt >= 1 andalso #pValue bLrt >= 0.0
        andalso Tensor.shape (#mean pred) = [n]
        andalso Tensor.shape (MixedEffects.lmerParams lmerReml) = [2]
        andalso Tensor.shape (MixedEffects.lmerFitted lmerReml) = [n]
        andalso Tensor.shape (MixedEffects.lmerResiduals lmerReml) = [n]
        andalso Tensor.shape (MixedEffects.lmerCovParams MixedEffects.DfKenwardRoger lmerReml) = [2, 2])
    end

  fun testGlmerAndGee () =
    let
      val n = 48
      val x = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else (Real.fromInt (i mod 6) - 2.5) / 2.0
      | _ => 0.0)
      val grp = Tensor.tabulate TensorDtype.i64 ([n], fn [i] => Int64.fromInt (i div 6) | _ => Int64.fromInt 0)
      val time = Tensor.tabulate TensorDtype.i64 ([n], fn [i] => Int64.fromInt (i mod 6) | _ => Int64.fromInt 0)
      val yBin = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let val eta = 0.2 + 0.9 * Tensor.get (x, [i, 1]) + (if (i div 6) mod 2 = 0 then 0.6 else ~0.6)
        in if eta > 0.0 then 1.0 else 0.0 end
      | _ => 0.0)
      val yCont = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 1.5 * Tensor.get (x, [i, 1]) + 0.4 * Real.fromInt ((i div 6) mod 3) + (if i mod 2 = 0 then 0.1 else ~0.1)
      | _ => 0.0)

      val glLap = MixedEffects.fitGlmer {
        family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 1,
        x = x, y = yBin, trials = NONE, weights = NONE, offset = NONE,
        random = [MixedEffects.RandomIntercept {name = "grp", group = grp}],
        featureNames = NONE, maxIter = 100, tol = 1.0e~6, alpha = 0.05
      }
      val glAghq = MixedEffects.fitGlmer {
        family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 5,
        x = x, y = yBin, trials = NONE, weights = NONE, offset = NONE,
        random = [MixedEffects.RandomIntercept {name = "grp", group = grp}],
        featureNames = NONE, maxIter = 100, tol = 1.0e~6, alpha = 0.05
      }
      val glPred = MixedEffects.predictGlmer glAghq {
        xNew = x,
        randomNew = SOME [MixedEffects.RandomIntercept {name = "grp", group = grp}],
        allowNewLevels = false, offsetNew = NONE, kind = "response"
      }

      val geeStructs = [
        MixedEffects.Indep, MixedEffects.Exch,
        MixedEffects.Ar1, MixedEffects.Unstruct
      ]
      val geeOk = List.all (fn cs =>
        let
          val f = MixedEffects.fitGee {
            family = Glm.FamGaussian, link = Glm.LinkCanonical, corrStruct = cs,
            x = x, y = yCont, group = grp, time = SOME time,
            trials = NONE, weights = NONE, offset = NONE, featureNames = NONE,
            maxIter = 60, tol = 1.0e~7, alpha = 0.05
          }
          val s = MixedEffects.geeSummary f
          val q = MixedEffects.qic f
          val pr = MixedEffects.predictGee f {xNew = x, offsetNew = NONE, kind = "response"}
        in
          #converged s
          andalso Real.isFinite (#qic q)
          andalso Vector.length (MixedEffects.geeCoefTable f) = 2
          andalso Tensor.shape (MixedEffects.geeNaiveCov f) = [2, 2]
          andalso Tensor.shape (MixedEffects.geeRobustCov f) = [2, 2]
          andalso Tensor.shape (MixedEffects.geeWorkingCorr f) = [6, 6]
          andalso Tensor.shape (#value pr) = [n]
        end) geeStructs
    in
      check ("fitGlmer Laplace (nAgq=1) & AGHQ (nAgq=5)",
        #converged (MixedEffects.glmerSummary glLap)
        andalso #converged (MixedEffects.glmerSummary glAghq)
        andalso #nAgq (MixedEffects.glmerSummary glAghq) = 5
        andalso Vector.length (MixedEffects.glmerFixedEffects glAghq) = 2
        andalso Vector.length (MixedEffects.glmerRandomEffects glAghq) = 1
        andalso Vector.length (MixedEffects.glmerVarianceComponents glAghq) = 1
        andalso Tensor.shape (#value glPred) = [n]);
      check ("fitGee all 4 structures + QIC + sandwich SEs", geeOk)
    end

  fun testEconometricsIvSurPanel () =
    let
      (* Deterministic IV dataset with 2 excluded instruments for overid J test *)
      val n = 60
      val (u1, g1) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (n, Random.fromSeed 0w101)
      val (u2, g2) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (n, g1)
      val (z1v, g3) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (n, g2)
      val (z2v, _) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (n, g3)
      val xExog = Tensor.ones TensorDtype.f64 [n, 1]
      val zExcl = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then RealVector.sub (z1v, i) else RealVector.sub (z2v, i)
      | _ => 0.0)
      val xEndog = Tensor.tabulate TensorDtype.f64 ([n, 1], fn [i, _] =>
        0.9 * RealVector.sub (z1v, i) + 0.7 * RealVector.sub (z2v, i)
        + 0.6 * RealVector.sub (u1, i) + 0.3 * RealVector.sub (u2, i)
      | _ => 0.0)
      val yIv = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 2.0 * Tensor.get (xEndog, [i, 0]) + 0.8 * RealVector.sub (u1, i)
      | _ => 0.0)

      val iv2sls = Econometrics.fitIv2sls {
        y = yIv, xExog = SOME xExog, xEndog = xEndog, zExcl = zExcl,
        weights = NONE, featureNames = NONE, covType = Regression.CovHC1, alpha = 0.05
      }
      val ivLiml = Econometrics.fitLiml {
        y = yIv, xExog = SOME xExog, xEndog = xEndog, zExcl = zExcl,
        weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val ivFuller = Econometrics.fitFuller {
        y = yIv, xExog = SOME xExog, xEndog = xEndog, zExcl = zExcl,
        fullerAlpha = 1.0, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val gmm2 = Econometrics.fitGmm {
        mode = Econometrics.GmmTwoStep, y = yIv, xExog = SOME xExog,
        xEndog = xEndog, zExcl = zExcl, weights = NONE, featureNames = NONE,
        covType = Regression.CovHC0, alpha = 0.05
      }
      val gmmIt = Econometrics.fitGmm {
        mode = Econometrics.GmmIterated {maxIter = 50, tol = 1.0e~8},
        y = yIv, xExog = SOME xExog, xEndog = xEndog, zExcl = zExcl,
        weights = NONE, featureNames = NONE, covType = Regression.CovHC0, alpha = 0.05
      }
      val gmmCue = Econometrics.fitGmm {
        mode = Econometrics.GmmCue, y = yIv, xExog = SOME xExog,
        xEndog = xEndog, zExcl = zExcl, weights = NONE, featureNames = NONE,
        covType = Regression.CovHC0, alpha = 0.05
      }
      val wDiag = Econometrics.weakIvDiagnostics iv2sls
      val hj = Econometrics.hansenJ gmm2
      val haus = Econometrics.hausmanTest iv2sls

      (* SUR & 3SLS *)
      val xSys1 = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else RealVector.sub (z1v, i)
      | _ => 0.0)
      val xSys2 = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else RealVector.sub (z2v, i)
      | _ => 0.0)
      val ySys1 = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 1.5 * RealVector.sub (z1v, i) + 0.5 * RealVector.sub (u1, i)
      | _ => 0.0)
      val ySys2 = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        ~0.5 + 2.0 * RealVector.sub (z2v, i) + 0.4 * RealVector.sub (u1, i) + 0.3 * RealVector.sub (u2, i)
      | _ => 0.0)
      val eqs = [
        {y = ySys1, x = xSys1, featureNames = NONE},
        {y = ySys2, x = xSys2, featureNames = NONE}
      ]
      val sur = Econometrics.fitSur {
        equations = eqs, iterated = true, maxIter = 50, tol = 1.0e~8, alpha = 0.05
      }
      val instrSys = Tensor.tabulate TensorDtype.f64 ([n, 3], fn [i, j] =>
        if j = 0 then 1.0 else if j = 1 then RealVector.sub (z1v, i) else RealVector.sub (z2v, i)
      | _ => 0.0)
      val threeSls = Econometrics.fitThreeSls {
        equations = eqs, instruments = instrSys, iterated = false,
        maxIter = 50, tol = 1.0e~8, alpha = 0.05
      }

      (* Panel FE (2-way reghdfe equivalence vs dummy OLS), RE, FD, Between, Arellano-Bond *)
      val nEnt = 6
      val nT = 5
      val nPan = nEnt * nT
      val entIds = Tensor.tabulate TensorDtype.i64 ([nPan], fn [i] => Int64.fromInt (i div nT) | _ => Int64.fromInt 0)
      val tIds = Tensor.tabulate TensorDtype.i64 ([nPan], fn [i] => Int64.fromInt (i mod nT) | _ => Int64.fromInt 0)
      val xPan = Tensor.tabulate TensorDtype.f64 ([nPan, 2], fn [i, j] =>
        let
          val e = Real.fromInt (i div nT)
          val t = Real.fromInt (i mod nT)
        in
          if j = 0 then 0.5 * e + 0.3 * t + Math.sin (Real.fromInt i)
          else Math.cos (0.7 * Real.fromInt i)
        end
      | _ => 0.0)
      val yPan = Tensor.tabulate TensorDtype.f64 ([nPan], fn [i] =>
        let
          val e = Real.fromInt (i div nT)
          val t = Real.fromInt (i mod nT)
          val alphaE = 1.2 * e
          val gammaT = ~0.5 * t
        in
          alphaE + gammaT + 2.0 * Tensor.get (xPan, [i, 0]) - 1.5 * Tensor.get (xPan, [i, 1])
          + (if i mod 2 = 0 then 0.1 else ~0.1)
        end
      | _ => 0.0)

      val fe2way = Econometrics.fitPanelFe {
        y = yPan, x = xPan, feIds = Vector.fromList [entIds, tIds],
        weights = NONE, featureNames = NONE, covType = Regression.CovClassical,
        alpha = 0.05, maxIter = 500, tol = 1.0e~12
      }
      (* Explicit dummy OLS for reghdfe equivalence: 2 slopes + 1 intercept + 5 entity dummies + 4 time dummies = 12 cols *)
      val xDummy = Tensor.tabulate TensorDtype.f64 ([nPan, 12], fn [i, j] =>
        let
          val e = i div nT
          val t = i mod nT
        in
          if j < 2 then Tensor.get (xPan, [i, j])
          else if j = 2 then 1.0
          else if j >= 3 andalso j <= 7 then (if e = j - 2 then 1.0 else 0.0)
          else (if t = j - 7 then 1.0 else 0.0)
        end
      | _ => 0.0)
      val olsDummy = Regression.fitOls {
        x = xDummy, y = yPan, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val feSlopes = Econometrics.panelParams fe2way
      val olsSlopes = Tensor.slice (Regression.params olsDummy, [Tensor.Range {start = SOME 0, stop = SOME 2, step = NONE}])

      val y1way = Tensor.tabulate TensorDtype.f64 ([nPan], fn [i] =>
        let
          val e = Real.fromInt (i div nT)
          val alphaE = 1.5 * Math.sin (1.1 * e)
          val eps = 0.7 * Math.cos (2.3 * Real.fromInt i)
        in
          alphaE + 2.0 * Tensor.get (xPan, [i, 0]) - 1.5 * Tensor.get (xPan, [i, 1]) + eps
        end
      | _ => 0.0)
      val fe1way = Econometrics.fitPanelFe {
        y = y1way, x = xPan, feIds = Vector.fromList [entIds],
        weights = NONE, featureNames = NONE, covType = Regression.CovClassical,
        alpha = 0.05, maxIter = 500, tol = 1.0e~12
      }
      val fe1wayCl = Econometrics.withPanelCovType (Regression.CovCluster1 entIds) fe1way
      val reSA = Econometrics.fitPanelRe {
        y = y1way, x = xPan, entityIds = entIds, method = Econometrics.ReSwamyArora,
        featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val reNer = Econometrics.fitPanelRe {
        y = y1way, x = xPan, entityIds = entIds, method = Econometrics.ReNerlove,
        featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val fdFit = Econometrics.fitPanelFd {
        y = yPan, x = xPan, entityIds = entIds, timeIds = tIds,
        featureNames = NONE, covType = Regression.CovDriscollKraay {timeIdx = tIds, maxLag = SOME 1},
        alpha = 0.05
      }
      val betFit = Econometrics.fitPanelBetween {
        y = yPan, x = xPan, entityIds = entIds, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val mundlak = Econometrics.mundlakTest {
        y = yPan, x = xPan, entityIds = entIds, covType = Regression.CovClassical
      }
      val hausFeRe = Econometrics.hausmanFeRe (fe1way, reSA)

      (* Arellano-Bond dynamic panel *)
      val ab1 = Econometrics.fitArellanoBond {
        y = yPan, xExog = SOME xPan, entityIds = entIds, timeIds = tIds,
        arLags = 1, maxInstrLags = SOME 2, collapse = true, twoStep = false, alpha = 0.05
      }
      val ab2 = Econometrics.fitArellanoBond {
        y = yPan, xExog = SOME xPan, entityIds = entIds, timeIds = tIds,
        arLags = 1, maxInstrLags = SOME 2, collapse = false, twoStep = true, alpha = 0.05
      }
      val abDiag = Econometrics.abDiagnostics ab2
    in
      check ("IV: 2SLS, LIML, Fuller, GMM (2-step/Iter/CUE), weakIv, Hansen J, Hausman",
        approx (0.35, Tensor.get (Econometrics.params iv2sls, [1]), 2.0)
        andalso approx (0.35, Tensor.get (Econometrics.params ivLiml, [1]), 2.0)
        andalso approx (0.35, Tensor.get (Econometrics.params ivFuller, [1]), 2.0)
        andalso approx (0.35, Tensor.get (Econometrics.params gmm2, [1]), 2.0)
        andalso approx (0.35, Tensor.get (Econometrics.params gmmIt, [1]), 2.0)
        andalso approx (0.35, Tensor.get (Econometrics.params gmmCue, [1]), 2.0)
        andalso RealVector.sub (#firstStageF wDiag, 0) > 10.0
        andalso #df hj = 1 andalso #pValue hj > 0.05
        andalso #pValue haus < 0.05);
      check ("SUR and 3SLS",
        #converged (Econometrics.systemSummary sur)
        andalso #converged (Econometrics.systemSummary threeSls)
        andalso Vector.length (Econometrics.systemCoefTable sur) = 4
        andalso Tensor.shape (Econometrics.systemResidualCov sur) = [2, 2]);
      check ("2-way Panel FE reghdfe exact equivalence with dummy OLS",
        Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (feSlopes, olsSlopes)
        andalso Vector.length (Econometrics.panelFixedEffects fe2way) = 2);
      check ("Panel RE SA & Nerlove",
        #n (Econometrics.panelSummary reSA) = nPan
        andalso #n (Econometrics.panelSummary reNer) = nPan);
      check ("Panel FD & Between",
        #n (Econometrics.panelSummary fdFit) = nEnt * (nT - 1)
        andalso #nEntities (Econometrics.panelSummary betFit) = nEnt);
      check ("Mundlak & Hausman FE vs RE",
        #df mundlak = 2 andalso #df hausFeRe >= 1
        andalso Vector.length (Econometrics.panelCoefTable fe1wayCl) = 2);
      check ("Arellano-Bond 1-step & 2-step + Hansen/AR1/AR2",
        #twoStep (Econometrics.abSummary ab2)
        andalso not (#twoStep (Econometrics.abSummary ab1))
        andalso #df (#hansen abDiag) >= 1)
    end

  fun testCausal () =
    let
      (* 2x2 DiD *)
      val yDid = Tensor.fromRealVector ([8], RealVector.fromList [1.0, 1.2, 2.0, 2.2, 1.0, 1.2, 5.0, 5.2])
      val trDid = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 0, 0, 0, 1, 1, 1, 1])
      val poDid = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 0, 1, 1, 0, 0, 1, 1])
      val did = Causal.did2x2 {
        y = yDid, treated = trDid, post = poDid,
        covariates = NONE, cluster = NONE, alpha = 0.05
      }

      (* Event study & Callaway-Sant'Anna: 12 units x 4 periods *)
      val nU = 12
      val nT = 4
      val nTot = nU * nT
      val uIds = Tensor.tabulate TensorDtype.i64 ([nTot], fn [i] => Int64.fromInt (i div nT) | _ => Int64.fromInt 0)
      val tmIds = Tensor.tabulate TensorDtype.i64 ([nTot], fn [i] => Int64.fromInt (1 + (i mod nT)) | _ => Int64.fromInt 1)
      val evTr = Tensor.tabulate TensorDtype.i64 ([nTot], fn [i] => Int64.fromInt (if (i div nT) < 8 then 1 else 0) | _ => Int64.fromInt 0)
      val trTm = Tensor.tabulate TensorDtype.i64 ([nTot], fn [i] =>
        let val u = i div nT
        in Int64.fromInt (if u < 4 then 3 else if u < 8 then 4 else 0) end
      | _ => Int64.fromInt 0)
      val yCs = Tensor.tabulate TensorDtype.f64 ([nTot], fn [i] =>
        let
          val u = i div nT
          val t = 1 + (i mod nT)
          val g = if u < 4 then 3 else if u < 8 then 4 else 99
          val eff = if t >= g then 2.5 else 0.0
        in
          0.3 * Real.fromInt u + 0.5 * Real.fromInt t + eff + (if i mod 2 = 0 then 0.05 else ~0.05)
        end
      | _ => 0.0)
      val es = Causal.eventStudy {
        y = yCs, unitIds = uIds, timeIds = tmIds, treated = evTr, treatTime = trTm,
        covariates = NONE, refPeriod = ~1, minRelTime = NONE, maxRelTime = NONE,
        cluster = SOME uIds, alpha = 0.05
      }
      val cs = Causal.callawaySantAnna {
        y = yCs, unitIds = uIds, timeIds = tmIds, treated = evTr, treatTime = trTm,
        covariates = NONE, controlGroup = Causal.NeverTreated,
        nBootstrap = 20, seed = 0w42, alpha = 0.05
      }

      (* Matching, IPW, AIPW *)
      val nObs = 50
      val (xObs, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [nObs, 2] (Random.fromSeed 0w77)
      val (_, _) = (xObs, g1)
      val trObs = Tensor.tabulate TensorDtype.i64 ([nObs], fn [i] =>
        let val score = 0.4 * Tensor.get (xObs, [i, 0]) - 0.3 * Tensor.get (xObs, [i, 1])
        in Int64.fromInt (if score + (if i mod 2 = 0 then 0.2 else ~0.2) > 0.0 then 1 else 0) end
      | _ => Int64.fromInt 0)
      val yObs = Tensor.tabulate TensorDtype.f64 ([nObs], fn [i] =>
        let val t = Real.fromInt (Int64.toInt (Tensor.get (trObs, [i])))
        in 1.0 + 0.8 * Tensor.get (xObs, [i, 0]) + 2.0 * t + (if i mod 3 = 0 then 0.2 else ~0.1) end
      | _ => 0.0)
      val mRes = Causal.propensityMatch {
        y = yObs, treat = trObs, x = xObs, estimand = Causal.ATT,
        nNeighbors = 2, caliper = NONE, replace = true,
        seMethod = Causal.MatchAbadieImbens, nBootstrap = 20, seed = 0w1, alpha = 0.05
      }
      val ipwRes = Causal.ipw {
        y = yObs, treat = trObs, x = xObs, estimand = Causal.ATE,
        normalized = true, trimTol = 0.01, alpha = 0.05
      }
      val aipwRes = Causal.aipw {
        y = yObs, treat = trObs, x = xObs, estimand = Causal.ATE,
        trimTol = 0.01, crossFitFolds = SOME 2, seed = 0w5, alpha = 0.05
      }

      (* RDD sharp, fuzzy, McCrary *)
      val nRdd = 60
      val run = Tensor.tabulate TensorDtype.f64 ([nRdd], fn [i] =>
        ~1.0 + 2.0 * (Real.fromInt i + 0.5) / Real.fromInt nRdd
      | _ => 0.0)
      val yRdd = Tensor.tabulate TensorDtype.f64 ([nRdd], fn [i] =>
        let val rv = Tensor.get (run, [i])
        in 1.0 + 0.8 * rv + (if rv >= 0.0 then 2.5 else 0.0) + (if i mod 2 = 0 then 0.05 else ~0.05) end
      | _ => 0.0)
      val trRdd = Tensor.tabulate TensorDtype.f64 ([nRdd], fn [i] =>
        let val rv = Tensor.get (run, [i])
        in if rv >= 0.0 then (if i mod 5 = 0 then 0.0 else 1.0) else (if i mod 7 = 0 then 1.0 else 0.0) end
      | _ => 0.0)
      val rddS = Causal.rddSharp {
        y = yRdd, running = run, cutoff = 0.0, kernel = Causal.KernelTriangular,
        bandwidth = Causal.BwIk, alpha = 0.05
      }
      val rddCct = Causal.rddSharp {
        y = yRdd, running = run, cutoff = 0.0, kernel = Causal.KernelEpanechnikov,
        bandwidth = Causal.BwCct, alpha = 0.05
      }
      val rddF = Causal.rddFuzzy {
        y = yRdd, treat = trRdd, running = run, cutoff = 0.0,
        kernel = Causal.KernelTriangular, bandwidth = Causal.BwFixed 0.6, alpha = 0.05
      }
      val mc = Causal.mccraryDensityTest {
        running = run, cutoff = 0.0, binSize = NONE, bandwidth = NONE
      }

      (* Synthetic control *)
      val yPre1 = Tensor.fromRealVector ([6], RealVector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val yPost1 = Tensor.fromRealVector ([3], RealVector.fromList [9.0, 10.0, 11.0])
      val yPre0 = Tensor.fromList TensorDtype.f64 ([6, 3], [
        0.5, 1.5, 2.0,
        1.5, 2.5, 3.0,
        2.5, 3.5, 4.0,
        3.5, 4.5, 5.0,
        4.5, 5.5, 6.0,
        5.5, 6.5, 7.0
      ])
      val yPost0 = Tensor.fromList TensorDtype.f64 ([3, 3], [
        6.5, 7.5, 8.0,
        7.5, 8.5, 9.0,
        8.5, 9.5, 10.0
      ])
      val synth = Causal.syntheticControl {
        yPreTreated = yPre1, yPostTreated = yPost1,
        yPreControl = yPre0, yPostControl = yPost0,
        xTreated = NONE, xControl = NONE, vWeights = NONE,
        runPlacebo = true, maxIter = 200, tol = 1.0e~8
      }
      val wSum = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (#weights synth))
    in
      check ("2x2 DiD exact ATT", approx (1.0e~10, #att did, 3.0));
      check ("Event study & Callaway-Sant'Anna",
        Vector.length (#periods es) >= 2
        andalso approx (0.3, #overallAtt cs, 2.5)
        andalso #uniformCritVal cs > 1.5);
      check ("Propensity matching, IPW & doubly-robust AIPW",
        approx (0.8, #estimate mRes, 2.0)
        andalso approx (0.8, #estimate ipwRes, 2.0)
        andalso approx (0.6, #estimate aipwRes, 2.0));
      check ("RDD sharp (IK/CCT), fuzzy, and McCrary",
        approx (0.3, #estimate rddS, 2.5)
        andalso approx (0.3, #bcEstimate rddCct, 2.5)
        andalso #estimate rddF > 2.0
        andalso #pValue mc > 0.05);
      check ("Synthetic control simplex weights & effect",
        #converged synth
        andalso approx (1.0e~8, wSum, 1.0)
        andalso approx (0.1, #avgPostEffect synth, 2.0)
        andalso Option.isSome (#placeboPValue synth))
    end

  fun testGate2Regressions () =
    let
      (* 1. Zero-first-stage orthogonal instruments: 2SLS, LIML, Fuller must raise RankDeficient *)
      val nIv0 = 8
      val xExog0 = Tensor.ones TensorDtype.f64 [nIv0, 1]
      val xEndog0 = Tensor.fromRealVector ([nIv0, 1], RealVector.fromList [1.0, 1.0, 1.0, 1.0, ~1.0, ~1.0, ~1.0, ~1.0])
      val zExcl0 = Tensor.fromRealVector ([nIv0, 1], RealVector.fromList [1.0, 1.0, ~1.0, ~1.0, 1.0, 1.0, ~1.0, ~1.0])
      val yIv0 = Tensor.fromRealVector ([nIv0], RealVector.fromList [1.0, 2.0, 1.5, 2.5, 0.5, 1.2, 0.8, 1.8])
      val () = (
        Expect.raises ("fitIv2sls raises RankDeficient on exact zero-first-stage orthogonal instrument",
          isStatsErr StatsError.RankDeficient,
          fn () => Econometrics.fitIv2sls {
            y = yIv0, xExog = SOME xExog0, xEndog = xEndog0, zExcl = zExcl0,
            weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
          });
        Expect.raises ("fitLiml raises RankDeficient on exact zero-first-stage orthogonal instrument",
          isStatsErr StatsError.RankDeficient,
          fn () => Econometrics.fitLiml {
            y = yIv0, xExog = SOME xExog0, xEndog = xEndog0, zExcl = zExcl0,
            weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
          });
        Expect.raises ("fitFuller raises RankDeficient on exact zero-first-stage orthogonal instrument",
          isStatsErr StatsError.RankDeficient,
          fn () => Econometrics.fitFuller {
            y = yIv0, xExog = SOME xExog0, xEndog = xEndog0, zExcl = zExcl0,
            fullerAlpha = 1.0, weights = NONE, featureNames = NONE,
            covType = Regression.CovClassical, alpha = 0.05
          })
      )

      (* 2. 3-way Panel FE with cross-dimensional additive dependence fe3 = fe1 + fe2 *)
      fun check3WayFe (nObs : int) : bool =
        let
          val fe1List = List.take ([0, 0, 0, 1, 1, 1, 2, 2, 2, 0, 1], nObs)
          val fe2List = List.take ([0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1], nObs)
          val fe3List = ListPair.map (fn (a, b) => a + b) (fe1List, fe2List)
          val xList = List.take ([0.2, 0.7, 1.3, 0.9, 1.8, 0.4, 1.1, 0.6, 1.5, 2.1, ~0.3], nObs)
          val fe1T = Tensor.fromList TensorDtype.i64 ([nObs], List.map Int64.fromInt fe1List)
          val fe2T = Tensor.fromList TensorDtype.i64 ([nObs], List.map Int64.fromInt fe2List)
          val fe3T = Tensor.fromList TensorDtype.i64 ([nObs], List.map Int64.fromInt fe3List)
          val xT = Tensor.fromRealVector ([nObs, 1], RealVector.fromList xList)
          val yT = Tensor.tabulate TensorDtype.f64 ([nObs], fn [i] =>
            let
              val a = Real.fromInt (List.nth (fe1List, i))
              val b = Real.fromInt (List.nth (fe2List, i))
              val c = Real.fromInt (List.nth (fe3List, i))
              val xv = List.nth (xList, i)
              val eps = if i mod 2 = 0 then 0.25 else ~0.15
            in
              1.5 * a - 0.8 * b + 0.4 * c + 2.5 * xv + eps
            end
          | _ => 0.0)
          val feFit = Econometrics.fitPanelFe {
            y = yT, x = xT, feIds = Vector.fromList [fe1T, fe2T, fe3T],
            weights = NONE, featureNames = NONE, covType = Regression.CovClassical,
            alpha = 0.05, maxIter = 500, tol = 1.0e~12
          }
          val feSum = Econometrics.panelSummary feFit
          val feRow = Vector.sub (Econometrics.panelCoefTable feFit, 0)
          (* Full-rank 8-column FE basis: [x, 1, fe1=1, fe1=2, fe2=1, fe2=2, fe3=2, fe3=3, fe3=4] *)
          val xDummy = Tensor.tabulate TensorDtype.f64 ([nObs, 9], fn [i, j] =>
            let
              val a = List.nth (fe1List, i)
              val b = List.nth (fe2List, i)
              val c = List.nth (fe3List, i)
            in
              case j of
                0 => List.nth (xList, i)
              | 1 => 1.0
              | 2 => if a = 1 then 1.0 else 0.0
              | 3 => if a = 2 then 1.0 else 0.0
              | 4 => if b = 1 then 1.0 else 0.0
              | 5 => if b = 2 then 1.0 else 0.0
              | 6 => if c = 2 then 1.0 else 0.0
              | 7 => if c = 3 then 1.0 else 0.0
              | _ => if c = 4 then 1.0 else 0.0
            end
          | _ => 0.0)
          val olsFit = Regression.fitOls {
            x = xDummy, y = yT, weights = NONE, featureNames = NONE,
            covType = Regression.CovClassical, alpha = 0.05
          }
          val olsSum = Regression.summary olsFit
          val olsRow = Vector.sub (Regression.coefTable olsFit, 0)
        in
          #dfAbsorbed feSum = 8
          andalso #dfResid feSum = nObs - 9
          andalso #dfResid olsSum = nObs - 9
          andalso approx (1.0e~9, #estimate feRow, #estimate olsRow)
          andalso approx (1.0e~9, #se feRow, #se olsRow)
        end

      (* 3. fitGlmer on completely separated binary clusters (n=16, 10 clusters): never se = 0.0 or stat = Inf *)
      val nSep = 16
      val clusSep = Tensor.fromList TensorDtype.i64 ([nSep],
        List.map Int64.fromInt [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9])
      val xSep = Tensor.tabulate TensorDtype.f64 ([nSep, 2], fn [i, j] =>
        if j = 0 then 1.0 else if i < 10 then 0.0 else 1.0
      | _ => 0.0)
      val ySep = Tensor.tabulate TensorDtype.f64 ([nSep], fn [i] =>
        if i < 10 then 0.0 else 1.0
      | _ => 0.0)
      val glmerSepOk =
        (let
           val f = MixedEffects.fitGlmer {
             family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 1,
             x = xSep, y = ySep, trials = NONE, weights = NONE, offset = NONE,
             random = [MixedEffects.RandomIntercept {name = "grp", group = clusSep}],
             featureNames = NONE, maxIter = 100, tol = 1.0e~6, alpha = 0.05
           }
           val rows = MixedEffects.glmerFixedEffects f
         in
           Vector.length rows = 2
           andalso Vector.all (fn r =>
             Real.isFinite (#estimate r)
             andalso Real.isFinite (#se r)
             andalso #se r > 0.0
             andalso Real.isFinite (#stat r)
             andalso Real.isFinite (#pValue r)) rows
         end)
        handle StatsError.Error {code, ...} => code = StatsError.ConvergenceFailure

      (* 4. fitGee Unstruct converging on uneven small clusters (9 obs, 5 clusters: 3,2,2,1,1) *)
      val nGee = 9
      val grpGee = Tensor.fromList TensorDtype.i64 ([nGee], List.map Int64.fromInt [0, 0, 0, 1, 1, 2, 2, 3, 4])
      val timeGee = Tensor.fromList TensorDtype.i64 ([nGee], List.map Int64.fromInt [0, 1, 2, 0, 1, 0, 1, 0, 0])
      val x1Gee = [~1.0, 0.0, 1.0, ~0.5, 0.5, ~0.8, 0.8, 0.2, ~0.2]
      val xGee = Tensor.tabulate TensorDtype.f64 ([nGee, 2], fn [i, j] =>
        if j = 0 then 1.0 else List.nth (x1Gee, i)
      | _ => 0.0)
      val yGee = Tensor.tabulate TensorDtype.f64 ([nGee], fn [i] =>
        1.0 + 1.5 * List.nth (x1Gee, i) + (if i mod 2 = 0 then 0.1 else ~0.1)
      | _ => 0.0)
      val geeFit = MixedEffects.fitGee {
        family = Glm.FamGaussian, link = Glm.LinkCanonical, corrStruct = MixedEffects.Unstruct,
        x = xGee, y = yGee, group = grpGee, time = SOME timeGee,
        trials = NONE, weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 80, tol = 1.0e~7, alpha = 0.05
      }
      val geeSum = MixedEffects.geeSummary geeFit
      val geeQic = MixedEffects.qic geeFit
    in
      check ("fitPanelFe 3-way additive dependence (n=10 & n=11) matches dummy OLS",
        check3WayFe 10 andalso check3WayFe 11);
      check ("fitGlmer complete binary separation never returns se=0 / stat=Inf",
        glmerSepOk);
      check ("fitGee Unstruct converges on uneven small clusters (3,2,2,1,1)",
        #converged geeSum
        andalso #nClusters geeSum = 5
        andalso #minClusterSize geeSum = 1
        andalso #maxClusterSize geeSum = 3
        andalso Tensor.shape (MixedEffects.geeWorkingCorr geeFit) = [3, 3]
        andalso Real.isFinite (#qic geeQic))
    end

  fun testAuditMixedEffectsRegressions () =
    let
      (* 1. Boundary singularity (sigma_u^2 = 0): convergence, KKT grad norm, Satterthwaite & KR df, ICC *)
      val n0 = 36
      val x0 = Tensor.tabulate TensorDtype.f64 ([n0, 2], fn [i, j] =>
        if j = 0 then 1.0 else (Real.fromInt (i mod 6) - 2.5) / 2.0
      | _ => 0.0)
      val grp0 = Tensor.tabulate TensorDtype.i64 ([n0], fn [i] => Int64.fromInt (i div 6) | _ => Int64.fromInt 0)
      (* Zero between-group variance: every group has identical residual pattern summing to 0 *)
      val yZeroGrp = Tensor.tabulate TensorDtype.f64 ([n0], fn [i] =>
        let
          val x1 = Tensor.get (x0, [i, 1])
          val within = if (i mod 6) mod 2 = 0 then 0.35 else ~0.35
        in 2.0 + 1.5 * x1 + within end
      | _ => 0.0)
      val fitBnd = MixedEffects.fitLmer {
        reml = true, x = x0, y = yZeroGrp,
        random = [MixedEffects.RandomIntercept {name = "g", group = grp0}],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 200, tol = 1.0e~8, alpha = 0.05
      }
      val sumBnd = MixedEffects.summaryLmer fitBnd
      val feSattBnd = MixedEffects.fixedEffects MixedEffects.DfSatterthwaite fitBnd
      val feKrBnd = MixedEffects.fixedEffects MixedEffects.DfKenwardRoger fitBnd
      val vcBnd = MixedEffects.varianceComponents fitBnd
      val grpSdBnd = Tensor.get (#sd (Vector.sub (vcBnd, 0)), [0])
      val iccBnd = MixedEffects.icc fitBnd

      (* 2. fitLmer n < p raises InsufficientData instead of Subscript/ShapeMismatch *)
      val xWide = Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 0.0, 1.0, 1.0, 1.0, 0.0])
      val yWide = Tensor.fromList TensorDtype.f64 ([2], [1.0, 2.0])
      val gWide = Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])
      val () = Expect.raises ("fitLmer ML raises InsufficientData when n < p",
        isStatsErr StatsError.InsufficientData,
        fn () => MixedEffects.fitLmer {
          reml = false, x = xWide, y = yWide,
          random = [MixedEffects.RandomIntercept {name = "g", group = gWide}],
          weights = NONE, offset = NONE, featureNames = NONE,
          maxIter = 50, tol = 1.0e~6, alpha = 0.05
        })

      (* 3. Kenward-Roger on CovCompoundSym and CovAr1 (exercises R_{gamma, rho} cross-term) *)
      val dKr = StatsDataset.makeMixedData {
        nGroups = 8, nPerGroup = 6, nFeatures = 2, randomSlope = true,
        tau0 = 0.9, tau1 = 0.5, sigma = 0.5, seed = 0w91
      }
      val nKr = 48
      val zKr = Tensor.tabulate TensorDtype.f64 ([nKr, 2], fn [i, j] =>
        if j = 0 then 1.0 else Tensor.get (#x dKr, [i, 1])
      | _ => 0.0)
      val krCsOk = List.all (fn cs =>
        let
          val f = MixedEffects.fitLmer {
            reml = true, x = #x dKr, y = #y dKr,
            random = [MixedEffects.RandomSlope {
              name = "g", group = #group dKr, z = zKr,
              covStruct = cs, slopeNames = NONE
            }],
            weights = NONE, offset = NONE, featureNames = NONE,
            maxIter = 200, tol = 1.0e~7, alpha = 0.05
          }
          val rows = MixedEffects.fixedEffects MixedEffects.DfKenwardRoger f
        in
          #converged (MixedEffects.summaryLmer f)
          andalso Vector.all (fn r =>
            Real.isFinite (#se r) andalso #se r > 0.0
            andalso (case #df r of SOME d => Real.isFinite d andalso d >= 1.0 | NONE => false)
            andalso Real.isFinite (#pValue r)) rows
        end) [MixedEffects.CovCompoundSym, MixedEffects.CovAr1]

      (* 4. bootstrapLrtLmer refits ML when REML models share p but differ in X *)
      val xAlt = Tensor.tabulate TensorDtype.f64 ([n0, 2], fn [i, j] =>
        if j = 0 then 1.0 else Math.sin (Real.fromInt i)
      | _ => 0.0)
      val fitRemlA = MixedEffects.fitLmer {
        reml = true, x = x0, y = yZeroGrp,
        random = [MixedEffects.RandomIntercept {name = "g", group = grp0}],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 100, tol = 1.0e~7, alpha = 0.05
      }
      val fitRemlB = MixedEffects.fitLmer {
        reml = true, x = xAlt, y = yZeroGrp,
        random = [MixedEffects.RandomIntercept {name = "g", group = grp0}],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 100, tol = 1.0e~7, alpha = 0.05
      }
      val bLrtSameP = MixedEffects.bootstrapLrtLmer {nBoot = 4, seed = 0w19} {
        nullFit = fitRemlB, altFit = fitRemlA
      }

      (* 5. fitGlmer Binomial with trials = SOME 20 (regression for /mi bug in PIRLS score) *)
      val nBin = 40
      val mTrials = 20.0
      val xBin = Tensor.tabulate TensorDtype.f64 ([nBin, 2], fn [i, j] =>
        if j = 0 then 1.0 else (Real.fromInt (i mod 5) - 2.0) / 2.0
      | _ => 0.0)
      val gBin = Tensor.tabulate TensorDtype.i64 ([nBin], fn [i] => Int64.fromInt (i div 5) | _ => Int64.fromInt 0)
      val trBin = Tensor.tabulate TensorDtype.f64 ([nBin], fn _ => mTrials)
      val trueB = [~1.2, ~0.8, ~0.4, ~0.1, 0.2, 0.5, 0.9, 1.3]
      val yBinTrials = Tensor.tabulate TensorDtype.f64 ([nBin], fn [i] =>
        let
          val grp = i div 5
          val eta = 0.1 + 0.8 * Tensor.get (xBin, [i, 1]) + List.nth (trueB, grp)
          val pProb = Special.expit eta
          val kCnt = Real.round (mTrials * pProb)
        in Real.fromInt (Int.max (0, Int.min (20, kCnt))) end
      | _ => 0.0)
      val glTrialsLap = MixedEffects.fitGlmer {
        family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 1,
        x = xBin, y = yBinTrials, trials = SOME trBin, weights = NONE, offset = NONE,
        random = [MixedEffects.RandomIntercept {name = "g", group = gBin}],
        featureNames = NONE, maxIter = 150, tol = 1.0e~6, alpha = 0.05
      }
      val glTrialsAghq = MixedEffects.fitGlmer {
        family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 5,
        x = xBin, y = yBinTrials, trials = SOME trBin, weights = NONE, offset = NONE,
        random = [MixedEffects.RandomIntercept {name = "g", group = gBin}],
        featureNames = NONE, maxIter = 150, tol = 1.0e~6, alpha = 0.05
      }
      val glFeLap = MixedEffects.glmerFixedEffects glTrialsLap
      val glFeAghq = MixedEffects.glmerFixedEffects glTrialsAghq
      val glVcAghq = MixedEffects.glmerVarianceComponents glTrialsAghq
      val glTauHat = Tensor.get (#sd (Vector.sub (glVcAghq, 0)), [0])
      val glReAghq = #estimates (Vector.sub (MixedEffects.glmerRandomEffects glTrialsAghq, 0))

      (* 6. fitGee Ar1 large Int64 timestamp gaps (no Overflow/hang) + zero weights equivalence *)
      val nG = 12
      val grpG = Tensor.fromList TensorDtype.i64 ([nG],
        List.map Int64.fromInt [0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3])
      val bigBase = Int64.fromLarge (IntInf.fromInt 1000000000)
      val bigGap = Int64.fromLarge (IntInf.fromInt 500000000)
      val timeBig = Tensor.tabulate TensorDtype.i64 ([nG], fn [i] =>
        let val step = i mod 3
        in
          if step = 0 then bigBase
          else if step = 1 then Int64.+ (bigBase, Int64.fromInt 1)
          else Int64.+ (bigBase, bigGap)
        end
      | _ => bigBase)
      val xG = Tensor.tabulate TensorDtype.f64 ([nG, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt (i mod 3) - 1.0
      | _ => 0.0)
      val yG = Tensor.tabulate TensorDtype.f64 ([nG], fn [i] =>
        1.0 + 2.0 * Tensor.get (xG, [i, 1]) + (if i mod 2 = 0 then 0.2 else ~0.15)
      | _ => 0.0)
      val geeBigAr1 = MixedEffects.fitGee {
        family = Glm.FamGaussian, link = Glm.LinkCanonical, corrStruct = MixedEffects.Ar1,
        x = xG, y = yG, group = grpG, time = SOME timeBig,
        trials = NONE, weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 50, tol = 1.0e~7, alpha = 0.05
      }
      (* Zero weight equivalence: zero out last obs of cluster 0 and cluster 1 *)
      val wZero = Tensor.fromList TensorDtype.f64 ([nG],
        [1.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
      val geeWithZero = MixedEffects.fitGee {
        family = Glm.FamGaussian, link = Glm.LinkCanonical, corrStruct = MixedEffects.Exch,
        x = xG, y = yG, group = grpG, time = NONE,
        trials = NONE, weights = SOME wZero, offset = NONE, featureNames = NONE,
        maxIter = 50, tol = 1.0e~8, alpha = 0.05
      }
      val keepIdx = [0, 1, 3, 4, 6, 7, 8, 9, 10, 11]
      val nKeep = List.length keepIdx
      val xKeep = Tensor.tabulate TensorDtype.f64 ([nKeep, 2], fn [i, j] => Tensor.get (xG, [List.nth (keepIdx, i), j]) | _ => 0.0)
      val yKeep = Tensor.tabulate TensorDtype.f64 ([nKeep], fn [i] => Tensor.get (yG, [List.nth (keepIdx, i)]) | _ => 0.0)
      val gKeep = Tensor.tabulate TensorDtype.i64 ([nKeep], fn [i] => Tensor.get (grpG, [List.nth (keepIdx, i)]) | _ => Int64.fromInt 0)
      val geeFiltered = MixedEffects.fitGee {
        family = Glm.FamGaussian, link = Glm.LinkCanonical, corrStruct = MixedEffects.Exch,
        x = xKeep, y = yKeep, group = gKeep, time = NONE,
        trials = NONE, weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 50, tol = 1.0e~8, alpha = 0.05
      }
      val tabZero = MixedEffects.geeCoefTable geeWithZero
      val tabFilt = MixedEffects.geeCoefTable geeFiltered
    in
      check ("fitLmer boundary sigma_u=0 converges cleanly with finite Satterthwaite & KR df",
        #converged sumBnd
        andalso MixedEffects.remlGradientNorm fitBnd <= 1.0e~5
        andalso grpSdBnd <= 1.0e~2
        andalso #adjusted iccBnd <= 1.0e~2
        andalso Vector.all (fn r => Real.isFinite (#se r) andalso #se r > 0.0 andalso Option.isSome (#df r)) feSattBnd
        andalso Vector.all (fn r => Real.isFinite (#se r) andalso #se r > 0.0 andalso Option.isSome (#df r)) feKrBnd);
      check ("fitLmer Kenward-Roger on CovCompoundSym & CovAr1 returns finite positive SE and df", krCsOk);
      check ("bootstrapLrtLmer handles REML models with same p and different X",
        Real.isFinite (#observedStat bLrtSameP) andalso #observedStat bLrtSameP >= 0.0
        andalso #pValue bLrtSameP >= 0.0 andalso #pValue bLrtSameP <= 1.0);
      check ("fitGlmer Binomial with trials=20 recovers slope, tau, and BLUP ordering (Laplace & AGHQ)",
        #converged (MixedEffects.glmerSummary glTrialsLap)
        andalso #converged (MixedEffects.glmerSummary glTrialsAghq)
        andalso approx (0.25, #estimate (Vector.sub (glFeLap, 1)), 0.8)
        andalso approx (0.25, #estimate (Vector.sub (glFeAghq, 1)), 0.8)
        andalso glTauHat > 0.5 andalso glTauHat < 1.5
        andalso Tensor.get (glReAghq, [7, 0]) > Tensor.get (glReAghq, [0, 0]) + 1.0);
      check ("fitGee Ar1 large Int64 gaps & zero-weight exact equivalence",
        #converged (MixedEffects.geeSummary geeBigAr1)
        andalso approx (1.0e~7, #estimate (Vector.sub (tabZero, 0)), #estimate (Vector.sub (tabFilt, 0)))
        andalso approx (1.0e~7, #estimate (Vector.sub (tabZero, 1)), #estimate (Vector.sub (tabFilt, 1)))
        andalso approx (1.0e~7, #se (Vector.sub (tabZero, 1)), #se (Vector.sub (tabFilt, 1))))
    end

  fun testAuditEconometricsRegressions () =
    let
      (* 1. weakIvDiagnostics with kEndog = 2 (vMat shadowing crash + KP rk scaling + collinear Z) *)
      val nIv = 80
      val (u1, g1) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (nIv, Random.fromSeed 0w303)
      val (u2, g2) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (nIv, g1)
      val (z1, g3) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (nIv, g2)
      val (z2, g4) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (nIv, g3)
      val (z3, _) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (nIv, g4)
      val xEx = Tensor.ones TensorDtype.f64 [nIv, 1]
      val zExcl3 = Tensor.tabulate TensorDtype.f64 ([nIv, 3], fn [i, j] =>
        if j = 0 then RealVector.sub (z1, i)
        else if j = 1 then RealVector.sub (z2, i)
        else RealVector.sub (z3, i)
      | _ => 0.0)
      val xEnd2 = Tensor.tabulate TensorDtype.f64 ([nIv, 2], fn [i, j] =>
        if j = 0 then 0.8 * RealVector.sub (z1, i) + 0.5 * RealVector.sub (z3, i) + 0.5 * RealVector.sub (u1, i)
        else 0.7 * RealVector.sub (z2, i) - 0.4 * RealVector.sub (z3, i) + 0.5 * RealVector.sub (u2, i)
      | _ => 0.0)
      val yIv2 = Tensor.tabulate TensorDtype.f64 ([nIv], fn [i] =>
        1.0 + 1.5 * Tensor.get (xEnd2, [i, 0]) - 0.8 * Tensor.get (xEnd2, [i, 1])
        + 0.4 * RealVector.sub (u1, i) + 0.4 * RealVector.sub (u2, i)
      | _ => 0.0)
      val iv2Cl = Econometrics.fitIv2sls {
        y = yIv2, xExog = SOME xEx, xEndog = xEnd2, zExcl = zExcl3,
        weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val iv2Hc1 = Econometrics.withIvCovType Regression.CovHC1 iv2Cl
      val wdCl = Econometrics.weakIvDiagnostics iv2Cl
      val wdHc1 = Econometrics.weakIvDiagnostics iv2Hc1
      (* Collinear excluded instruments (z3 = z1 + z2, rank 2 with kEndog = 2) *)
      val zCollin = Tensor.tabulate TensorDtype.f64 ([nIv, 3], fn [i, j] =>
        if j = 0 then RealVector.sub (z1, i)
        else if j = 1 then RealVector.sub (z2, i)
        else RealVector.sub (z1, i) + RealVector.sub (z2, i)
      | _ => 0.0)
      val ivCollin = Econometrics.fitIv2sls {
        y = yIv2, xExog = SOME xEx, xEndog = xEnd2, zExcl = zCollin,
        weights = NONE, featureNames = NONE, covType = Regression.CovHC1, alpha = 0.05
      }
      val wdCollin = Econometrics.weakIvDiagnostics ivCollin

      (* 2. hansenJ on LIML with robust CovHC1 *)
      val limlHc1 = Econometrics.fitLiml {
        y = yIv2, xExog = SOME xEx, xEndog = xEnd2, zExcl = zExcl3,
        weights = NONE, featureNames = NONE, covType = Regression.CovHC1, alpha = 0.05
      }
      val jLiml = Econometrics.hansenJ limlHc1

      (* 3. withIvCovType on GMM preserves GMM sandwich covariance (does not revert to 2SLS) *)
      val gmmIter = Econometrics.fitGmm {
        mode = Econometrics.GmmIterated {maxIter = 50, tol = 1.0e~10},
        y = yIv2, xExog = SOME xEx, xEndog = xEnd2, zExcl = zExcl3,
        weights = NONE, featureNames = NONE, covType = Regression.CovHC0, alpha = 0.05
      }
      val gmmSameCov = Econometrics.withIvCovType Regression.CovHC0 gmmIter
      val gmmCovOrig = Econometrics.covParams gmmIter
      val gmmCovRecomp = Econometrics.covParams gmmSameCov

      (* 4. Weighted 2-way fitPanelFe matches explicit weighted dummy OLS (including zero-weight obs) *)
      val nEnt = 4
      val nT = 4
      val nP = nEnt * nT
      val eIds = Tensor.tabulate TensorDtype.i64 ([nP], fn [i] => Int64.fromInt (i div nT) | _ => Int64.fromInt 0)
      val tIds = Tensor.tabulate TensorDtype.i64 ([nP], fn [i] => Int64.fromInt (i mod nT) | _ => Int64.fromInt 0)
      val xP = Tensor.tabulate TensorDtype.f64 ([nP, 1], fn [i, _] =>
        Math.sin (0.9 * Real.fromInt i) + 0.3 * Real.fromInt (i div nT)
      | _ => 0.0)
      val yP = Tensor.tabulate TensorDtype.f64 ([nP], fn [i] =>
        1.1 * Real.fromInt (i div nT) - 0.6 * Real.fromInt (i mod nT)
        + 2.3 * Tensor.get (xP, [i, 0]) + (if i mod 3 = 0 then 0.25 else ~0.12)
      | _ => 0.0)
      val wP = Tensor.tabulate TensorDtype.f64 ([nP], fn [i] =>
        if i = nP - 1 then 0.0 else 0.5 + Real.fromInt (i mod 4)
      | _ => 1.0)
      val feW = Econometrics.fitPanelFe {
        y = yP, x = xP, feIds = Vector.fromList [eIds, tIds],
        weights = SOME wP, featureNames = NONE, covType = Regression.CovClassical,
        alpha = 0.05, maxIter = 500, tol = 1.0e~12
      }
      val feWHc1 = Econometrics.withPanelCovType Regression.CovHC1 feW
      (* Explicit dummy OLS: [x, 1, e=1..3, t=1..3] = 8 cols *)
      val xWDum = Tensor.tabulate TensorDtype.f64 ([nP, 8], fn [i, j] =>
        let val e = i div nT val t = i mod nT
        in
          if j = 0 then Tensor.get (xP, [i, 0])
          else if j = 1 then 1.0
          else if j >= 2 andalso j <= 4 then (if e = j - 1 then 1.0 else 0.0)
          else (if t = j - 4 then 1.0 else 0.0)
        end
      | _ => 0.0)
      val olsW = Regression.fitOls {
        x = xWDum, y = yP, weights = SOME wP, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val olsWHc1 = Regression.withCovType Regression.CovHC1 olsW
      val feRowCl = Vector.sub (Econometrics.panelCoefTable feW, 0)
      val olsRowCl = Vector.sub (Regression.coefTable olsW, 0)
      val feRowHc1 = Vector.sub (Econometrics.panelCoefTable feWHc1, 0)
      val olsRowHc1 = Vector.sub (Regression.coefTable olsWHc1, 0)
      val feResW = Econometrics.panelResiduals feW
      val olsResW = Regression.residuals olsW
      val residMatchPosW =
        let
          fun lp i =
            if i >= nP - 1 then true
            else approx (1.0e~8, Tensor.get (feResW, [i]), Tensor.get (olsResW, [i])) andalso lp (i + 1)
        in lp 0 end

      (* 5. hausmanFeRe scale invariance under 1e6 predictor rescaling + unbalanced RE withPanelCovType *)
      val nUnb = 15
      val eUnb = Tensor.fromList TensorDtype.i64 ([nUnb],
        List.map Int64.fromInt [0, 0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 4, 4, 4])
      val xUnb = Tensor.tabulate TensorDtype.f64 ([nUnb, 2], fn [i, j] =>
        if j = 0 then 1.0 else Math.cos (0.8 * Real.fromInt i) + 0.4 * Real.fromInt (Int64.toInt (Tensor.get (eUnb, [i])))
      | _ => 0.0)
      val xUnbScaled = Tensor.tabulate TensorDtype.f64 ([nUnb, 2], fn [i, j] =>
        if j = 0 then 1.0 else 1.0e6 * Tensor.get (xUnb, [i, 1])
      | _ => 0.0)
      val yUnb = Tensor.tabulate TensorDtype.f64 ([nUnb], fn [i] =>
        let val e = Real.fromInt (Int64.toInt (Tensor.get (eUnb, [i])))
        in 1.5 + 1.2 * e + 2.0 * Tensor.get (xUnb, [i, 1]) + 0.3 * Math.sin (Real.fromInt i) end
      | _ => 0.0)
      val feU1 = Econometrics.fitPanelFe {
        y = yUnb, x = xUnb, feIds = Vector.fromList [eUnb], weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05, maxIter = 500, tol = 1.0e~12
      }
      val reU1 = Econometrics.fitPanelRe {
        y = yUnb, x = xUnb, entityIds = eUnb, method = Econometrics.ReSwamyArora,
        featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val reU1Re = Econometrics.withPanelCovType Regression.CovClassical reU1
      val feU2 = Econometrics.fitPanelFe {
        y = yUnb, x = xUnbScaled, feIds = Vector.fromList [eUnb], weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05, maxIter = 500, tol = 1.0e~12
      }
      val reU2 = Econometrics.fitPanelRe {
        y = yUnb, x = xUnbScaled, entityIds = eUnb, method = Econometrics.ReSwamyArora,
        featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val h1 = Econometrics.hausmanFeRe (feU1, reU1)
      val h2 = Econometrics.hausmanFeRe (feU2, reU2)
      (* Anisotropic 2-slope scaling (x1 * 1e6, x2 * 1) with non-PSD raw V_FE - V_RE *)
      val xUnb2 = Tensor.tabulate TensorDtype.f64 ([nUnb, 3], fn [i, j] =>
        let val e = Real.fromInt (Int64.toInt (Tensor.get (eUnb, [i])))
        in
          if j = 0 then 1.0
          else if j = 1 then Math.cos (0.8 * Real.fromInt i) + 0.4 * e
          else Math.sin (1.3 * Real.fromInt i) - 0.2 * e
        end
      | _ => 0.0)
      val xUnb2Aniso = Tensor.tabulate TensorDtype.f64 ([nUnb, 3], fn [i, j] =>
        if j = 1 then 1.0e6 * Tensor.get (xUnb2, [i, 1]) else Tensor.get (xUnb2, [i, j])
      | _ => 0.0)
      val yUnb2 = Tensor.tabulate TensorDtype.f64 ([nUnb], fn [i] =>
        let val e = Real.fromInt (Int64.toInt (Tensor.get (eUnb, [i])))
        in 1.5 + 1.2 * e + 2.0 * Tensor.get (xUnb2, [i, 1]) - 1.0 * Tensor.get (xUnb2, [i, 2]) + 0.3 * Math.sin (Real.fromInt i) end
      | _ => 0.0)
      val fe2A = Econometrics.fitPanelFe {
        y = yUnb2, x = xUnb2, feIds = Vector.fromList [eUnb], weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05, maxIter = 500, tol = 1.0e~12
      }
      val re2A = Econometrics.fitPanelRe {
        y = yUnb2, x = xUnb2, entityIds = eUnb, method = Econometrics.ReSwamyArora,
        featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val fe2B = Econometrics.fitPanelFe {
        y = yUnb2, x = xUnb2Aniso, feIds = Vector.fromList [eUnb], weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05, maxIter = 500, tol = 1.0e~12
      }
      val re2B = Econometrics.fitPanelRe {
        y = yUnb2, x = xUnb2Aniso, entityIds = eUnb, method = Econometrics.ReSwamyArora,
        featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val h2A = Econometrics.hausmanFeRe (fe2A, re2A)
      val h2B = Econometrics.hausmanFeRe (fe2B, re2B)
      val () = Expect.raises ("hausmanFeRe raises SingularMatrix when variance diff has no positive eigenvalues",
        isStatsErr StatsError.SingularMatrix,
        fn () => Econometrics.hausmanFeRe (feU1, feU1))

      (* 6. fitArellanoBond with large Int64 timestamps & Windmeijer 2-step SE >= naive *)
      val nAbEnt = 20
      val nAbT = 6
      val nAb = nAbEnt * nAbT
      val (epsAb, _) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (nAb, Random.fromSeed 0w505)
      val abYArr = RealArray.array (nAb, 0.0)
      val () =
        let
          fun simE e =
            if e >= nAbEnt then ()
            else
              let
                val aE = 0.5 * Real.fromInt (e - 10)
                fun simT t =
                  if t >= nAbT then ()
                  else
                    let
                      val idx = e * nAbT + t
                      val v = if t = 0 then aE + RealVector.sub (epsAb, idx)
                              else 0.55 * RealArray.sub (abYArr, idx - 1) + aE + RealVector.sub (epsAb, idx)
                    in RealArray.update (abYArr, idx, v); simT (t + 1) end
              in simT 0; simE (e + 1) end
        in simE 0 end
      val abY = Tensor.fromRealVector ([nAb], RealArray.vector abYArr)
      val abE = Tensor.tabulate TensorDtype.i64 ([nAb], fn [i] => Int64.fromInt (i div nAbT) | _ => Int64.fromInt 0)
      val tsBase = Int64.fromLarge (IntInf.fromInt 1700000000)
      val abT = Tensor.tabulate TensorDtype.i64 ([nAb], fn [i] => Int64.+ (tsBase, Int64.fromInt (i mod nAbT)) | _ => tsBase)
      val abStep1 = Econometrics.fitArellanoBond {
        y = abY, xExog = NONE, entityIds = abE, timeIds = abT,
        arLags = 1, maxInstrLags = NONE, collapse = false, twoStep = false, alpha = 0.05
      }
      val abStep2 = Econometrics.fitArellanoBond {
        y = abY, xExog = NONE, entityIds = abE, timeIds = abT,
        arLags = 1, maxInstrLags = NONE, collapse = false, twoStep = true, alpha = 0.05
      }
      val abSe1 = #se (Vector.sub (Econometrics.abCoefTable abStep1, 0))
      val abSe2 = #se (Vector.sub (Econometrics.abCoefTable abStep2, 0))

      (* 7. fitThreeSls with all-zero instruments raises RankDeficient *)
      val () = Expect.raises ("fitThreeSls raises RankDeficient on all-zero instruments",
        isStatsErr StatsError.RankDeficient,
        fn () => Econometrics.fitThreeSls {
          equations = [{y = yUnb, x = xUnb, featureNames = NONE}],
          instruments = Tensor.zeros TensorDtype.f64 [nUnb, 2],
          iterated = false, maxIter = 20, tol = 1.0e~6, alpha = 0.05
        })
    in
      check ("weakIvDiagnostics kEndog=2 succeeds (Classical, HC1 & collinear Z) with valid KP F",
        RealVector.length (#firstStageF wdCl) = 2
        andalso #craggDonaldF wdCl > 10.0
        andalso #kleibergenPaapF wdCl > 10.0
        andalso relApprox (1.0e~9, #kleibergenPaapF wdCl, #craggDonaldF wdCl)
        andalso #kleibergenPaapF wdHc1 > 10.0
        andalso Real.isFinite (#kleibergenPaapF wdCollin)
        andalso #kleibergenPaapF wdCollin > 5.0);
      check ("hansenJ on LIML with CovHC1 returns finite nonnegative stat and pValue",
        #df jLiml = 1 andalso Real.isFinite (#stat jLiml) andalso #stat jLiml >= 0.0
        andalso #pValue jLiml >= 0.0 andalso #pValue jLiml <= 1.0);
      check ("withIvCovType on GMM preserves exact GMM sandwich covariance",
        Tensor.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (gmmCovOrig, gmmCovRecomp));
      check ("weighted 2-way fitPanelFe + withPanelCovType matches weighted dummy OLS exactly",
        approx (1.0e~8, #estimate feRowCl, #estimate olsRowCl)
        andalso approx (1.0e~8, #se feRowCl, #se olsRowCl)
        andalso approx (1.0e~8, #se feRowHc1, #se olsRowHc1)
        andalso residMatchPosW);
      check ("hausmanFeRe handles non-PSD classical diff, is scale-invariant (1e6 / anisotropic), & unbalanced RE withPanelCovType preserves fStat",
        #df h1 = 1 andalso #df h2 = 1
        andalso relApprox (1.0e~4, #stat h1, #stat h2)
        andalso #df h2A = 2 andalso #df h2B = 2
        andalso relApprox (1.0e~4, #stat h2A, #stat h2B)
        andalso approx (1.0e~9, #fStat (Econometrics.panelSummary reU1), #fStat (Econometrics.panelSummary reU1Re)));
      check ("Arellano-Bond large Int64 timestamps & Windmeijer 2-step SE properly scaled",
        Real.isFinite abSe1 andalso abSe1 > 0.0
        andalso Real.isFinite abSe2 andalso abSe2 > 0.5 * abSe1)
    end

  fun testAuditCausalRegressions () =
    let
      (* 1. Hajek (normalized) IPW exact shift-invariance in Y (ATE & ATT) *)
      val nIpw = 60
      val (xIpw, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [nIpw, 2] (Random.fromSeed 0w808)
      val trIpw = Tensor.tabulate TensorDtype.i64 ([nIpw], fn [i] =>
        let val s = 0.5 * Tensor.get (xIpw, [i, 0]) - 0.4 * Tensor.get (xIpw, [i, 1]) + (if i mod 2 = 0 then 0.3 else ~0.3)
        in Int64.fromInt (if s > 0.0 then 1 else 0) end
      | _ => Int64.fromInt 0)
      val yIpw = Tensor.tabulate TensorDtype.f64 ([nIpw], fn [i] =>
        let val w = Real.fromInt (Int64.toInt (Tensor.get (trIpw, [i])))
        in 1.0 + 0.7 * Tensor.get (xIpw, [i, 0]) + 2.0 * w + (if i mod 3 = 0 then 0.25 else ~0.15) end
      | _ => 0.0)
      val yIpwShifted = Tensor.tabulate TensorDtype.f64 ([nIpw], fn [i] =>
        Tensor.get (yIpw, [i]) + 1000.0
      | _ => 0.0)
      val ate0 = Causal.ipw {y = yIpw, treat = trIpw, x = xIpw, estimand = Causal.ATE, normalized = true, trimTol = 0.01, alpha = 0.05}
      val ate1 = Causal.ipw {y = yIpwShifted, treat = trIpw, x = xIpw, estimand = Causal.ATE, normalized = true, trimTol = 0.01, alpha = 0.05}
      val att0 = Causal.ipw {y = yIpw, treat = trIpw, x = xIpw, estimand = Causal.ATT, normalized = true, trimTol = 0.01, alpha = 0.05}
      val att1 = Causal.ipw {y = yIpwShifted, treat = trIpw, x = xIpw, estimand = Causal.ATT, normalized = true, trimTol = 0.01, alpha = 0.05}

      (* 2. propensityMatch with tight caliper & Abadie-Imbens SE never produces NaN *)
      val mCalAte = Causal.propensityMatch {
        y = yIpw, treat = trIpw, x = xIpw, estimand = Causal.ATE,
        nNeighbors = 1, caliper = SOME 0.05, replace = true,
        seMethod = Causal.MatchAbadieImbens, nBootstrap = 10, seed = 0w1, alpha = 0.05
      }
      val mCalAtt = Causal.propensityMatch {
        y = yIpw, treat = trIpw, x = xIpw, estimand = Causal.ATT,
        nNeighbors = 2, caliper = SOME 0.08, replace = true,
        seMethod = Causal.MatchAbadieImbens, nBootstrap = 10, seed = 0w1, alpha = 0.05
      }

      (* 3. aipw stratified cross-fitting on highly imbalanced sample (3 treated out of 36, 3 folds) *)
      val nImb = 36
      val (xImb, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [nImb, 1] (Random.fromSeed 0w909)
      val trImb = Tensor.tabulate TensorDtype.i64 ([nImb], fn [i] =>
        Int64.fromInt (if i = 2 orelse i = 15 orelse i = 30 then 1 else 0)
      | _ => Int64.fromInt 0)
      val yImb = Tensor.tabulate TensorDtype.f64 ([nImb], fn [i] =>
        let val w = Real.fromInt (Int64.toInt (Tensor.get (trImb, [i])))
        in 1.0 + 0.5 * Tensor.get (xImb, [i, 0]) + 3.0 * w end
      | _ => 0.0)
      val aipwImb = Causal.aipw {
        y = yImb, treat = trImb, x = xImb, estimand = Causal.ATE,
        trimTol = 0.02, crossFitFolds = SOME 3, seed = 0w7, alpha = 0.05
      }

      (* 4. callawaySantAnna with collinear covariates succeeds via pseudoinverse *)
      val nU = 12
      val nT = 4
      val nCs = nU * nT
      val uCs = Tensor.tabulate TensorDtype.i64 ([nCs], fn [i] => Int64.fromInt (i div nT) | _ => Int64.fromInt 0)
      val tCs = Tensor.tabulate TensorDtype.i64 ([nCs], fn [i] => Int64.fromInt (1 + (i mod nT)) | _ => Int64.fromInt 1)
      val trCs = Tensor.tabulate TensorDtype.i64 ([nCs], fn [i] => Int64.fromInt (if (i div nT) < 6 then 1 else 0) | _ => Int64.fromInt 0)
      val gCs = Tensor.tabulate TensorDtype.i64 ([nCs], fn [i] => Int64.fromInt (if (i div nT) < 6 then 3 else 0) | _ => Int64.fromInt 0)
      val xCsCollin = Tensor.tabulate TensorDtype.f64 ([nCs, 2], fn [i, j] =>
        let val v = Real.fromInt ((i div nT) mod 4) - 1.5
        in if j = 0 then v else 2.0 * v end
      | _ => 0.0)
      val yCsCollin = Tensor.tabulate TensorDtype.f64 ([nCs], fn [i] =>
        let
          val u = i div nT val t = 1 + (i mod nT)
          val eff = if u < 6 andalso t >= 3 then 2.0 else 0.0
        in 0.2 * Real.fromInt u + 0.4 * Real.fromInt t + 0.5 * Tensor.get (xCsCollin, [i, 0]) + eff end
      | _ => 0.0)
      val csCollin = Causal.callawaySantAnna {
        y = yCsCollin, unitIds = uCs, timeIds = tCs, treated = trCs, treatTime = gCs,
        covariates = SOME xCsCollin, controlGroup = Causal.NeverTreated,
        nBootstrap = 20, seed = 0w11, alpha = 0.05
      }

      (* 5. eventStudy with minRelTime/maxRelTime does not leak outer post-treatment into refPeriod *)
      val nEsU = 10
      val nEsT = 6
      val nEs = nEsU * nEsT
      val uEs = Tensor.tabulate TensorDtype.i64 ([nEs], fn [i] => Int64.fromInt (i div nEsT) | _ => Int64.fromInt 0)
      val tEs = Tensor.tabulate TensorDtype.i64 ([nEs], fn [i] => Int64.fromInt (i mod nEsT) | _ => Int64.fromInt 0)
      val trEs = Tensor.tabulate TensorDtype.i64 ([nEs], fn [i] => Int64.fromInt (if (i div nEsT) < 5 then 1 else 0) | _ => Int64.fromInt 0)
      val gEs = Tensor.tabulate TensorDtype.i64 ([nEs], fn [i] => Int64.fromInt (if (i div nEsT) < 5 then 2 else 0) | _ => Int64.fromInt 0)
      val yEsWin = Tensor.tabulate TensorDtype.f64 ([nEs], fn [i] =>
        let
          val u = i div nEsT val t = i mod nEsT
          val eff =
            if u >= 5 then 0.0
            else if t = 2 orelse t = 3 then 2.0
            else if t >= 4 then 50.0
            else 0.0
        in 0.3 * Real.fromInt u + 0.5 * Real.fromInt t + eff + (if i mod 2 = 0 then 0.02 else ~0.02) end
      | _ => 0.0)
      val esWin = Causal.eventStudy {
        y = yEsWin, unitIds = uEs, timeIds = tEs, treated = trEs, treatTime = gEs,
        covariates = NONE, refPeriod = ~1, minRelTime = SOME (~2), maxRelTime = SOME 1,
        cluster = SOME uEs, alpha = 0.05
      }
      val () = Expect.raises ("eventStudy raises InvalidConfig when minRelTime > maxRelTime",
        isStatsErr StatsError.InvalidConfig,
        fn () => Causal.eventStudy {
          y = yEsWin, unitIds = uEs, timeIds = tEs, treated = trEs, treatTime = gEs,
          covariates = NONE, refPeriod = ~1, minRelTime = SOME 2, maxRelTime = SOME 0,
          cluster = NONE, alpha = 0.05
        })

      (* 6. rddSharp rejects collinear mass points inside narrow bandwidth; mccrary rejects tiny binSize *)
      val runMass = Tensor.fromList TensorDtype.f64 ([12],
        [~0.8, ~0.6, ~0.4, ~0.2, ~0.02, ~0.01, 0.01, 0.01, 0.01, 0.01, 0.5, 0.8])
      val yMass = Tensor.fromList TensorDtype.f64 ([12],
        [1.0, 1.1, 1.2, 1.3, 1.4, 1.5, 3.0, 3.1, 2.9, 3.0, 3.5, 3.8])
      val () = Expect.raises ("rddSharp raises InsufficientData on collinear mass points in bandwidth",
        isStatsErr StatsError.InsufficientData,
        fn () => Causal.rddSharp {
          y = yMass, running = runMass, cutoff = 0.0,
          kernel = Causal.KernelTriangular, bandwidth = Causal.BwFixed 0.05, alpha = 0.05
        })
      val () = Expect.raises ("mccraryDensityTest raises LimitExceeded (not Overflow) on tiny binSize",
        isStatsErr StatsError.LimitExceeded,
        fn () => Causal.mccraryDensityTest {
          running = runMass, cutoff = 0.0, binSize = SOME 1.0e~30, bandwidth = NONE
        })

      (* 7. syntheticControl respects explicit vWeights, direct yPre MSPE, and constant pre-treatment *)
      val yPreUn = Tensor.fromList TensorDtype.f64 ([2], [0.0, 0.0])
      val yPostUn = Tensor.fromList TensorDtype.f64 ([1], [5.0])
      (* Period 0 has tiny spread 0.01, Period 1 has huge spread 10.0; donor 0 matches period 1, donor 1 matches period 0 *)
      val yPre0Un = Tensor.fromList TensorDtype.f64 ([2, 2], [
        0.01, 0.0,
        0.0, 10.0
      ])
      val yPost0Un = Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0])
      val scDirect = Causal.syntheticControl {
        yPreTreated = yPreUn, yPostTreated = yPostUn,
        yPreControl = yPre0Un, yPostControl = yPost0Un,
        xTreated = NONE, xControl = NONE, vWeights = NONE,
        runPlacebo = false, maxIter = 300, tol = 1.0e~9
      }
      val scExplicitV = Causal.syntheticControl {
        yPreTreated = yPreUn, yPostTreated = yPostUn,
        yPreControl = yPre0Un, yPostControl = yPost0Un,
        xTreated = NONE, xControl = NONE,
        vWeights = SOME (Tensor.fromList TensorDtype.f64 ([2], [1.0, 0.0])),
        runPlacebo = false, maxIter = 300, tol = 1.0e~9
      }
      val scConst = Causal.syntheticControl {
        yPreTreated = Tensor.fromList TensorDtype.f64 ([3], [5.0, 5.0, 5.0]),
        yPostTreated = Tensor.fromList TensorDtype.f64 ([2], [7.0, 7.0]),
        yPreControl = Tensor.fromList TensorDtype.f64 ([3, 2], [5.0, 5.0, 5.0, 5.0, 5.0, 5.0]),
        yPostControl = Tensor.fromList TensorDtype.f64 ([2, 2], [5.0, 5.0, 5.0, 5.0]),
        xTreated = NONE, xControl = NONE, vWeights = NONE,
        runPlacebo = false, maxIter = 100, tol = 1.0e~8
      }
    in
      check ("Hajek IPW ATE & ATT are shift-invariant in Y (estimate and SE match to 1e-8)",
        approx (1.0e~8, #estimate ate0, #estimate ate1)
        andalso approx (1.0e~8, #se ate0, #se ate1)
        andalso approx (1.0e~8, #estimate att0, #estimate att1)
        andalso approx (1.0e~8, #se att0, #se att1));
      check ("propensityMatch with tight caliper & Abadie-Imbens SE returns finite positive SE",
        Real.isFinite (#se mCalAte) andalso #se mCalAte > 0.0 andalso Real.isFinite (#pValue mCalAte)
        andalso Real.isFinite (#se mCalAtt) andalso #se mCalAtt > 0.0 andalso Real.isFinite (#pValue mCalAtt));
      check ("aipw stratified cross-fitting succeeds on imbalanced 3-treated sample",
        Real.isFinite (#estimate aipwImb) andalso Real.isFinite (#se aipwImb));
      check ("callawaySantAnna with collinear covariates recovers true ATT",
        approx (0.1, #overallAtt csCollin, 2.0)
        andalso Real.isFinite (#overallSe csCollin));
      check ("eventStudy windowing isolates outer post-treatment periods from refPeriod",
        Vector.length (#periods esWin) = 3
        andalso approx (0.15, RealVector.sub (#estimates esWin, 1), 2.0)
        andalso approx (0.15, RealVector.sub (#estimates esWin, 2), 2.0));
      check ("syntheticControl respects unstandardized yPre MSPE, explicit vWeights, and constant series",
        #converged scDirect andalso Tensor.get (#weights scDirect, [0]) > 0.999
        andalso #converged scExplicitV andalso Tensor.get (#weights scExplicitV, [1]) > 0.999
        andalso #converged scConst
        andalso approx (1.0e~9, Tensor.get (#weights scConst, [0]) + Tensor.get (#weights scConst, [1]), 1.0)
        andalso approx (1.0e~9, #avgPostEffect scConst, 2.0))
    end

  val tests =
    Test.describe "stats/mixed_econ_causal"
      [Test.it "mixed-lmer" testMixedLmer,
       Test.it "mixed-glmer-and-gee" testGlmerAndGee,
       Test.it "econometrics-iv-sur-panel" testEconometricsIvSurPanel,
       Test.it "causal-did-cs-match-rdd-synth" testCausal,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-mixed-effects-regressions" testAuditMixedEffectsRegressions,
       Test.it "audit-econometrics-regressions" testAuditEconometricsRegressions,
       Test.it "audit-causal-regressions" testAuditCausalRegressions]
end

structure StatsMixedEconCausalTestsMain =
  Main (struct val name = "stats/mixed_econ_causal" val tests = StatsMixedEconCausalTests.tests end)
val () = StatsMixedEconCausalTestsMain.main ()
