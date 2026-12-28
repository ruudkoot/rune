(* libraries: test/unit collections random tensor math/float stats/core autograd stats *)
(* Unit tests for BayesModel, Mcmc (all 7 samplers), McmcDiag (Vehtari R-hat,
   Bulk/Tail-ESS, EBFMI, HDI, Geweke, HW, PSIS-LOO, WAIC, looCompare, Bridge
   Sampling, Bayes Factor, SBC), and Bayesian (all 6 conjugates, MAP, Laplace, ADVI). *)
structure StatsMcmcBayesianTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun testBayesModelAndAll7Samplers () =
    let
      (* Conjugate Normal-Normal: mu ~ N(0, 1), y_i | mu ~ N(mu, 1), y = [1.0, 2.0, 3.0] *)
      (* Exact posterior: mean = 6/4 = 1.5, var = 1/4 = 0.25, sd = 0.5 *)
      val yObs = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0])
      val sc0 = Autograd.const (Tensor.scalar TensorDtype.f64 0.0)
      val sc1 = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
      val modelNorm = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          let
            val mu = p "mu"
            val lpPrior = LogProb.normal {mu = sc0, sigma = sc1} mu
            val lpLik = LogProb.normal {mu = mu, sigma = sc1} (Autograd.const yObs)
          in
            Autograd.add (lpPrior, lpLik)
          end,
        pointwiseLogLik = SOME (fn p =>
          let val muVal = Tensor.item (p "mu")
          in
            Tensor.tabulate TensorDtype.f64 ([3], fn [i] =>
              Dist.logPdf (Dist.Normal {mu = muVal, sigma = 1.0}) (Tensor.get (yObs, [i]))
            | _ => 0.0)
          end),
        generated = SOME (fn (p, g) =>
          let
            val muVal = Tensor.item (p "mu")
            val (yRep, g') = Dist.sampleN (Dist.Normal {mu = muVal, sigma = 1.0}) (3, g)
          in
            ([("yRep", Tensor.fromRealVector ([3], yRep))], g')
          end)
      }

      (* Analytic model *)
      val modelAnalytic = BayesModel.buildAnalytic {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbAndGrad = fn u =>
          let
            val m = Tensor.get (u, [0])
            val lp = ~0.5 * m * m - 0.5 * (1.0 - m) * (1.0 - m) - 0.5 * (2.0 - m) * (2.0 - m) - 0.5 * (3.0 - m) * (3.0 - m)
            val gr = ~4.0 * m + 6.0
          in
            (lp, Tensor.fromList TensorDtype.f64 ([1], [gr]))
          end,
        pointwiseLogLik = SOME (fn p =>
          let val muVal = Tensor.item (p "mu")
          in
            Tensor.tabulate TensorDtype.f64 ([3], fn [i] =>
              Dist.logPdf (Dist.Normal {mu = muVal, sigma = 1.0}) (Tensor.get (yObs, [i]))
            | _ => 0.0)
          end)
      }

      val uTest = Tensor.fromList TensorDtype.f64 ([1], [1.5])
      val (lpEval, grEval) = BayesModel.evalUnconstrained modelNorm uTest
      val conList = BayesModel.constrain modelNorm uTest
      val uBack = BayesModel.unconstrain modelNorm conList
      val pwOpt = BayesModel.evalPointwiseLogLik modelNorm uTest
      val genOpt = BayesModel.evalGenerated modelNorm (uTest, Random.fromSeed 0w1)

      (* bayesGlm & bayesLmer *)
      val glmDs = StatsDataset.makeGlmData {family = "gaussian", nSamples = 20, nFeatures = 2, seed = 0w11}
      val mGlm = BayesModel.bayesGlm {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        x = #x glmDs, y = #y glmDs, priorScale = 2.5, featureNames = NONE
      }
      val mixDs = StatsDataset.makeMixedData {
        nGroups = 4, nPerGroup = 5, nFeatures = 2, randomSlope = false,
        tau0 = 0.8, tau1 = 0.0, sigma = 0.5, seed = 0w13
      }
      val mLmer = BayesModel.bayesLmer {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        x = #x mixDs, y = #y mixDs,
        random = [MixedEffects.RandomIntercept {name = "grp", group = #group mixDs}],
        priorScale = 2.5, featureNames = NONE
      }

      (* All 7 samplers on Normal-Normal *)
      val defNuts = Mcmc.defaultNutsConfig
      val idNuts = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 100, nDraws = 150, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE,
        massMatrix = Mcmc.MassDiagonal, seed = 0w42
      } modelNorm
      val idHmc = Mcmc.sampleHmc {
        nChains = 2, nWarmup = 60, nDraws = 120, stepSize = 0.25,
        nLeapfrog = 5, massMatrix = Mcmc.MassIdentity, seed = 0w43
      } modelNorm
      val idAmh = Mcmc.sampleAdaptiveMh {
        nChains = 2, nWarmup = 150, nDraws = 250, thin = 1, initScale = 0.5, seed = 0w44
      } modelNorm
      val idGibbs = Mcmc.sampleGibbs {
        nChains = 2, nWarmup = 80, nDraws = 150, thin = 1,
        blocks = [("mu", fn (_, g) =>
          let val (z, g') = Dist.sample (Dist.Normal {mu = 1.5, sigma = 0.5}) g
          in (Tensor.fromList TensorDtype.f64 ([1], [z]), g') end)],
        init = Tensor.zeros TensorDtype.f64 [1],
        seed = 0w45
      }
      val idSlice = Mcmc.sampleSlice {
        nChains = 2, nWarmup = 60, nDraws = 120, width = 1.0, maxSteps = 20, seed = 0w46
      } modelNorm
      val idEns = Mcmc.sampleEnsemble {
        nWalkers = 8, nWarmup = 50, nDraws = 80, stretchA = 2.0, seed = 0w47
      } modelNorm
      val smcRes = Mcmc.sampleSmc {
        nParticles = 80, nMhSteps = 4, essFraction = 0.7, seed = 0w48
      } {
        priorSample = fn g =>
          let val (z, g') = Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g
          in (Tensor.fromList TensorDtype.f64 ([1], [z]), g') end,
        priorLogProb = fn u => Dist.logPdf (Dist.Normal {mu = 0.0, sigma = 1.0}) (Tensor.get (u, [0])),
        logLik = fn u =>
          let val m = Tensor.get (u, [0])
          in
            Dist.logPdf (Dist.Normal {mu = m, sigma = 1.0}) 1.0
            + Dist.logPdf (Dist.Normal {mu = m, sigma = 1.0}) 2.0
            + Dist.logPdf (Dist.Normal {mu = m, sigma = 1.0}) 3.0
          end,
        paramSpecs = [{name = "mu", bijector = Bijector.identity 1}]
      }

      fun meanOfIdata (id : Mcmc.inference_data) : real =
        let
          val (_, t) = hd (#posterior id)
        in
          Tensor.item (Tensor.mean {axes = NONE, keepdims = false} t)
        end

      (* Eight Schools non-centered NUTS *)
      val es = StatsDataset.eightSchools ()
      val esY = Autograd.const (#y es)
      val esSig = Autograd.const (#sigma es)
      val sc5 = Autograd.const (Tensor.scalar TensorDtype.f64 5.0)
      val mEightSchools = BayesModel.build {
        params = [
          {name = "mu", bijector = Bijector.identity 1},
          {name = "tau", bijector = Bijector.exp 1},
          {name = "eta", bijector = Bijector.identity 8}
        ],
        logProbVar = fn p =>
          let
            val mu = p "mu"
            val tau = p "tau"
            val eta = p "eta"
            val lpMu = LogProb.normal {mu = sc0, sigma = sc5} mu
            val lpTau = LogProb.halfCauchy {scale = sc5} tau
            val lpEta = LogProb.normal {mu = sc0, sigma = sc1} eta
            val theta = Autograd.add (mu, Autograd.mul (tau, eta))
            val lpY = LogProb.normal {mu = theta, sigma = esSig} esY
          in
            Autograd.add (Autograd.add (lpMu, lpTau), Autograd.add (lpEta, lpY))
          end,
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val esIdata = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 120, nDraws = 150, thin = 1,
        targetAccept = 0.85, maxTreeDepth = 10, initStepSize = NONE,
        massMatrix = Mcmc.MassDense, seed = 0w88
      } mEightSchools
      val esSum = McmcDiag.summarize {hdiProb = 0.94} esIdata
    in
      check ("BayesModel build, buildAnalytic, bayesGlm, bayesLmer",
        #nChains defNuts = 4
        andalso BayesModel.unconstrainedDim modelNorm = 1
        andalso BayesModel.unconstrainedDim modelAnalytic = 1
        andalso BayesModel.unconstrainedDim mGlm >= 2
        andalso BayesModel.unconstrainedDim mLmer >= 5
        andalso Real.isFinite lpEval
        andalso approx (1.0e~12, Tensor.get (grEval, [0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (uBack, [0]), 1.5)
        andalso Option.isSome pwOpt
        andalso Option.isSome genOpt);
      check ("All 7 samplers recover Normal-Normal mean ~ 1.5",
        approx (0.2, meanOfIdata idNuts, 1.5)
        andalso approx (0.2, meanOfIdata idHmc, 1.5)
        andalso approx (0.25, meanOfIdata idAmh, 1.5)
        andalso approx (0.2, meanOfIdata idGibbs, 1.5)
        andalso approx (0.2, meanOfIdata idSlice, 1.5)
        andalso approx (0.25, meanOfIdata idEns, 1.5)
        andalso approx (0.25, meanOfIdata (#idata smcRes), 1.5)
        andalso Real.isFinite (#logMarginalLik smcRes));
      check ("Eight Schools non-centered NUTS convergence",
        Vector.length esSum = 10
        andalso #rHat (Vector.sub (esSum, 0)) < 1.15
        andalso #essBulk (Vector.sub (esSum, 0)) > 20.0)
    end

  fun testMcmcDiagAndSbc () =
    let
      val yObs = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0])
      val sc0 = Autograd.const (Tensor.scalar TensorDtype.f64 0.0)
      val sc1 = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
      fun makeModel (priorSd : real) = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          Autograd.add (
            LogProb.normal {mu = sc0, sigma = Autograd.const (Tensor.scalar TensorDtype.f64 priorSd)} (p "mu"),
            LogProb.normal {mu = p "mu", sigma = sc1} (Autograd.const yObs)),
        pointwiseLogLik = SOME (fn p =>
          let val muVal = Tensor.item (p "mu")
          in
            Tensor.tabulate TensorDtype.f64 ([3], fn [i] =>
              Dist.logPdf (Dist.Normal {mu = muVal, sigma = 1.0}) (Tensor.get (yObs, [i]))
            | _ => 0.0)
          end),
        generated = NONE
      }
      val m1 = makeModel 1.0
      val m2 = makeModel 2.0
      val id1 = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 80, nDraws = 120, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE,
        massMatrix = Mcmc.MassIdentity, seed = 0w101
      } m1
      val id2 = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 80, nDraws = 120, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE,
        massMatrix = Mcmc.MassIdentity, seed = 0w102
      } m2

      val sumRows = McmcDiag.summarize {hdiProb = 0.9} id1
      val (_, muPost) = hd (#posterior id1)
      val rHatVal = McmcDiag.rHat muPost
      val essB = McmcDiag.essBulk muPost
      val essT = McmcDiag.essTail muPost
      val ebfmiVec = McmcDiag.ebfmi id1
      val flatMu = Tensor.reshape (muPost, [240])
      val hdiPair = McmcDiag.hdi {prob = 0.9} flatMu
      val chain0 = Tensor.reshape (Tensor.slice (muPost, [Tensor.Idx 0, Tensor.All]), [120])
      val gewZ = McmcDiag.geweke {firstFrac = 0.1, lastFrac = 0.5} chain0
      val hw = McmcDiag.heidelbergerWelch chain0

      val loo1 = McmcDiag.psisLoo id1
      val loo2 = McmcDiag.psisLoo id2
      val waic1 = McmcDiag.waic id1
      val cmp = McmcDiag.looCompare [("m1", loo1), ("m2", loo2)]
      val br1 = McmcDiag.bridgeSampling {seed = 0w7} (m1, id1)
      val br2 = McmcDiag.bridgeSampling {seed = 0w8} (m2, id2)
      val bf = McmcDiag.bayesFactor {logMl1 = #logMarginalLik br1, logMl2 = #logMarginalLik br2}

      (* SBC uniformity on conjugate Normal-Normal: mu ~ N(0, 1), y_i ~ N(mu, 1), n=4 *)
      val sbcRes = McmcDiag.sbc {nSims = 30, nRanks = 10, seed = 0w2026} {
        priorSample = fn g =>
          let val (z, g') = Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g
          in (Tensor.fromList TensorDtype.f64 ([1], [z]), g') end,
        simData = fn (th, g) =>
          let
            val muVal = Tensor.get (th, [0])
            val (ys, g') = Dist.sampleN (Dist.Normal {mu = muVal, sigma = 1.0}) (4, g)
          in
            (ys, g')
          end,
        fitPosterior = fn (ys, g) =>
          let
            val sumY = RealVector.foldl (op +) 0.0 ys
            val postMean = sumY / 5.0
            val postSd = 1.0 / Math.sqrt 5.0
            val (draws, _) = Dist.sampleN (Dist.Normal {mu = postMean, sigma = postSd}) (39, g)
          in
            Tensor.fromRealVector ([39, 1], draws)
          end
      }
    in
      check ("McmcDiag summarize, rHat, essBulk, essTail, ebfmi, hdi, geweke, hw",
        Vector.length sumRows = 1
        andalso rHatVal < 1.05
        andalso essB > 50.0 andalso essT > 50.0
        andalso Vector.length ebfmiVec = 2
        andalso #1 hdiPair < #2 hdiPair
        andalso Real.isFinite gewZ
        andalso #passed hw);
      check ("PSIS-LOO, WAIC, looCompare, Bridge Sampling, Bayes Factor",
        Real.isFinite (#elpdLoo loo1)
        andalso Real.isFinite (#elpdWaic waic1)
        andalso Vector.length cmp = 2
        andalso Real.isFinite (#logMarginalLik br1)
        andalso bf > 0.0);
      check ("SBC uniformity pValue > 0.01",
        Tensor.shape (#ranks sbcRes) = [30]
        andalso #pValue sbcRes > 0.01)
    end

  fun testBayesianConjugatesMapLaplaceAdvi () =
    let
      (* All 6 analytic conjugates *)
      val bb = Bayesian.betaBinomial {priorAlpha = 2.0, priorBeta = 2.0, successes = 3, trials = 5}
      val gp = Bayesian.gammaPoisson {priorShape = 2.0, priorRate = 1.0, sumY = 8.0, n = 4}
      val y1d = Tensor.fromList TensorDtype.f64 ([2], [1.0, 3.0])
      val nkv = Bayesian.normalKnownVar {priorMu = 0.0, priorVar = 1.0, obsVar = 2.0, y = y1d}
      val nig = Bayesian.normalInvGamma {mu0 = 0.0, kappa0 = 1.0, alpha0 = 2.0, beta0 = 1.0, y = y1d}
      val niw = Bayesian.normalInvWishart {
        mu0 = Tensor.zeros TensorDtype.f64 [2],
        kappa0 = 1.0, nu0 = 4.0,
        psi0 = Tensor.identity TensorDtype.f64 2,
        yMat = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 0.0, 2.0, 1.0, 0.0, 2.0])
      }
      val dm = Bayesian.dirichletMultinomial {
        alpha = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]),
        counts = Tensor.fromList TensorDtype.f64 ([3], [4.0, 3.0, 3.0])
      }

      (* MAP, Laplace, ADVI (MeanField & FullRank) on 2-D correlated Gaussian *)
      val m2d = BayesModel.build {
        params = [{name = "theta", bijector = Bijector.identity 2}],
        logProbVar = fn p =>
          let
            val mean2 = Autograd.const (Tensor.fromList TensorDtype.f64 ([2], [1.5, ~1.0]))
            val chol2 = Autograd.const (Tensor.fromList TensorDtype.f64 ([2, 2], [0.8, 0.0, 0.3, 0.6]))
          in
            LogProb.mvNormalCholesky {mean = mean2, chol = chol2} (p "theta")
          end,
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val mapRes = Bayesian.fitMap Bayesian.defaultMapConfig m2d
      val lapRes = Bayesian.laplaceApprox {
        mapConfig = Bayesian.defaultMapConfig, nDraws = 100, seed = 0w42
      } m2d
      val adviMf = Bayesian.fitAdvi {
        kind = Bayesian.AdviMeanField, init = NONE, nDraws = 300,
        maxIter = 800, mcSamples = 8, learningRate = 0.05, tol = 1.0e~4, seed = 0w11
      } m2d
      val adviFr = Bayesian.fitAdvi {
        kind = Bayesian.AdviFullRank, init = NONE, nDraws = 300,
        maxIter = 800, mcSamples = 8, learningRate = 0.05, tol = 1.0e~4, seed = 0w12
      } m2d
    in
      check ("All 6 analytic conjugates (exact posterior params & oracle logMarginalLik)",
        approx (1.0e~12, #alpha bb, 5.0)
        andalso approx (1.0e~12, #shape gp, 10.0)
        andalso approx (1.0e~12, #mu nkv, 1.0)
        andalso approx (1.0e~12, #kappa nig, 3.0)
        andalso approx (1.0e~12, #nu niw, 7.0)
        andalso approx (1.0e~12, Tensor.get (#alpha dm, [0]), 5.0)
        andalso approx (1.0e~11, #logMarginalLik bb, ~1.5404450409471488)
        andalso approx (1.0e~11, #logMarginalLik gp, ~2.8067996580456605)
        andalso approx (1.0e~11, #logMarginalLik nkv, ~4.3775978372492634)
        andalso approx (1.0e~11, #logMarginalLik nig, ~5.3059544431612622)
        andalso approx (1.0e~11, #logMarginalLik niw, ~12.0422816517792324)
        andalso approx (1.0e~11, #logMarginalLik dm, ~4.3184876138693955));
      check ("fitMap & laplaceApprox",
        #converged mapRes
        andalso approx (1.0e~5, Tensor.get (#mode mapRes, [0]), 1.5)
        andalso approx (1.0e~5, Tensor.get (#mode mapRes, [1]), ~1.0)
        andalso approx (1.0e~5, Tensor.get (#cov lapRes, [0, 0]), 0.64));
      check ("fitAdvi MeanField & FullRank with paretoK <= 0.7",
        approx (0.2, Tensor.get (#mean adviMf, [0]), 1.5)
        andalso approx (0.2, Tensor.get (#mean adviFr, [0]), 1.5)
        andalso approx (0.2, Tensor.get (#mean adviFr, [1]), ~1.0)
        andalso #paretoK adviFr <= 0.7
        andalso #paretoKPassed adviFr)
    end

  fun testGate2Regressions () =
    let
      (* 1. Constant non-exact-binary chains: heidelbergerWelch, geweke, summarize *)
      val constVals = [3.14159265359, 100000.1, 100000000.3]
      val constOk = List.all (fn c =>
        let
          val chain = Tensor.tabulate TensorDtype.f64 ([30], fn _ => c)
          val hw = McmcDiag.heidelbergerWelch chain
          val gw = McmcDiag.geweke {firstFrac = 0.1, lastFrac = 0.5} chain
          val postT = Tensor.tabulate TensorDtype.f64 ([2, 30], fn _ => c)
          val idataConst : Mcmc.inference_data = {
            nChains = 2, nDraws = 30,
            posterior = [("c", postT)],
            logLikelihood = NONE,
            posteriorPredictive = [],
            sampleStats = NONE
          }
          val sumRows = McmcDiag.summarize {hdiProb = 0.9} idataConst
          val row0 = Vector.sub (sumRows, 0)
        in
          #passed hw
          andalso Real.== (#pValue hw, 1.0)
          andalso #halfwidthPassed hw
          andalso Real.== (gw, 0.0)
          andalso approx (1.0e~6, #mean row0, c)
          andalso Real.== (#sd row0, 0.0)
          andalso Real.== (#mcseMean row0, 0.0)
        end) constVals

      (* 2. sampleEnsemble rejecting nWalkers > #maxChains lim (65 > 64) pre-allocation *)
      val mNorm = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0),
            sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
          } (p "mu"),
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val () = Expect.raises ("sampleEnsemble rejects nWalkers=65 > maxChains with LimitExceeded",
        isStatsErr StatsError.LimitExceeded,
        fn () => Mcmc.sampleEnsemble {
          nWalkers = 65, nWarmup = 5, nDraws = 5, stretchA = 2.0, seed = 0w1
        } mNorm)

      (* 3. fitAdvi clean StatsError translation on non-finite diagnostic boundary evaluation *)
      val mBoundary = BayesModel.buildAnalytic {
        params = [{name = "u", bijector = Bijector.identity 1}],
        logProbAndGrad = fn u =>
          let
            val x = Tensor.get (u, [0])
          in
            if Real.abs x >= 0.6 then
              (0.0 / 0.0, Tensor.fromList TensorDtype.f64 ([1], [0.0]))
            else
              (~0.5 * x * x, Tensor.fromList TensorDtype.f64 ([1], [~x]))
          end,
        pointwiseLogLik = NONE
      }
      val () = Expect.raises ("fitAdvi translates non-finite diagnostic boundary evaluation to StatsError.NonFiniteInput",
        isStatsErr StatsError.NonFiniteInput,
        fn () => Bayesian.fitAdvi {
          kind = Bayesian.AdviMeanField,
          init = SOME (Tensor.fromList TensorDtype.f64 ([1], [0.0])),
          nDraws = 10, maxIter = 3, mcSamples = 8,
          learningRate = 0.01, tol = 1.0e~4, seed = 0w1
        } mBoundary)
    in
      check ("McmcDiag HW, geweke, summarize on constant non-exact-binary chains (len=30)", constOk)
    end

  fun testAuditRegressions () =
    let
      (* 1. BayesModel extreme cloglog, NegBin/ZINB overflow-free, ZIP near-zero y *)
      val xClog = Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, ~6.0])
      val yClog = Tensor.fromList TensorDtype.f64 ([2], [0.0, 1.0])
      val mClog = BayesModel.bayesGlm {
        family = Glm.FamBinomial, link = Glm.LinkCloglog,
        x = xClog, y = yClog, priorScale = 10.0, featureNames = NONE
      }
      val uClog = Tensor.fromList TensorDtype.f64 ([1], [5.0])
      val (lpClog, gClog) = BayesModel.evalUnconstrained mClog uClog
      val pwClog = Option.valOf (BayesModel.evalPointwiseLogLik mClog uClog)

      val xNb = Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, 1.0])
      val yNb = Tensor.fromList TensorDtype.f64 ([2], [0.0, 3.0])
      val mZinb = BayesModel.bayesGlm {
        family = Glm.FamZeroInflatedNegBin, link = Glm.LinkLog,
        x = xNb, y = yNb, priorScale = 10.0, featureNames = NONE
      }
      val uZinb = Tensor.fromList TensorDtype.f64 ([3], [800.0, 0.0, 0.0])
      val (lpZinb, gZinb) = BayesModel.evalUnconstrained mZinb uZinb
      val pwZinb = Option.valOf (BayesModel.evalPointwiseLogLik mZinb uZinb)

      val yZipExact = Tensor.fromList TensorDtype.f64 ([2], [0.0, 2.0])
      val yZipTiny = Tensor.fromList TensorDtype.f64 ([2], [1.0e~14, 2.0])
      val mZip1 = BayesModel.bayesGlm {
        family = Glm.FamZeroInflatedPoisson, link = Glm.LinkLog,
        x = xNb, y = yZipExact, priorScale = 5.0, featureNames = NONE
      }
      val mZip2 = BayesModel.bayesGlm {
        family = Glm.FamZeroInflatedPoisson, link = Glm.LinkLog,
        x = xNb, y = yZipTiny, priorScale = 5.0, featureNames = NONE
      }
      val uZip = Tensor.fromList TensorDtype.f64 ([2], [0.5, ~0.2])
      val (lpZip1, _) = BayesModel.evalUnconstrained mZip1 uZip
      val (lpZip2, _) = BayesModel.evalUnconstrained mZip2 uZip

      (* 2. NUTS & HMC on small-scale 2D correlated Gaussian (tests mass-matrix + step-size reset & Stan 2.20 U-turn) *)
      val mSmallScale = BayesModel.build {
        params = [{name = "theta", bijector = Bijector.identity 2}],
        logProbVar = fn p =>
          let
            val mu = Autograd.const (Tensor.fromList TensorDtype.f64 ([2], [0.2, ~0.15]))
            val chol = Autograd.const (Tensor.fromList TensorDtype.f64 ([2, 2], [0.01, 0.0, 0.006, 0.008]))
          in
            LogProb.mvNormalCholesky {mean = mu, chol = chol} (p "theta")
          end,
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val idSmallNuts = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 150, nDraws = 150, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 10, initStepSize = NONE,
        massMatrix = Mcmc.MassDense, seed = 0w77
      } mSmallScale
      val sumSmallNuts = McmcDiag.summarize {hdiProb = 0.9} idSmallNuts
      val idSmallHmc = Mcmc.sampleHmc {
        nChains = 2, nWarmup = 120, nDraws = 120, stepSize = 0.003,
        nLeapfrog = 5, massMatrix = Mcmc.MassDiagonal, seed = 0w78
      } mSmallScale
      val sumSmallHmc = McmcDiag.summarize {hdiProb = 0.9} idSmallHmc

      (* 3. Ensemble sampler with large stretchA does not overflow *)
      val mUnit1d = BayesModel.build {
        params = [{name = "x", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0),
            sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
          } (p "x"),
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val idHugeA = Mcmc.sampleEnsemble {
        nWalkers = 4, nWarmup = 5, nDraws = 10, stretchA = 1.0e200, seed = 0w79
      } mUnit1d
      val (_, hugeAPost) = hd (#posterior idHugeA)

      (* 4. PSIS Pareto-k extreme outlier / heavy-tail / underflow regressions *)
      val lwConst = Tensor.full TensorDtype.f64 ([200], 5.0)
      val lwTiny = Tensor.tabulate TensorDtype.f64 ([200], fn [i] => if i = 199 then 0.001 else 0.0 | _ => 0.0)
      val lwOut20 = Tensor.tabulate TensorDtype.f64 ([200], fn [i] => if i = 199 then 20.0 else 0.0 | _ => 0.0)
      val lwOut800 = Tensor.tabulate TensorDtype.f64 ([200], fn [i] => if i = 199 then 800.0 else 0.0 | _ => 0.0)
      val lwHeavy1000 = Tensor.tabulate TensorDtype.f64 ([200], fn [i] =>
        let val p = (Real.fromInt i + 0.5) / 200.0
        in ~1000.0 * Math.ln (1.0 - p) end
        | _ => 0.0)
      val kConst = McmcDiag.psisParetoK lwConst
      val kTiny = McmcDiag.psisParetoK lwTiny
      val kOut20 = McmcDiag.psisParetoK lwOut20
      val kOut800 = McmcDiag.psisParetoK lwOut800
      val kHeavy1000 = McmcDiag.psisParetoK lwHeavy1000

      (* 5. Antithetic ESS cap (S * log10(S)) and small-SD preservation in summarize *)
      val antiDraws = Tensor.tabulate TensorDtype.f64 ([2, 20], fn [_, j] =>
        if j mod 2 = 0 then 1.0 else ~1.0
        | _ => 0.0)
      val antiEss = McmcDiag.essBulk antiDraws
      val antiCap = 40.0 * (Math.ln 40.0 / Math.ln 10.0) + 1.0e~9
      val smallSdDraws = Tensor.tabulate TensorDtype.f64 ([2, 20], fn [c, j] =>
        1.0e6 + Real.fromInt ((c * 20 + j) mod 5 - 2) * 1.0e~7
        | _ => 1.0e6)
      val smallSdIdata : Mcmc.inference_data = {
        nChains = 2, nDraws = 20,
        posterior = [("x", smallSdDraws)],
        logLikelihood = NONE,
        posteriorPredictive = [],
        sampleStats = NONE
      }
      val smallSdRow = Vector.sub (McmcDiag.summarize {hdiProb = 0.9} smallSdIdata, 0)

      (* 6. Bridge sampling exact Normal-Normal logML & zero-overlap guard *)
      val yBr = Tensor.fromList TensorDtype.f64 ([2], [1.0, 3.0])
      val nkvExact = Bayesian.normalKnownVar {priorMu = 0.0, priorVar = 1.0, obsVar = 2.0, y = yBr}
      val mNkv = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          Autograd.add (
            LogProb.normal {
              mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0),
              sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
            } (p "mu"),
            LogProb.normal {
              mu = p "mu",
              sigma = Autograd.const (Tensor.scalar TensorDtype.f64 (Math.sqrt 2.0))
            } (Autograd.const yBr)),
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val idNkv = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 100, nDraws = 200, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE,
        massMatrix = Mcmc.MassIdentity, seed = 0w91
      } mNkv
      val brNkv = McmcDiag.bridgeSampling {seed = 0w92} (mNkv, idNkv)

      val mNegInf = BayesModel.buildAnalytic {
        params = [{name = "x", bijector = Bijector.identity 1}],
        logProbAndGrad = fn _ => (Real.negInf, Tensor.fromList TensorDtype.f64 ([1], [0.0])),
        pointwiseLogLik = NONE
      }
      val idFakePost : Mcmc.inference_data = {
        nChains = 1, nDraws = 8,
        posterior = [("x", Tensor.fromList TensorDtype.f64 ([1, 8, 1], [0.1, 0.2, ~0.1, 0.3, ~0.2, 0.0, 0.15, ~0.05]))],
        logLikelihood = NONE,
        posteriorPredictive = [],
        sampleStats = NONE
      }

      (* 7. SBC with non-divisible (nPostDraws + 1) mod nRanks <> 0 and discrete ties *)
      val sbcNonDiv = McmcDiag.sbc {nSims = 30, nRanks = 4, seed = 0w303} {
        priorSample = fn g =>
          let val (b, g') = Random.bool g
          in (Tensor.fromList TensorDtype.f64 ([1], [if b then 1.0 else 0.0]), g') end,
        simData = fn (th, g) => (th, g),
        fitPosterior = fn (_, g) =>
          let
            fun drawLoop (i, rg, acc) =
              if i >= 10 then List.rev acc
              else
                let val (b, rg') = Random.bool rg
                in drawLoop (i + 1, rg', (if b then 1.0 else 0.0) :: acc) end
          in
            Tensor.fromList TensorDtype.f64 ([10, 1], drawLoop (0, g, []))
          end
      }

      (* 8. ADVI on shifted target N(5.0, 1.0) without Polyak backward drag + Laplace non-PSD guard *)
      val mShift5 = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          LogProb.normal {
            mu = Autograd.const (Tensor.scalar TensorDtype.f64 5.0),
            sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)
          } (p "mu"),
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val adviShift5 = Bayesian.fitAdvi {
        kind = Bayesian.AdviMeanField,
        init = SOME (Tensor.fromList TensorDtype.f64 ([1], [0.0])),
        nDraws = 200, maxIter = 800, mcSamples = 8,
        learningRate = 0.05, tol = 1.0e~5, seed = 0w11
      } mShift5
      val mConvex = BayesModel.buildAnalytic {
        params = [{name = "x", bijector = Bijector.identity 1}],
        logProbAndGrad = fn u =>
          let val x = Tensor.get (u, [0])
          in (0.5 * x * x, Tensor.fromList TensorDtype.f64 ([1], [x])) end,
        pointwiseLogLik = NONE
      }
    in
      check ("BayesModel cloglog extreme eta, ZINB overflow-free, ZIP near-zero consistency",
        Real.isFinite lpClog
        andalso Real.isFinite (Tensor.get (gClog, [0]))
        andalso approx (1.0e~10, Tensor.get (pwClog, [0]), ~(Math.exp 5.0))
        andalso approx (1.0e~10, Tensor.get (pwClog, [1]), ~30.0)
        andalso Real.isFinite lpZinb
        andalso List.all Real.isFinite (Tensor.toList gZinb)
        andalso List.all Real.isFinite (Tensor.toList pwZinb)
        andalso approx (1.0e~12, lpZip1, lpZip2));
      check ("NUTS MassDense & HMC MassDiagonal on small-scale 2D correlated Gaussian",
        approx (0.01, #mean (Vector.sub (sumSmallNuts, 0)), 0.2)
        andalso approx (0.01, #mean (Vector.sub (sumSmallNuts, 1)), ~0.15)
        andalso #rHat (Vector.sub (sumSmallNuts, 0)) < 1.15
        andalso approx (0.015, #mean (Vector.sub (sumSmallHmc, 0)), 0.2)
        andalso approx (0.015, #mean (Vector.sub (sumSmallHmc, 1)), ~0.15));
      check ("Ensemble sampler large stretchA remains finite",
        List.all Real.isFinite (Tensor.toList hugeAPost));
      check ("PSIS Pareto-k flags extreme outliers & heavy tails (> 0.7) while tiny/const stay low",
        approx (1.0e~12, kConst, 0.0)
        andalso kTiny < 0.1
        andalso kOut20 > 1.0
        andalso kOut800 > 1.0
        andalso kHeavy1000 > 10.0);
      check ("Antithetic ESS bounded by S*log10(S) and small SD preserved in summarize",
        antiEss <= antiCap
        andalso #sd smallSdRow > 5.0e~8);
      check ("Bridge sampling matches exact Normal-Normal logMarginalLik",
        approx (0.15, #logMarginalLik brNkv, #logMarginalLik nkvExact));
      Expect.raises ("Bridge sampling rejects zero target overlap with ConvergenceFailure",
        isStatsErr StatsError.ConvergenceFailure,
        fn () => McmcDiag.bridgeSampling {seed = 0w1} (mNegInf, idFakePost));
      check ("SBC non-divisible bins & discrete ties pass cleanly",
        Real.isFinite (#chi2Stat sbcNonDiv) andalso #pValue sbcNonDiv > 0.001);
      check ("ADVI shifted N(5,1) has zero Polyak backward drag",
        approx (0.05, Tensor.get (#mean adviShift5, [0]), 5.0));
      Expect.raises ("Laplace rejects non-negative-definite Hessian with SingularMatrix",
        isStatsErr StatsError.SingularMatrix,
        fn () => Bayesian.laplaceApprox {
          mapConfig = {init = SOME (Tensor.fromList TensorDtype.f64 ([1], [0.0])),
                       nStarts = 1, maxIter = 1, gradTol = 1.0e~7, stepTol = 1.0e~10, seed = 0w1},
          nDraws = 10, seed = 0w1
        } mConvex)
    end

  val tests =
    Test.describe "stats/mcmc_bayesian"
      [Test.it "bayes-model-and-all-7-samplers" testBayesModelAndAll7Samplers,
       Test.it "mcmc-diag-and-sbc" testMcmcDiagAndSbc,
       Test.it "bayesian-conjugates-map-laplace-advi" testBayesianConjugatesMapLaplaceAdvi,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-regressions" testAuditRegressions]
end

structure StatsMcmcBayesianTestsMain =
  Main (struct val name = "stats/mcmc_bayesian" val tests = StatsMcmcBayesianTests.tests end)
val () = StatsMcmcBayesianTestsMain.main ()
