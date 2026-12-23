(* Standalone Rune-only example: GaussianProcessRegressor with composite
   Matern-5/2 + White kernel and GP-surrogate BayesSearchCV tuning a
   HistGbdtRegressor on Friedman #1, compared against RandomSearchCV and
   HalvingRandomSearchCV. *)
structure GpBayesHpoExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("gp_bayes_hpo failed: " ^ msg)

  fun fmt4 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 4)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 4)) x

  fun buildGbdtReg (params : MlHpo.param_row) : MlPipe.regressor_spec =
    let
      fun findInt key =
        case List.find (fn (k, _) => k = key) params of
          SOME (_, MlHpo.ParamInt v) => v
        | _ => raise Fail ("expected ParamInt for " ^ key)
      fun findReal key =
        case List.find (fn (k, _) => k = key) params of
          SOME (_, MlHpo.ParamReal v) => v
        | _ => raise Fail ("expected ParamReal for " ^ key)
      val dCfg = MlGbdt.defaultConfig
      val cfg : MlGbdt.config = {
        nEstimators = findInt "nEstimators",
        learningRate = findReal "learningRate",
        maxDepth = findInt "maxDepth",
        growth = MlGbdt.DepthWise,
        splitMethod = MlGbdt.Hist {maxBins = 64},
        minChildWeight = #minChildWeight dCfg,
        minSamplesLeaf = 2,
        regLambda = 1.0,
        regAlpha = 0.0,
        minSplitGain = 0.0,
        subsample = 1.0,
        colsampleByTree = 1.0,
        colsampleByLevel = 1.0,
        categoricalFeatures = [],
        monotonicConstraints = NONE,
        interactionConstraints = NONE,
        earlyStoppingRounds = NONE,
        valFraction = #valFraction dCfg,
        seed = 0w42
      }
    in
      MlGbdt.asRegressor {config = cfg, loss = MlGbdt.SquaredError}
    end

  fun main () : unit =
    let
      val {x, y} = MlDataset.makeFriedman1 {nSamples = 120, nFeatures = 6, noise = 0.25, seed = 0w77}
      val {train = trIdx, test = teIdx} = MlSelect.trainTestSplit {
        nSamples = 120,
        testSize = 0.25,
        stratify = NONE,
        shuffle = true,
        seed = 0w19
      }
      val xTrain = MlMatrix.takeRows (x, trIdx)
      val yTrain = MlMatrix.takeTargets (y, trIdx)
      val xTest = MlMatrix.takeRows (x, teIdx)
      val yTest = MlMatrix.takeTargets (y, teIdx)

      (* 1. GaussianProcessRegressor with Matern-5/2 + White noise kernel *)
      val lsInit = Tensor.fromList TensorDtype.f64 ([6], [1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
      val kern = MlGp.Sum (
        MlGp.Product (
          MlGp.Constant {constantValue = 1.0, bounds = SOME (0.05, 50.0)},
          MlGp.Matern {nu = 2.5, lengthScale = lsInit, bounds = SOME (0.1, 20.0)}
        ),
        MlGp.White {noiseLevel = 0.1, bounds = SOME (1.0e~4, 5.0)}
      )
      val gpr = MlGp.fitGpr {
        kernel = kern,
        alpha = 1.0e~6,
        nRestartsOptimizer = 2,
        normalizeY = true,
        seed = 0w7
      } (xTrain, yTrain)
      val {mean = gpMean, std = gpStdOpt, ...} =
        MlGp.predictGpr {returnStd = true, returnCov = false} gpr xTest
      val gpStd = valOf gpStdOpt
      val gpR2 = MlMetrics.r2 {yTrue = yTest, yPred = gpMean, sampleWeight = NONE}
      val minStd = Tensor.item (Tensor.min {axes = NONE, keepdims = false} gpStd)
      val lml = MlGp.gprLogMarginalLikelihood gpr
      val () = need (gpR2 >= 0.70, "GPR test R2 too low: " ^ fmt4 gpR2)
      val () = need (minStd > 0.0 andalso Real.isFinite lml, "GPR predictive std/LML invalid")

      (* 2. Compare RandomSearchCV, HalvingRandomSearchCV, and GP BayesSearchCV *)
      val cv = MlSelect.kFold {nSamples = 90, nSplits = 3, shuffle = true, seed = 0w33}
      val searchSpace = [
        ("learningRate", MlHpo.LogUniform (0.04, 0.25)),
        ("maxDepth", MlHpo.IntRange (2, 5)),
        ("nEstimators", MlHpo.IntRange (15, 45))
      ]

      val randRes = MlHpo.randomSearchReg {
        buildEstimator = buildGbdtReg,
        paramDists = searchSpace,
        nIter = 8,
        x = xTrain,
        y = yTrain,
        sampleWeight = NONE,
        cv = cv,
        scorer = MlMetrics.negMseScorer,
        seed = 0w101
      }
      val halvingRes = MlHpo.halvingRandomSearchReg {
        buildEstimator = buildGbdtReg,
        paramDists = searchSpace,
        nCandidates = 8,
        x = xTrain,
        y = yTrain,
        sampleWeight = NONE,
        cv = cv,
        scorer = MlMetrics.negMseScorer,
        factor = 2.0,
        minResources = SOME 30,
        seed = 0w202
      }
      val bayesRes = MlHpo.bayesSearchReg {
        buildEstimator = buildGbdtReg,
        paramDists = searchSpace,
        nIter = 8,
        nInitialPoints = 3,
        acq = MlHpo.AcqEi,
        x = xTrain,
        y = yTrain,
        sampleWeight = NONE,
        cv = cv,
        scorer = MlMetrics.negMseScorer,
        seed = 0w303
      }

      val () = need (Real.isFinite (#bestScore randRes)
                     andalso Real.isFinite (#bestScore halvingRes)
                     andalso Real.isFinite (#bestScore bayesRes),
                     "HPO bestScore must be finite")

      val bestGbdtSpec = buildGbdtReg (#bestParams bayesRes)
      val bestFitted = (#fit bestGbdtSpec) (xTrain, yTrain, NONE)
      val gbdtPred = (#predict bestFitted) xTest
      val gbdtR2 = MlMetrics.r2 {yTrue = yTest, yPred = gbdtPred, sampleWeight = NONE}
      val () = need (gbdtR2 >= 0.72, "Bayes-tuned GBDT test R2 too low: " ^ fmt4 gbdtR2)

      val () = print "=== GP Regression & BayesSearchCV HPO on Friedman #1 ===\n"
      val () = print ("  GPR (Matern-5/2 + White): test R2 = " ^ fmt4 gpR2 ^ ", LML = " ^ fmt4 lml ^ "\n")
      val () = print ("  RandomSearchCV best negMSE        = " ^ fmt4 (#bestScore randRes) ^ "\n")
      val () = print ("  HalvingRandomSearchCV best negMSE = " ^ fmt4 (#bestScore halvingRes) ^ "\n")
      val () = print ("  BayesSearchCV best negMSE         = " ^ fmt4 (#bestScore bayesRes)
        ^ ", test R2 = " ^ fmt4 gbdtR2 ^ "\n")
      val () = print "gp_bayes_hpo OK!\n"
    in
      ()
    end

  val () = main ()
end
