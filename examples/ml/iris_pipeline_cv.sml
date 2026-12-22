(* Standalone Rune-only example: Iris pipeline, stratified CV, grid HPO,
   and pretty-printed confusion matrix and classification report. *)
structure IrisPipelineCvExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("iris_pipeline_cv failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun buildSvcPipeline (params : MlHpo.param_row) : MlPipe.classifier_spec =
    let
      fun findParam key =
        case List.find (fn (k, _) => k = key) params of
          SOME (_, v) => v
        | NONE => raise Fail ("missing param: " ^ key)
      val cVal =
        case findParam "c" of
          MlHpo.ParamReal r => r
        | _ => raise Fail "expected ParamReal for c"
      val kern =
        case findParam "kernel" of
          MlHpo.ParamStr "linear" => MlSvm.LinearKernel
        | MlHpo.ParamStr "rbf" => MlSvm.RbfKernel NONE
        | _ => raise Fail "unexpected kernel param"
      val dCfg = MlSvm.defaultSvcConfig
      val svcCfg : MlSvm.svc_config = {
        c = cVal,
        kernel = kern,
        tol = #tol dCfg,
        maxIter = #maxIter dCfg,
        shrinking = #shrinking dCfg,
        cacheSizeMb = #cacheSizeMb dCfg,
        probability = true,
        seed = 0w42
      }
    in
      MlPipe.pipelineClassifier (
        [MlPreproc.asStandardScaler MlPreproc.defaultStandardScalerConfig],
        MlSvm.asSvc svcCfg
      )
    end

  fun main () : unit =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val n = Tensor.dim (x, 0)
      val () = need (Tensor.shape x = [150, 4], "expected 150x4 iris matrix")

      val {train = trIdx, test = teIdx} = MlSelect.trainTestSplit {
        nSamples = n,
        testSize = 0.25,
        stratify = SOME y,
        shuffle = true,
        seed = 0w42
      }
      val xTrain = MlMatrix.takeRows (x, trIdx)
      val yTrain = MlMatrix.takeLabels (y, trIdx)
      val xTest = MlMatrix.takeRows (x, teIdx)
      val yTest = MlMatrix.takeLabels (y, teIdx)

      val scaler = MlPreproc.asStandardScaler MlPreproc.defaultStandardScalerConfig
      val logPipe = MlPipe.pipelineClassifier ([scaler], MlLinear.asLogistic MlLinear.defaultLogisticConfig)
      val svcPipe = MlPipe.pipelineClassifier ([scaler], MlSvm.asSvc MlSvm.defaultSvcConfig)
      val rfTreeCfg = MlTree.defaultTreeConfig
      val rfPipe = MlPipe.pipelineClassifier ([scaler], MlTree.asRfClassifier {
        criterion = MlTree.Gini,
        config = {
          nEstimators = 30,
          tree = {
            maxDepth = SOME 5,
            minSamplesSplit = #minSamplesSplit rfTreeCfg,
            minSamplesLeaf = #minSamplesLeaf rfTreeCfg,
            minWeightFractionLeaf = #minWeightFractionLeaf rfTreeCfg,
            maxFeatures = MlTree.SqrtFeatures,
            minImpurityDecrease = #minImpurityDecrease rfTreeCfg,
            ccpAlpha = #ccpAlpha rfTreeCfg,
            seed = 0w11
          },
          bootstrap = true,
          oobScore = false,
          maxSamples = NONE
        }
      })

      val cv = MlSelect.stratifiedKFold {
        y = yTrain,
        nSplits = 5,
        shuffle = true,
        seed = 0w7
      }

      fun evalPipe (label, pipe) =
        let
          val res = MlSelect.crossValidateClass {
            estimator = pipe,
            x = xTrain,
            y = yTrain,
            sampleWeight = NONE,
            cv = cv,
            scorer = MlMetrics.accuracyScorer,
            returnTrainScore = true,
            returnEstimators = false
          }
          val () = need (#meanTestScore res >= 0.90,
            label ^ " CV accuracy too low: " ^ fmt3 (#meanTestScore res))
        in
          (label, res)
        end

      val () = print "=== Iris Pipeline + Stratified 5-Fold CV ===\n"
      val cvResults = List.map evalPipe [
        ("Scaler + LogisticRegression", logPipe),
        ("Scaler + RBF SVC", svcPipe),
        ("Scaler + RandomForest(30)", rfPipe)
      ]

      val opts = MlPretty.defaultOptions
      val () = List.app (fn (lbl, r) =>
        print (MlPretty.render 80 (MlPretty.docCvScores opts {name = lbl, scores = #testScores r}) ^ "\n"))
        cvResults

      val hpo = MlHpo.gridSearchClass {
        buildEstimator = buildSvcPipeline,
        paramGrid = [
          ("c", [MlHpo.ParamReal 0.1, MlHpo.ParamReal 1.0, MlHpo.ParamReal 10.0]),
          ("kernel", [MlHpo.ParamStr "linear", MlHpo.ParamStr "rbf"])
        ],
        x = xTrain,
        y = yTrain,
        sampleWeight = NONE,
        cv = cv,
        scorer = MlMetrics.accuracyScorer
      }
      val () = need (#bestScore hpo >= 0.92, "GridSearchCV bestScore < 0.92")
      val () = print ("\n=== GridSearchCV Leaderboard ===\n"
        ^ MlPretty.render 80 (MlPretty.docHpoResult opts hpo) ^ "\n")

      val bestPipe = buildSvcPipeline (#bestParams hpo)
      val fitted = (#fit bestPipe) (xTrain, yTrain, NONE)
      val yPred = (#predict fitted) xTest
      val testAcc = MlMetrics.accuracy {yTrue = yTest, yPred = yPred, sampleWeight = NONE}
      val () = need (testAcc >= 0.90, "held-out test accuracy < 0.90")

      val cm = MlMetrics.confusionMatrix {yTrue = yTest, yPred = yPred, labels = NONE}
      val rep = MlMetrics.classificationReport {yTrue = yTest, yPred = yPred}
      val () = print ("\n=== Held-Out Test Accuracy: " ^ fmt3 testAcc ^ " ===\n")
      val () = print (MlPretty.render 80 (MlPretty.docConfusionMatrix opts cm) ^ "\n")
      val () = print (MlPretty.render 80 (MlPretty.docClassReport opts rep) ^ "\n")
      val () = print "iris_pipeline_cv OK!\n"
    in
      ()
    end

  val () = main ()
end
