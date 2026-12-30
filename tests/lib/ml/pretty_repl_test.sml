(* libraries: test/unit random pretty tensor math/float stats/core ml *)
(* Unit tests for MlPretty and MlRepl: confusion matrix, classification report,
   CV scores, HPO leaderboard, CART decision trees, GBDT trees, SVC, Logistic,
   KMeans, PCA, feature importances, 2-D/3-D SHAP explanations, ASCII vs Unicode
   rendering, truncation limits, validation errors, and MlRepl printer hooks. *)
structure MlPrettyReplTests =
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

  fun isAllAscii (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) < 128 then lp (i + 1)
        else false
    in
      lp 0
    end

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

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

  fun testConfusionMatrixAndReport () =
    let
      val yTrue = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 1, 1, 2, 2])
      val yPred = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 1, 1, 1, 2, 0])
      val cm = MlMetrics.confusionMatrix {yTrue = yTrue, yPred = yPred, labels = NONE}
      val rep = MlMetrics.classificationReport {yTrue = yTrue, yPred = yPred}
      val opts = MlPretty.defaultOptions
      val cmStr = MlPretty.render 80 (MlPretty.docConfusionMatrix opts cm)
      val repStr = MlPretty.render 80 (MlPretty.docClassReport opts rep)
      val uniOpts = {precision = 3, maxRows = 2, maxDepth = 4, lineWidth = 80, unicode = true}
      val cmUni = MlPretty.render 80 (MlPretty.docConfusionMatrix uniOpts cm)
      val repTrunc = MlPretty.render 80 (MlPretty.docClassReport uniOpts rep)
    in
      check ("cm-ascii", isAllAscii cmStr);
      check ("cm-header", containsSub "ConfusionMatrix" cmStr);
      check ("cm-pred", containsSub "pred 0" cmStr);
      check ("rep-ascii", isAllAscii repStr);
      check ("rep-header", containsSub "ClassificationReport" repStr);
      check ("rep-macro", containsSub "macro avg" repStr);
      check ("rep-weighted", containsSub "weighted avg" repStr);
      check ("cm-unicode-not-ascii", not (isAllAscii cmUni));
      check ("cm-trunc-ellipsis", containsSub "..." cmUni);
      check ("rep-trunc-ellipsis", containsSub "..." repTrunc)
    end

  fun testCvAndHpo () =
    let
      val {x, y, ...} = MlDataset.loadIris ()
      val cv = MlSelect.stratifiedKFold {y = y, nSplits = 3, shuffle = true, seed = 0w42}
      val scores = MlSelect.crossValScoreClass {
        estimator = MlTree.asDtClassifier {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig},
        x = x, y = y, sampleWeight = NONE, cv = cv, scorer = MlMetrics.accuracyScorer
      }
      val cvStr = MlPretty.render 80 (MlPretty.docCvScores MlPretty.defaultOptions {name = "accuracy", scores = scores})
      val hpo = MlHpo.gridSearchClass {
        buildEstimator = fn row =>
          let
            val md =
              case List.find (fn (k, _) => k = "maxDepth") row of
                SOME (_, MlHpo.ParamInt d) => d
              | _ => 2
            val cfg = {
              maxDepth = SOME md,
              minSamplesSplit = 2,
              minSamplesLeaf = 1,
              minWeightFractionLeaf = 0.0,
              maxFeatures = MlTree.AllFeatures,
              minImpurityDecrease = 0.0,
              ccpAlpha = 0.0,
              seed = 0w42
            }
          in
            MlTree.asDtClassifier {criterion = MlTree.Gini, config = cfg}
          end,
        paramGrid = [("maxDepth", [MlHpo.ParamInt 1, MlHpo.ParamInt 2, MlHpo.ParamInt 3])],
        x = x, y = y, sampleWeight = NONE, cv = cv, scorer = MlMetrics.accuracyScorer
      }
      val hpoStr = MlPretty.render 80 (MlPretty.docHpoResult MlPretty.defaultOptions hpo)
    in
      check ("cv-ascii", isAllAscii cvStr);
      check ("cv-header", containsSub "CV Scores [accuracy]" cvStr);
      check ("cv-mean", containsSub "mean=" cvStr);
      check ("hpo-ascii", isAllAscii hpoStr);
      check ("hpo-header", containsSub "HPO Result" hpoStr);
      check ("hpo-best", containsSub "Best params:" hpoStr);
      check ("hpo-rank", containsSub "Rank" hpoStr)
    end

  fun testTreeAndGbdt () =
    let
      val {x = xIris, y = yIris, ...} = MlDataset.loadIris ()
      val dtCls = MlTree.fitDtClassifier
        {criterion = MlTree.Gini,
         config = {
           maxDepth = SOME 3, minSamplesSplit = 2, minSamplesLeaf = 1,
           minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
           minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w7
         }}
        {x = xIris, y = yIris, sampleWeight = NONE}
      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {
        nSamples = 40, nFeatures = 4, nInformative = 3, nTargets = 1, bias = 1.0, noise = 0.1, seed = 0w11
      }
      val dtReg = MlTree.fitDtRegressor
        {criterion = MlTree.SquaredError,
         config = {
           maxDepth = SOME 3, minSamplesSplit = 2, minSamplesLeaf = 1,
           minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
           minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w7
         }}
        {x = xReg, y = yReg, sampleWeight = NONE}
      val gbCfg = {
        nEstimators = 5, learningRate = 0.1, maxDepth = 3,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1, regLambda = 1.0,
        regAlpha = 0.0, minSplitGain = 0.0, subsample = 1.0,
        colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w13
      }
      val gbCls = MlGbdt.fitClassifier gbCfg (xIris, yIris)
      val gbReg = MlGbdt.fitRegressor {config = gbCfg, loss = MlGbdt.SquaredError} (xReg, yReg)
      val shallowOpts = {precision = 3, maxRows = 10, maxDepth = 1, lineWidth = 80, unicode = false}
      val dtClsStr = MlPretty.render 80 (MlPretty.docDtClassifier MlPretty.defaultOptions dtCls)
      val dtClsShallow = MlPretty.render 80 (MlPretty.docDtClassifier shallowOpts dtCls)
      val dtRegStr = MlPretty.render 80 (MlPretty.docDtRegressor MlPretty.defaultOptions dtReg)
      val gbClsStr = MlPretty.render 80 (MlPretty.docGbdtClassifier MlPretty.defaultOptions gbCls)
      val gbRegStr = MlPretty.render 80 (MlPretty.docGbdtRegressor MlPretty.defaultOptions gbReg)
      val uniOpts = {precision = 3, maxRows = 10, maxDepth = 3, lineWidth = 80, unicode = true}
      val dtUniStr = MlPretty.render 80 (MlPretty.docDtClassifier uniOpts dtCls)
    in
      check ("dt-cls-ascii", isAllAscii dtClsStr);
      check ("dt-cls-hdr", containsSub "DecisionTreeClassifier(" dtClsStr);
      check ("dt-cls-shallow", containsSub "maxDepth=1 reached" dtClsShallow);
      check ("dt-reg-ascii", isAllAscii dtRegStr);
      check ("dt-reg-hdr", containsSub "DecisionTreeRegressor(" dtRegStr);
      check ("gb-cls-ascii", isAllAscii gbClsStr);
      check ("gb-cls-hdr", containsSub "HistGbdtClassifier(" gbClsStr);
      check ("gb-reg-ascii", isAllAscii gbRegStr);
      check ("gb-reg-hdr", containsSub "HistGbdtRegressor(" gbRegStr);
      check ("dt-uni", not (isAllAscii dtUniStr))
    end

  fun testModelsImportancesAndShap () =
    let
      val {x = xIris, y = yIris, featureNames, ...} = MlDataset.loadIris ()
      val svc = MlSvm.fitSvc MlSvm.defaultSvcConfig (xIris, yIris)
      val logReg = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xIris, yIris)
      val km = MlCluster.fitKMeans
        {nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
         nInit = 2, maxIter = 50, tol = 1.0e~4, seed = 0w21}
        xIris
      val pca = MlDimReduce.fitPca
        {nComponents = SOME 3, svdSolver = MlDimReduce.FullSvd, whiten = false,
         iteratedPower = 4, seed = 0w21}
        xIris
      val rfCls = MlTree.fitRfClassifier
        {criterion = MlTree.Gini,
         config = {
           nEstimators = 5,
           tree = {
             maxDepth = SOME 3, minSamplesSplit = 2, minSamplesLeaf = 1,
             minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
             minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w5
           },
           bootstrap = true, oobScore = false, maxSamples = NONE
         }}
        (xIris, yIris)
      val imp = MlTree.rfClassifierImportances rfCls
      val impStr = MlPretty.render 80 (MlPretty.docFeatureImportances MlPretty.defaultOptions
        {names = SOME featureNames, importances = imp})
      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {
        nSamples = 25, nFeatures = 4, nInformative = 3, nTargets = 1, bias = 0.5, noise = 0.1, seed = 0w31
      }
      val gbReg = MlGbdt.fitRegressor
        {config = {
           nEstimators = 4, learningRate = 0.15, maxDepth = 2,
           growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
           minChildWeight = 1.0, minSamplesLeaf = 1, regLambda = 1.0,
           regAlpha = 0.0, minSplitGain = 0.0, subsample = 1.0,
           colsampleByTree = 1.0, colsampleByLevel = 1.0,
           categoricalFeatures = [], monotonicConstraints = NONE,
           interactionConstraints = NONE, earlyStoppingRounds = NONE,
           valFraction = 0.1, seed = 0w31
         },
         loss = MlGbdt.SquaredError}
        (xReg, yReg)
      val shap2d = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent gbReg
        (Tensor.indexSelect {axis = 0} (xReg, Vector.fromList [0, 1, 2]))
      val shap2dStr = MlPretty.render 80 (MlPretty.docShap MlPretty.defaultOptions
        {names = SOME (Vector.fromList ["f0", "f1", "f2", "f3"]), sampleIdx = 1, explanation = shap2d})
      val gbCls = MlGbdt.fitClassifier
        {nEstimators = 3, learningRate = 0.1, maxDepth = 2,
         growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
         minChildWeight = 1.0, minSamplesLeaf = 1, regLambda = 1.0,
         regAlpha = 0.0, minSplitGain = 0.0, subsample = 1.0,
         colsampleByTree = 1.0, colsampleByLevel = 1.0,
         categoricalFeatures = [], monotonicConstraints = NONE,
         interactionConstraints = NONE, earlyStoppingRounds = NONE,
         valFraction = 0.1, seed = 0w31}
        (xIris, yIris)
      val shap3d = MlExplain.treeShapGbdtClassifier MlExplain.TreePathDependent gbCls
        (Tensor.indexSelect {axis = 0} (xIris, Vector.fromList [0, 1]))
      val shap3dStr = MlPretty.render 80 (MlPretty.docShap MlPretty.defaultOptions
        {names = SOME featureNames, sampleIdx = 0, explanation = shap3d})
      val svcStr = MlPretty.render 80 (MlPretty.docSvc MlPretty.defaultOptions svc)
      val logStr = MlPretty.render 80 (MlPretty.docLogistic MlPretty.defaultOptions logReg)
      val kmStr = MlPretty.render 80 (MlPretty.docKMeans MlPretty.defaultOptions km)
      val pcaStr = MlPretty.render 80 (MlPretty.docPca MlPretty.defaultOptions pca)
    in
      check ("svc-ascii", isAllAscii svcStr);
      check ("svc-hdr", containsSub "Svc(" svcStr andalso containsSub "KKT violation:" svcStr);
      check ("log-ascii", isAllAscii logStr);
      check ("log-hdr", containsSub "LogisticRegression(" logStr);
      check ("km-ascii", isAllAscii kmStr);
      check ("km-hdr", containsSub "KMeans(" kmStr andalso containsSub "inertia=" kmStr);
      check ("pca-ascii", isAllAscii pcaStr);
      check ("pca-hdr", containsSub "Pca(" pcaStr andalso containsSub "CumRatio" pcaStr);
      check ("imp-ascii", isAllAscii impStr);
      check ("imp-hdr", containsSub "FeatureImportances" impStr);
      check ("shap2d-ascii", isAllAscii shap2dStr);
      check ("shap2d-hdr", containsSub "SHAP (sample=1" shap2dStr);
      check ("shap3d-ascii", isAllAscii shap3dStr);
      check ("shap3d-class0", containsSub "SHAP class[0]" shap3dStr)
    end

  fun testMlReplHooks () =
    let
      val {x = xIris, y = yIris, ...} = MlDataset.loadIris ()
      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {
        nSamples = 20, nFeatures = 3, nInformative = 2, nTargets = 1, bias = 0.0, noise = 0.1, seed = 0w9
      }
      val tCfg = {
        maxDepth = SOME 2, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w9
      }
      val fCfg = {nEstimators = 3, tree = tCfg, bootstrap = true, oobScore = false, maxSamples = NONE}
      val gbCfg = {
        nEstimators = 3, learningRate = 0.1, maxDepth = 2,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1, regLambda = 1.0,
        regAlpha = 0.0, minSplitGain = 0.0, subsample = 1.0,
        colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w9
      }
      val dtC = MlTree.fitDtClassifier {criterion = MlTree.Gini, config = tCfg} {x = xIris, y = yIris, sampleWeight = NONE}
      val dtR = MlTree.fitDtRegressor {criterion = MlTree.SquaredError, config = tCfg} {x = xReg, y = yReg, sampleWeight = NONE}
      val rfC = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = fCfg} (xIris, yIris)
      val rfR = MlTree.fitRfRegressor {criterion = MlTree.SquaredError, config = fCfg} (xReg, yReg)
      val gbC = MlGbdt.fitClassifier gbCfg (xIris, yIris)
      val gbR = MlGbdt.fitRegressor {config = gbCfg, loss = MlGbdt.SquaredError} (xReg, yReg)
      val svc = MlSvm.fitSvc MlSvm.defaultSvcConfig (xIris, yIris)
      val logM = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xIris, yIris)
      val km = MlCluster.fitKMeans
        {nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Lloyd,
         nInit = 1, maxIter = 20, tol = 1.0e~4, seed = 0w9}
        xIris
      val pca = MlDimReduce.fitPca MlDimReduce.defaultPcaConfig xIris

      val savedOpts = MlRepl.getPrintOptions ()
      val customOpts = {precision = 2, maxRows = 5, maxDepth = 2, lineWidth = 72, unicode = false}
      val () = MlRepl.setPrintOptions customOpts
      val () = check ("repl-get-set-opts", #precision (MlRepl.getPrintOptions ()) = 2)
      val () = MlRepl.installPrinters ()
    in
      check ("repl-dt-c-dots", prettyContains "..." (MlRepl.prettyDtClassifier 0 () dtC));
      check ("repl-dt-c", prettyContains "DecisionTreeClassifier(" (MlRepl.prettyDtClassifier 4 () dtC));
      check ("repl-dt-r", prettyContains "DecisionTreeRegressor(" (MlRepl.prettyDtRegressor 4 () dtR));
      check ("repl-rf-c", prettyContains "RandomForestClassifier(" (MlRepl.prettyRfClassifier 4 () rfC));
      check ("repl-rf-r", prettyContains "RandomForestRegressor(" (MlRepl.prettyRfRegressor 4 () rfR));
      check ("repl-gb-c", prettyContains "HistGbdtClassifier(" (MlRepl.prettyGbdtClassifier 4 () gbC));
      check ("repl-gb-r", prettyContains "HistGbdtRegressor(" (MlRepl.prettyGbdtRegressor 4 () gbR));
      check ("repl-svc", prettyContains "Svc(" (MlRepl.prettySvc 4 () svc));
      check ("repl-log", prettyContains "LogisticRegression(" (MlRepl.prettyLogistic 4 () logM));
      check ("repl-km", prettyContains "KMeans(" (MlRepl.prettyKMeans 4 () km));
      check ("repl-pca", prettyContains "Pca(" (MlRepl.prettyPca 4 () pca));
      MlRepl.setPrintOptions savedOpts
    end

  fun testValidationErrors () =
    let
      val lbl = Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])
      val badMat = Tensor.fromList TensorDtype.i64 ([2, 3], List.tabulate (6, Int64.fromInt))
      val imp = Tensor.fromList TensorDtype.f64 ([3], [0.5, 0.3, 0.2])
      val shap = {
        baseValues = Tensor.scalar TensorDtype.f64 1.0,
        values = Tensor.fromList TensorDtype.f64 ([2, 3], [0.1, 0.2, 0.3, 0.4, 0.5, 0.6])
      }
    in
      Expect.raises ("docConfusionMatrix rejects mismatched matrix",
        isMlErr MlError.ShapeMismatch,
        fn () => MlPretty.docConfusionMatrix MlPretty.defaultOptions {labels = lbl, matrix = badMat});
      Expect.raises ("docCvScores rejects empty tensor",
        isMlErr MlError.EmptyData,
        fn () => MlPretty.docCvScores MlPretty.defaultOptions
          {name = "acc", scores = Tensor.zeros TensorDtype.f64 [0]});
      Expect.raises ("docFeatureImportances rejects mismatched names",
        isMlErr MlError.ShapeMismatch,
        fn () => MlPretty.docFeatureImportances MlPretty.defaultOptions
          {names = SOME (Vector.fromList ["a", "b"]), importances = imp});
      Expect.raises ("docShap rejects out-of-range sampleIdx",
        isMlErr MlError.InvalidInput,
        fn () => MlPretty.docShap MlPretty.defaultOptions
          {names = NONE, sampleIdx = 2, explanation = shap})
    end

  fun hasUnsafeControl (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then false
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if (b < 32 andalso b <> 10) orelse b = 127 then true
            else if b = 194 andalso i + 1 < n then
              let val b2 = Char.ord (String.sub (s, i + 1))
              in (b2 >= 128 andalso b2 <= 159) orelse lp (i + 1) end
            else lp (i + 1)
          end
    in
      lp 0
    end

  fun testSanitizationAndNanSafety () =
    let
      val nan = 0.0 / 0.0
      val opts = MlPretty.defaultOptions
      val evilName = "a\027[31mb\rc\td\ne\194\155f"
      val expectedClean = "a [31mb c d e f"
      val cvStr = MlPretty.render 80 (MlPretty.docCvScores opts {
        name = evilName,
        scores = Tensor.fromList TensorDtype.f64 ([3], [0.8, nan, 0.9])
      })
      val cvHugeStr = MlPretty.render 80 (MlPretty.docCvScores opts {
        name = "huge\194\027x",
        scores = Tensor.fromList TensorDtype.f64 ([2], [1.0e200, 2.0e200])
      })
      val hpoFake : MlHpo.hpo_result = {
        bestParams = [(evilName, MlHpo.ParamStr evilName)],
        bestScore = 0.9,
        cvResults = [{
          params = [(evilName, MlHpo.ParamStr evilName)],
          meanScore = 0.9,
          stdScore = 0.01,
          rank = 1
        }]
      }
      val hpoStr = MlPretty.render 80 (MlPretty.docHpoResult opts hpoFake)
      val impStr = MlPretty.render 80 (MlPretty.docFeatureImportances opts {
        names = SOME (Vector.fromList [evilName, "clean", "nan_feat"]),
        importances = Tensor.fromList TensorDtype.f64 ([3], [0.6, 0.4, nan])
      })
      val shapEdge = {
        baseValues = Tensor.scalar TensorDtype.f64 1.0,
        values = Tensor.fromList TensorDtype.f64 ([1, 3], [0.5, ~1.0e~16, nan])
      }
      val shapStr = MlPretty.render 80 (MlPretty.docShap opts {
        names = SOME (Vector.fromList [evilName, "tiny_neg", "nan_f"]),
        sampleIdx = 0,
        explanation = shapEdge
      })
    in
      check ("cv-sanitize-and-nan",
        not (hasUnsafeControl cvStr)
        andalso containsSub expectedClean cvStr
        andalso containsSub "nan" cvStr);
      check ("cv-huge-scale-finite-and-raw-c2-esc",
        not (hasUnsafeControl cvHugeStr)
        andalso not (containsSub "nan" cvHugeStr)
        andalso not (containsSub "inf" cvHugeStr));
      check ("hpo-sanitize-param-key-and-value",
        not (hasUnsafeControl hpoStr)
        andalso containsSub expectedClean hpoStr);
      check ("imp-sanitize-and-nan-safe-sort",
        not (hasUnsafeControl impStr)
        andalso containsSub expectedClean impStr
        andalso containsSub "nan" impStr);
      check ("shap-sanitize-tiny-neg-zero-and-nan",
        not (hasUnsafeControl shapStr)
        andalso containsSub expectedClean shapStr
        andalso containsSub "+0.0000" shapStr
        andalso not (containsSub "-0.0000" shapStr)
        andalso containsSub "nan" shapStr)
    end

  val tests =
    Test.describe "ml/pretty_repl"
      [Test.it "confusion-matrix-and-class-report" testConfusionMatrixAndReport,
       Test.it "cv-scores-and-hpo-result" testCvAndHpo,
       Test.it "decision-trees-and-gbdt" testTreeAndGbdt,
       Test.it "models-importances-and-shap" testModelsImportancesAndShap,
       Test.it "ml-repl-printers-and-options" testMlReplHooks,
       Test.it "validation-errors" testValidationErrors,
       Test.it "sanitization-and-nan-safety" testSanitizationAndNanSafety]
end

structure MlPrettyReplTestsMain =
  Main (struct val name = "ml/pretty_repl" val tests = MlPrettyReplTests.tests end)
val () = MlPrettyReplTestsMain.main ()
