(* libraries: test/unit collections random pretty tensor math/float math/stats autograd stats *)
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
       Test.it "stats-repl-options-and-printers" testStatsRepl]
end

structure StatsPrettyReplTestsMain =
  Main (struct val name = "stats/pretty_repl" val tests = StatsPrettyReplTests.tests end)
val () = StatsPrettyReplTestsMain.main ()
