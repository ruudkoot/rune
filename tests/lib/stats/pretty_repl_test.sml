(* libraries: test/unit collections random pretty tensor math/float stats/core autograd stats *)
(* Unit tests for StatsPretty (formatters and stargazer in ASCII, Markdown,
   LaTeX, and HTML) and StatsRepl (options and Compiler.pretty printers). *)
structure StatsPrettyReplTests =
struct
  val check = Expect.that

  fun containsSub (needle : string) (haystack : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size haystack
      fun lp i =
        if i + nLen > hLen then false
        else if String.substring (haystack, i, nLen) = needle then true
        else lp (i + 1)
    in
      if nLen = 0 then true else lp 0
    end

  fun prettyContains (needle : string) (p : Compiler.pretty) : bool =
    let
      fun walk (Compiler.PrettyString s) = containsSub needle s
        | walk (Compiler.PrettyStringWithWidth (s, _)) = containsSub needle s
        | walk (Compiler.PrettyBlock (_, _, _, children)) = List.exists walk children
        | walk (Compiler.PrettyBreak _) = false
        | walk Compiler.PrettyLineBreak = false
    in
      walk p
    end

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun testFormattersAndStargazer () =
    let
      val opts = StatsPretty.defaultOptions
      val noStarsOpts = {precision = 3, maxWidth = 80, showStars = false, showCi = false}

      (* Small representative models *)
      val tRes = HypothesisTest.tTestOneSample {
        mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided
      } (Vector.fromList [1.0, 2.0, 3.0, 4.0])

      val n = 20
      val x = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt i / 10.0
      | _ => 0.0)
      val y = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 2.0 * Tensor.get (x, [i, 1]) + (if i mod 2 = 0 then 0.1 else ~0.1)
      | _ => 0.0)
      val yPos = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        Real.fromInt (1 + i div 4)
      | _ => 1.0)
      val x1d = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => Real.fromInt i / 19.0 | _ => 0.0)
      val grp = Tensor.tabulate TensorDtype.i64 ([n], fn [i] => Int64.fromInt (i div 5) | _ => Int64.fromInt 0)

      val olsFit = Regression.fitOls {
        x = x, y = y, weights = NONE, featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        covType = Regression.CovClassical, alpha = 0.05
      }
      val robFit = Regression.fitRobustM {norm = Regression.NormHuber 1.345, maxIter = 50, tol = 1.0e~7}
        {x = x, y = y, featureNames = NONE}
      val qFit = Regression.fitQuantile {
        tau = 0.5, seMethod = "nid", bootstrapReps = 10, seed = 0w1, alpha = 0.05
      } {x = x, y = y, featureNames = NONE}
      val glmFit = Glm.fit {
        family = Glm.FamPoisson, link = Glm.LinkCanonical, x = x, y = yPos,
        trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        covType = Regression.CovClassical, maxIter = 60, tol = 1.0e~8, alpha = 0.05
      }
      val gamFit = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical, y = y,
        xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(x1)", x = x1d, k = 5}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 50, tol = 1.0e~6, alpha = 0.05
      }
      val lmerFit = MixedEffects.fitLmer {
        reml = true, x = x, y = y,
        random = [MixedEffects.RandomIntercept {name = "grp", group = grp}],
        weights = NONE, offset = NONE, featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        maxIter = 100, tol = 1.0e~7, alpha = 0.05
      }
      val ivFit = Econometrics.fitIv2sls {
        y = y, xExog = SOME (Tensor.ones TensorDtype.f64 [n, 1]),
        xEndog = Tensor.slice (x, [Tensor.All, Tensor.Range {start = SOME 1, stop = SOME 2, step = NONE}]),
        zExcl = Tensor.slice (x, [Tensor.All, Tensor.Range {start = SOME 1, stop = SOME 2, step = NONE}]),
        weights = NONE, featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        covType = Regression.CovClassical, alpha = 0.05
      }
      val panFit = Econometrics.fitPanelFe {
        y = y, x = Tensor.slice (x, [Tensor.All, Tensor.Range {start = SOME 1, stop = SOME 2, step = NONE}]),
        feIds = Vector.fromList [grp], weights = NONE,
        featureNames = SOME (Vector.fromList ["x1"]),
        covType = Regression.CovClassical, alpha = 0.05, maxIter = 100, tol = 1.0e~8
      }
      val timeS = Tensor.tabulate TensorDtype.f64 ([n], fn [i] => Real.fromInt (i + 1) | _ => 1.0)
      val evS = Tensor.tabulate TensorDtype.i64 ([n], fn [i] => Int64.fromInt (if i mod 4 = 0 then 0 else 1) | _ => Int64.fromInt 1)
      val kmFit = Survival.kaplanMeier {time = timeS, event = evS, entry = NONE, weights = NONE, confLevel = 0.95}
      val coxFit = Survival.fitCoxPh {
        time = timeS, event = evS,
        x = Tensor.slice (x, [Tensor.All, Tensor.Range {start = SOME 1, stop = SOME 2, step = NONE}]),
        startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE,
        robust = false, tieMethod = Survival.TieEfron, ridge = 0.0,
        featureNames = SOME (Vector.fromList ["x1"]), alpha = 0.05, maxIter = 60, tol = 1.0e~8
      }

      val arimaDs = StatsDataset.makeArimaSeries {
        n = 40, ar = Vector.fromList [0.5], ma = Vector.fromList [],
        d = 0, sigma = 0.5, mean = 0.0, seed = 0w5
      }
      val arimaFit = TimeSeries.fitArima {order = {p = 1, d = 0, q = 0}, trend = true} (#y arimaDs)
      val varDs = StatsDataset.makeVarSeries {n = 40, nVars = 2, lags = 1, seed = 0w6}
      val varFit = TimeSeries.fitVar {
        lags = SOME 1, maxLag = 2, ic = "aic", trend = TimeSeries.TrendConst, exog = NONE
      } (#y varDs)
      val garchDs = StatsDataset.makeGarchSeries {
        n = 80, omega = 0.05, alpha = Vector.fromList [0.1], beta = Vector.fromList [0.8],
        mu = 0.0, seed = 0w7
      }
      val garchFit = TimeSeries.fitGarch {
        model = TimeSeries.Garch, dist = TimeSeries.InnovNormal, p = 1, q = 1,
        meanOrder = 0, includeMean = true
      } (#y garchDs)

      val mB = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0),
            sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
          } (p "mu"),
        pointwiseLogLik = SOME (fn p =>
          Tensor.fromList TensorDtype.f64 ([2], [
            Dist.logPdf (Dist.Normal {mu = Tensor.item (p "mu"), sigma = 1.0}) 0.2,
            Dist.logPdf (Dist.Normal {mu = Tensor.item (p "mu"), sigma = 1.0}) ~0.2
          ])),
        generated = NONE
      }
      val idata = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 40, nDraws = 40, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 6, initStepSize = NONE,
        massMatrix = Mcmc.MassIdentity, seed = 0w9
      } mB
      val mSum = McmcDiag.summarize {hdiProb = 0.9} idata
      val loo = McmcDiag.psisLoo idata

      (* Stargazer across all 4 formats *)
      val models = [
        ("OLS", StatsPretty.StargazerOls olsFit),
        ("Poisson", StatsPretty.StargazerGlm glmFit),
        ("GAM", StatsPretty.StargazerGam gamFit),
        ("LMM", StatsPretty.StargazerLmer lmerFit),
        ("2SLS", StatsPretty.StargazerIv ivFit),
        ("FE", StatsPretty.StargazerPanel panFit),
        ("Cox", StatsPretty.StargazerCox coxFit)
      ]
      val sgAscii = StatsPretty.stargazer StatsPretty.FormatAscii models
      val sgMd = StatsPretty.stargazer StatsPretty.FormatMarkdown models
      val sgLatex = StatsPretty.stargazer StatsPretty.FormatLatex models
      val sgHtml = StatsPretty.stargazerWith noStarsOpts StatsPretty.FormatHtml models
    in
      check ("Renderers non-empty & informative",
        String.size (StatsPretty.renderTest opts tRes) > 10
        andalso String.size (StatsPretty.renderOls opts olsFit) > 20
        andalso String.size (StatsPretty.renderRobust opts robFit) > 20
        andalso String.size (StatsPretty.renderQuantile opts qFit) > 20
        andalso String.size (StatsPretty.renderGlm opts glmFit) > 20
        andalso String.size (StatsPretty.renderGam opts gamFit) > 20
        andalso String.size (StatsPretty.renderLmer opts lmerFit) > 20
        andalso String.size (StatsPretty.renderIv opts ivFit) > 20
        andalso String.size (StatsPretty.renderPanel opts panFit) > 20
        andalso String.size (StatsPretty.renderKm opts kmFit) > 20
        andalso String.size (StatsPretty.renderCox opts coxFit) > 20
        andalso String.size (StatsPretty.renderArima opts arimaFit) > 20
        andalso String.size (StatsPretty.renderVar opts varFit) > 20
        andalso String.size (StatsPretty.renderGarch opts garchFit) > 20
        andalso String.size (StatsPretty.renderInferenceData opts idata) > 20
        andalso String.size (StatsPretty.renderMcmcSummary opts mSum) > 20
        andalso String.size (StatsPretty.renderLoo opts loo) > 20);
      check ("Stargazer ASCII format",
        containsSub "OLS" sgAscii andalso containsSub "x1" sgAscii);
      check ("Stargazer Markdown format",
        containsSub "|" sgMd andalso containsSub "---" sgMd andalso containsSub "Poisson" sgMd);
      check ("Stargazer LaTeX format",
        containsSub "\\begin{tabular}" sgLatex andalso containsSub "\\end{tabular}" sgLatex);
      check ("Stargazer HTML format",
        containsSub "<table" sgHtml andalso containsSub "</table>" sgHtml andalso containsSub "Cox" sgHtml);
      Expect.raises ("stargazer rejects empty model list",
        isStatsErr StatsError.EmptyData,
        fn () => StatsPretty.stargazer StatsPretty.FormatAscii []);
      Expect.raises ("stargazer rejects empty model name",
        isStatsErr StatsError.InvalidInput,
        fn () => StatsPretty.stargazer StatsPretty.FormatAscii [("", StatsPretty.StargazerOls olsFit)])
    end

  fun testGate2Regressions () =
    let
      val opts = StatsPretty.defaultOptions

      (* 1. Causal doc* and render* checks across all 8 Causal formatters *)
      val didR : Causal.did2x2_result = {
        att = 3.0, se = 0.5, stat = 6.0, pValue = 0.001, ciLo = 2.02, ciHi = 3.98,
        n = 40, nTreatedPre = 10, nTreatedPost = 10, nControlPre = 10, nControlPost = 10
      }
      val esR : Causal.event_study_result = {
        periods = Vector.fromList [~2, 0, 1],
        estimates = RealVector.fromList [0.05, 1.5, 2.5],
        ses = RealVector.fromList [0.2, 0.3, 0.35],
        ciLo = RealVector.fromList [~0.35, 0.9, 1.8],
        ciHi = RealVector.fromList [0.45, 2.1, 3.2],
        pValues = RealVector.fromList [0.8, 0.001, 0.0001],
        preTrendTest = {stat = 0.1, df = 1, pValue = 0.75},
        refPeriod = ~1,
        n = 48
      }
      val csR : Causal.cs_result = {
        attGt = Vector.fromList [{
          group = Int64.fromInt 3, time = Int64.fromInt 3,
          att = 2.5, se = 0.4, ciLo = 1.7, ciHi = 3.3,
          uniformBandLo = 1.5, uniformBandHi = 3.5, pValue = 0.001
        }],
        overallAtt = 2.5, overallSe = 0.4, overallCiLo = 1.7, overallCiHi = 3.3,
        overallPValue = 0.001,
        dynamicAtt = Vector.fromList [{
          relTime = 0, att = 2.5, se = 0.4, ciLo = 1.7, ciHi = 3.3,
          uniformBandLo = 1.5, uniformBandHi = 3.5
        }],
        uniformCritVal = 2.1,
        nUnits = 12
      }
      val teR : Causal.treatment_effect = {
        estimand = Causal.ATE, estimate = 2.0, se = 0.3, stat = 6.67, pValue = 0.0001,
        ciLo = 1.4, ciHi = 2.6, n = 50, nTreated = 25, nControl = 25
      }
      val mR : Causal.match_result = {
        estimand = Causal.ATT, estimate = 1.8, se = 0.4, stat = 4.5, pValue = 0.0005,
        ciLo = 1.0, ciHi = 2.6, nMatched = 24, nUnmatched = 2,
        propensityScores = Tensor.fromRealVector ([4], RealVector.fromList [0.2, 0.4, 0.6, 0.8])
      }
      val rddR : Causal.rdd_result = {
        estimate = 2.5, se = 0.4, stat = 6.25, pValue = 0.0001, ciLo = 1.7, ciHi = 3.3,
        bcEstimate = 2.6, robustSe = 0.45, robustStat = 5.78, robustPValue = 0.0002,
        robustCiLo = 1.7, robustCiHi = 3.5,
        bandwidth = 0.5, biasBandwidth = 0.8, nLeft = 30, nRight = 30, nEffLeft = 18, nEffRight = 18
      }
      val mcR : Causal.mccrary_result = {
        theta = 0.05, se = 0.2, zStat = 0.25, pValue = 0.80,
        binSize = 0.1, bandwidth = 0.5, nLeft = 30, nRight = 30
      }
      val wVec = Tensor.fromList TensorDtype.f64 ([2], [0.4, 0.6])
      val vVec = Tensor.fromList TensorDtype.f64 ([1], [1.0])
      val synthR : Causal.synth_result = {
        weights = wVec, vWeights = vVec,
        preTreated = vVec, preSynth = vVec, postTreated = vVec, postSynth = vVec, effects = vVec,
        avgPostEffect = 4.0, preRmspe = 0.01, postRmspe = 4.0, rmspeRatio = 400.0,
        placeboPValue = SOME 0.1, periodPValues = NONE, converged = true
      }

      val dDid = StatsPretty.render 100 (StatsPretty.docDiD opts didR)
      val rDid = StatsPretty.renderDiD opts didR
      val dEs = StatsPretty.render 100 (StatsPretty.docEventStudy opts esR)
      val rEs = StatsPretty.renderEventStudy opts esR
      val dCs = StatsPretty.render 100 (StatsPretty.docCallawaySantAnna opts csR)
      val rCs = StatsPretty.renderCallawaySantAnna opts csR
      val dTe = StatsPretty.render 100 (StatsPretty.docTreatmentEffect opts teR)
      val rTe = StatsPretty.renderTreatmentEffect opts teR
      val dM = StatsPretty.render 100 (StatsPretty.docMatch opts mR)
      val rM = StatsPretty.renderMatch opts mR
      val dRdd = StatsPretty.render 100 (StatsPretty.docRdd opts rddR)
      val rRdd = StatsPretty.renderRdd opts rddR
      val dMc = StatsPretty.render 100 (StatsPretty.docMccrary opts mcR)
      val rMc = StatsPretty.renderMccrary opts mcR
      val dSy = StatsPretty.render 100 (StatsPretty.docSynth opts synthR)
      val rSy = StatsPretty.renderSynth opts synthR

      (* 2. LaTeX escaping in stargazer: <, >, _, & *)
      val n = 12
      val xEsc = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt i / 6.0
      | _ => 0.0)
      val yEsc = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 2.0 * Tensor.get (xEsc, [i, 1]) + (if i mod 2 = 0 then 0.05 else ~0.05)
      | _ => 0.0)
      val olsEsc = Regression.fitOls {
        x = xEsc, y = yEsc, weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "a<b_1&c>d"]),
        covType = Regression.CovClassical, alpha = 0.05
      }
      val sgLatexEsc = StatsPretty.stargazer StatsPretty.FormatLatex [
        ("M<1>_&>2", StatsPretty.StargazerOls olsEsc)
      ]
    in
      check ("Causal doc* & render* produce matching informative output",
        dDid = rDid andalso containsSub "3.0000" rDid
        andalso dEs = rEs andalso containsSub "Event Study" rEs
        andalso dCs = rCs andalso containsSub "Callaway-Sant'Anna" rCs
        andalso dTe = rTe andalso containsSub "2.0000" rTe
        andalso dM = rM andalso containsSub "1.8000" rM
        andalso dRdd = rRdd andalso containsSub "Conventional" rRdd
        andalso dMc = rMc andalso containsSub "McCrary" rMc
        andalso dSy = rSy andalso containsSub "4.0000" rSy);
      check ("stargazer FormatLatex escapes <, >, _, & cleanly",
        containsSub "M\\textless{}1\\textgreater{}\\_\\&\\textgreater{}2" sgLatexEsc
        andalso containsSub "a\\textless{}b\\_1\\&c\\textgreater{}d" sgLatexEsc)
    end

  fun testAuditRegressions () =
    let
      val opts = StatsPretty.defaultOptions
      val nanVal = 0.0 / 0.0
      val tinyPRes : HypothesisTest.test_result = {
        method = "Test\027[31m\nInjected\tTitle",
        statistic = Real.negInf,
        df = SOME Real.posInf,
        pValue = 1.23e~10,
        ci = SOME (nanVal, ~1.5),
        estimate = SOME (~2.5e~6),
        nullValue = 0.0,
        alternative = HypothesisTest.TwoSided
      }
      val renderedTest = StatsPretty.renderTest opts tinyPRes
      val negInfPRes : HypothesisTest.test_result = {
        method = "NegInfP",
        statistic = 0.0,
        df = NONE,
        pValue = Real.negInf,
        ci = NONE,
        estimate = NONE,
        nullValue = 0.0,
        alternative = HypothesisTest.TwoSided
      }
      val renderedNegInfP = StatsPretty.renderTest opts negInfPRes

      val n = 12
      val xEsc = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt i / 6.0
      | _ => 0.0)
      val yEsc = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 2.0 * Tensor.get (xEsc, [i, 1]) + (if i mod 2 = 0 then 0.05 else ~0.05)
      | _ => 0.0)
      val olsDirty = Regression.fitOls {
        x = xEsc, y = yEsc, weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "a|b'c\027[1m\nx"]),
        covType = Regression.CovClassical, alpha = 0.05
      }
      val dirtyModels = [("M|1's\027[2J\n", StatsPretty.StargazerOls olsDirty)]
      val sgAscii = StatsPretty.stargazer StatsPretty.FormatAscii dirtyModels
      val sgMd = StatsPretty.stargazer StatsPretty.FormatMarkdown dirtyModels
      val sgLatex = StatsPretty.stargazer StatsPretty.FormatLatex dirtyModels
      val sgHtml = StatsPretty.stargazer StatsPretty.FormatHtml dirtyModels

      val mDirty = BayesModel.build {
        params = [{name = "mu\027[31m\nctrl", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0),
            sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
          } (p "mu\027[31m\nctrl"),
        pointwiseLogLik = NONE, generated = NONE
      }
      val pBayesDirty = StatsRepl.prettyBayesModel 4 () mDirty
      val renderedExtremeWidth = StatsPretty.render 999999 (StatsPretty.docTest opts tinyPRes)
      val renderedTinyWidth = StatsPretty.render 0 (StatsPretty.docTest opts tinyPRes)
    in
      check ("fmtPVal uses ASCII minus (no tilde) & formats nan/inf/-inf cleanly",
        containsSub "1.23E-10" renderedTest
        andalso not (containsSub "~" renderedTest)
        andalso containsSub "-inf" renderedTest
        andalso containsSub "inf" renderedTest
        andalso containsSub "nan" renderedTest
        andalso containsSub "-inf" renderedNegInfP);
      check ("Control chars (ESC/newline/tab) sanitized across renderTest, stargazer, & StatsRepl",
        not (containsSub "\027" renderedTest)
        andalso containsSub "Test[31m Injected Title" renderedTest
        andalso not (containsSub "\027" sgAscii)
        andalso not (containsSub "\027" sgMd)
        andalso not (containsSub "\027" sgLatex)
        andalso not (containsSub "\027" sgHtml)
        andalso not (prettyContains "\027" pBayesDirty)
        andalso prettyContains "mu[31m ctrl" pBayesDirty);
      check ("Markdown escapes '|' and HTML escapes single quote",
        containsSub "M\\|1's" sgMd
        andalso containsSub "a\\|b'c" sgMd
        andalso containsSub "M|1&#39;s" sgHtml
        andalso containsSub "a|b&#39;c" sgHtml);
      check ("Width clamping handles 0 and 999999 cleanly",
        String.size renderedExtremeWidth > 10
        andalso String.size renderedTinyWidth > 10)
    end

  fun testStatsRepl () =
    let
      val n = 16
      val x = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then 1.0 else Real.fromInt i / 8.0
      | _ => 0.0)
      val y = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 1.5 * Tensor.get (x, [i, 1]) + (if i mod 2 = 0 then 0.05 else ~0.05)
      | _ => 0.0)
      val olsFit = Regression.fitOls {
        x = x, y = y, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val mB = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0),
            sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
          } (p "mu"),
        pointwiseLogLik = NONE, generated = NONE
      }
      val saved = StatsRepl.getPrintOptions ()
      val custom = {precision = 2, maxWidth = 72, showStars = false, showCi = false}
      val () = StatsRepl.setPrintOptions custom
      val () = StatsRepl.installPrinters ()
    in
      check ("setPrintOptions / getPrintOptions",
        #precision (StatsRepl.getPrintOptions ()) = 2
        andalso #maxWidth (StatsRepl.getPrintOptions ()) = 72);
      check ("prettyOls depth 0 truncation",
        prettyContains "..." (StatsRepl.prettyOls 0 () olsFit));
      check ("prettyOls depth 4",
        prettyContains "OLS" (StatsRepl.prettyOls 4 () olsFit));
      check ("prettyBayesModel depth 4",
        prettyContains "BayesModel" (StatsRepl.prettyBayesModel 4 () mB));
      StatsRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "stats/pretty_repl"
      [Test.it "formatters-and-stargazer" testFormattersAndStargazer,
       Test.it "stats-repl-options-and-printers" testStatsRepl,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-regressions" testAuditRegressions]
end

structure StatsPrettyReplTestsMain =
  Main (struct val name = "stats/pretty_repl" val tests = StatsPrettyReplTests.tests end)
val () = StatsPrettyReplTestsMain.main ()
