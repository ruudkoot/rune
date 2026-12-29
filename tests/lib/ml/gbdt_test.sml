(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlGbdt (HistGbdtClassifier, HistGbdtRegressor, HistGbdtRanker,
   Hist 256-bin + subtraction trick, Exact greedy, DepthWise + LeafWise,
   NaN routing, Fisher categorical splits, monotonic & interaction constraints,
   early stopping, from*Spec bomb validation, and MlPipe adapters). *)
structure MlGbdtTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun tensorApprox (eps : real, a : Tensor.f64, b : Tensor.f64) : bool =
    if Tensor.shape a <> Tensor.shape b then false
    else
      let
        val av = Tensor.toRealVector (Tensor.contiguous a)
        val bv = Tensor.toRealVector (Tensor.contiguous b)
        val n = RealVector.length av
        fun lp i =
          if i >= n then true
          else approx (eps, RealVector.sub (av, i), RealVector.sub (bv, i)) andalso lp (i + 1)
      in
        lp 0
      end

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun rowsSumToOne (p : Tensor.f64) : bool =
    case Tensor.shape p of
      [m, k] =>
        let
          val rv = Tensor.toRealVector (Tensor.contiguous p)
          fun chkRow r =
            if r >= m then true
            else
              let
                fun sumC (c, s) =
                  if c >= k then s
                  else
                    let val v = RealVector.sub (rv, r * k + c)
                    in
                      if not (Real.isFinite v) orelse v < ~1.0e~15 then ~1.0
                      else sumC (c + 1, s + v)
                    end
              in
                approx (1.0e~11, sumC (0, 0.0), 1.0) andalso chkRow (r + 1)
              end
        in
          chkRow 0
        end
    | _ => false

  fun withCfg (cfg : MlGbdt.config)
              {nEst, lr, depth, growth, split, mono, inter, cats, sub, cTree, cLvl, early, seed} : MlGbdt.config = {
    nEstimators = nEst,
    learningRate = lr,
    maxDepth = depth,
    growth = growth,
    splitMethod = split,
    minChildWeight = #minChildWeight cfg,
    minSamplesLeaf = #minSamplesLeaf cfg,
    regLambda = #regLambda cfg,
    regAlpha = #regAlpha cfg,
    minSplitGain = #minSplitGain cfg,
    subsample = sub,
    colsampleByTree = cTree,
    colsampleByLevel = cLvl,
    categoricalFeatures = cats,
    monotonicConstraints = mono,
    interactionConstraints = inter,
    earlyStoppingRounds = early,
    valFraction = #valFraction cfg,
    seed = seed
  }

  fun testValidationAndErrors () =
    let
      val d0 = MlGbdt.defaultConfig
      val xSmall = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        0.0, 1.0,
        1.0, 0.0,
        1.0, 1.0
      ])
      val yCls = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 1, 0])
      val yOne = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [1, 1, 1, 1])
      val yReg = Tensor.fromList TensorDtype.f64 ([4], [0.0, 1.0, 1.0, 2.0])
      val yNeg = Tensor.fromList TensorDtype.f64 ([4], [1.0, ~0.5, 2.0, 3.0])
      val inf = 1.0 / 0.0
      val xInf = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, inf, 2.0, 3.0])

      val cfgBadEst = withCfg d0 {nEst = 0, lr = 0.1, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 16}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val cfgTooDeep = withCfg d0 {nEst = 5, lr = 0.1, depth = 100, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 16}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val cfgBadLeaves = withCfg d0 {nEst = 5, lr = 0.1, depth = 3, growth = MlGbdt.LeafWise {maxLeaves = 1},
        split = MlGbdt.Hist {maxBins = 16}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val cfgTooManyBins = withCfg d0 {nEst = 5, lr = 0.1, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 300}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val cfgBadMono = withCfg d0 {nEst = 5, lr = 0.1, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = SOME (Vector.fromList [1, 2]), inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val cfgBadInter = withCfg d0 {nEst = 5, lr = 0.1, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = SOME [[0, 5]], cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val cfgBadCat = withCfg d0 {nEst = 5, lr = 0.1, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [~1],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val cfgEarly = withCfg d0 {nEst = 5, lr = 0.1, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = SOME 2, seed = 0w1}
      val cfgOk = withCfg d0 {nEst = 5, lr = 0.2, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 16}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val mCls = MlGbdt.fitClassifier cfgOk (xSmall, yCls)
    in
      Expect.raises ("nEstimators = 0 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgBadEst, loss = MlGbdt.SquaredError} (xSmall, yReg));
      Expect.raises ("maxDepth > maxTreeDepth raises LimitExceeded",
        isMlErr MlError.LimitExceeded,
        fn () => MlGbdt.fitRegressor {config = cfgTooDeep, loss = MlGbdt.SquaredError} (xSmall, yReg));
      Expect.raises ("LeafWise maxLeaves = 1 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgBadLeaves, loss = MlGbdt.SquaredError} (xSmall, yReg));
      Expect.raises ("Hist maxBins = 300 raises LimitExceeded",
        isMlErr MlError.LimitExceeded,
        fn () => MlGbdt.fitRegressor {config = cfgTooManyBins, loss = MlGbdt.SquaredError} (xSmall, yReg));
      Expect.raises ("monotonicConstraints value 2 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgBadMono, loss = MlGbdt.SquaredError} (xSmall, yReg));
      Expect.raises ("interactionConstraints out-of-range raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgBadInter, loss = MlGbdt.SquaredError} (xSmall, yReg));
      Expect.raises ("categoricalFeatures negative raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgBadCat, loss = MlGbdt.SquaredError} (xSmall, yReg));
      Expect.raises ("fitRegressor rejects LogLoss",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgOk, loss = MlGbdt.LogLoss} (xSmall, yReg));
      Expect.raises ("Poisson rejects negative targets",
        isMlErr MlError.InvalidInput,
        fn () => MlGbdt.fitRegressor {config = cfgOk, loss = MlGbdt.Poisson} (xSmall, yNeg));
      Expect.raises ("Huber delta <= 0 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgOk, loss = MlGbdt.Huber 0.0} (xSmall, yReg));
      Expect.raises ("Quantile alpha > 1 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.fitRegressor {config = cfgOk, loss = MlGbdt.Quantile 1.5} (xSmall, yReg));
      Expect.raises ("fitClassifier rejects single class",
        isMlErr MlError.InvalidLabel,
        fn () => MlGbdt.fitClassifier cfgOk (xSmall, yOne));
      Expect.raises ("fitClassifier rejects +Inf in x",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGbdt.fitClassifier cfgOk (xInf, Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])));
      Expect.raises ("evalSet with unseen class label raises InvalidLabel",
        isMlErr MlError.InvalidLabel,
        fn () => MlGbdt.fitClassifierWeighted cfgEarly {
          x = xSmall, y = yCls, sampleWeight = NONE,
          evalSet = SOME (xSmall, Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 2, 0]))
        });
      Expect.raises ("fitRanker rejects mismatched group sum",
        isMlErr MlError.ShapeMismatch,
        fn () => MlGbdt.fitRanker cfgOk {x = xSmall, y = yReg, groups = Vector.fromList [2, 3]});
      Expect.raises ("fitRanker rejects negative relevance",
        isMlErr MlError.InvalidInput,
        fn () => MlGbdt.fitRanker cfgOk {x = xSmall, y = yNeg, groups = Vector.fromList [4]});
      Expect.raises ("classifierImportances invalid kind raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGbdt.classifierImportances {kind = "bad"} mCls);
      Expect.raises ("predictClassifier rejects wrong feature count",
        isMlErr MlError.ShapeMismatch,
        fn () => MlGbdt.predictClassifier mCls (Tensor.zeros TensorDtype.f64 [2, 3]))
    end

  fun testClassifierBinaryAndMulticlass () =
    let
      val moons = MlDataset.makeMoons {nSamples = 160, noise = 0.12, shuffle = true, seed = 0w11}
      val xM = #x moons
      val yM = #y moons
      val d0 = MlGbdt.defaultConfig
      val cfgHist = withCfg d0 {nEst = 40, lr = 0.15, depth = 4, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 64}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w11}
      val cfgExactLeaf = withCfg d0 {nEst = 40, lr = 0.15, depth = 6, growth = MlGbdt.LeafWise {maxLeaves = 12},
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w11}

      val mHist = MlGbdt.fitClassifier cfgHist (xM, yM)
      val mExact = MlGbdt.fitClassifier cfgExactLeaf (xM, yM)
      val accHist = MlMetrics.accuracy {yTrue = yM, yPred = MlGbdt.predictClassifier mHist xM, sampleWeight = NONE}
      val accExact = MlMetrics.accuracy {yTrue = yM, yPred = MlGbdt.predictClassifier mExact xM, sampleWeight = NONE}
      val probaM = MlGbdt.predictProba mHist xM
      val rawM = MlGbdt.predictRawClassifier mHist xM
      val stagedM = MlGbdt.stagedPredictProba mHist xM

      (* Multiclass Iris *)
      val iris = MlDataset.loadIris ()
      val xI = #x iris
      val yI = #y iris
      val cfgIris = withCfg d0 {nEst = 30, lr = 0.15, depth = 4, growth = MlGbdt.LeafWise {maxLeaves = 10},
        split = MlGbdt.Hist {maxBins = 256}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w77}
      val mIris = MlGbdt.fitClassifier cfgIris (xI, yI)
      val predI = MlGbdt.predictClassifier mIris xI
      val probaI = MlGbdt.predictProba mIris xI
      val rawI = MlGbdt.predictRawClassifier mIris xI
      val stagedI = MlGbdt.stagedPredictProba mIris xI
      val accIris = MlMetrics.accuracy {yTrue = yI, yPred = predI, sampleWeight = NONE}
      val infoI = MlGbdt.classifierTrees mIris
      val impGain = MlGbdt.classifierImportances {kind = "gain"} mIris
      val impSplit = MlGbdt.classifierImportances {kind = "split"} mIris
      val impCover = MlGbdt.classifierImportances {kind = "cover"} mIris

      (* Weighted classifier on conflicting duplicate points *)
      val xW = Tensor.fromList TensorDtype.f64 ([4, 1], [0.0, 0.0, 1.0, 1.0])
      val yW = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 0, 1])
      val wHeavy = Tensor.fromList TensorDtype.f64 ([4], [10.0, 1.0, 1.0, 10.0])
      val cfgW = withCfg d0 {nEst = 10, lr = 0.3, depth = 2, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val mW = MlGbdt.fitClassifierWeighted cfgW {x = xW, y = yW, sampleWeight = SOME wHeavy, evalSet = NONE}
      val pW = MlGbdt.predictClassifier mW (Tensor.fromList TensorDtype.f64 ([2, 1], [0.0, 1.0]))
    in
      check ("Binary Hist and LeafWise Exact fit moons accurately",
        accHist >= 0.96 andalso accExact >= 0.96
        andalso Tensor.shape probaM = [160, 2]
        andalso Tensor.shape rawM = [160]
        andalso rowsSumToOne probaM
        andalso List.length stagedM = 40
        andalso tensorApprox (1.0e~12, List.last stagedM, probaM));
      check ("Multiclass Iris Softmax fits accurately with valid trees and stagedPredictProba",
        accIris >= 0.97
        andalso Tensor.shape probaI = [150, 3]
        andalso Tensor.shape rawI = [150, 3]
        andalso rowsSumToOne probaI
        andalso Vector.length (#baseScores infoI) = 3
        andalso Vector.length (#trees infoI) = 90
        andalso List.length stagedI = 30
        andalso tensorApprox (1.0e~12, List.last stagedI, probaI));
      check ("classifierImportances sum to 1 across gain, split, cover",
        approx (1.0e~11, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} impGain), 1.0)
        andalso approx (1.0e~11, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} impSplit), 1.0)
        andalso approx (1.0e~11, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} impCover), 1.0));
      check ("sampleWeight steers binary GBDT prediction",
        Tensor.get (pW, [0]) = Int64.fromInt 0
        andalso Tensor.get (pW, [1]) = Int64.fromInt 1)
    end

  fun testRegressionLosses () =
    let
      val reg = MlDataset.makeFriedman1 {nSamples = 180, nFeatures = 6, noise = 0.2, seed = 0w21}
      val xF = #x reg
      val yF = #y reg
      val d0 = MlGbdt.defaultConfig
      val cfgHist = withCfg d0 {nEst = 60, lr = 0.12, depth = 4, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 128}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w21}
      val cfgLeaf = withCfg d0 {nEst = 60, lr = 0.12, depth = 6, growth = MlGbdt.LeafWise {maxLeaves = 7},
        split = MlGbdt.Hist {maxBins = 256}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w21}

      val mSq = MlGbdt.fitRegressor {config = cfgHist, loss = MlGbdt.SquaredError} (xF, yF)
      val mLeaf = MlGbdt.fitRegressor {config = cfgLeaf, loss = MlGbdt.SquaredError} (xF, yF)
      val predSq = MlGbdt.predictRegressor mSq xF
      val predLeaf = MlGbdt.predictRegressor mLeaf xF
      val r2Sq = MlMetrics.r2 {yTrue = yF, yPred = predSq, sampleWeight = NONE}
      val r2Leaf = MlMetrics.r2 {yTrue = yF, yPred = predLeaf, sampleWeight = NONE}
      val stagedSq = MlGbdt.stagedPredictRegressor mSq xF
      val mse0 = MlMetrics.mse {yTrue = yF, yPred = List.hd stagedSq, sampleWeight = NONE}
      val mseLast = MlMetrics.mse {yTrue = yF, yPred = List.last stagedSq, sampleWeight = NONE}

      fun countLeaves (t : MlGbdt.gbdt_tree) : int =
        Vector.foldl (fn (nd, acc) => if #feature nd = ~1 then acc + 1 else acc) 0 (#nodes t)
      val maxLeafCountOk =
        Vector.foldl (fn (t, ok) => ok andalso countLeaves t <= 7) true (#trees (MlGbdt.regressorTrees mLeaf))

      (* L1 AbsoluteError and Huber robustness to extreme outlier *)
      val nOut = 41
      val xOut = Tensor.fromList TensorDtype.f64 ([nOut, 1],
        List.tabulate (nOut, fn i => Real.fromInt i / 10.0))
      val yOut = Tensor.fromList TensorDtype.f64 ([nOut],
        List.tabulate (nOut, fn i =>
          if i = 20 then 500.0
          else 2.0 * (Real.fromInt i / 10.0) + 1.0))
      val cfgRob = {
        nEstimators = 40, learningRate = 0.2, maxDepth = 3,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 3,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w31
      }
      val mL1 = MlGbdt.fitRegressor {config = cfgRob, loss = MlGbdt.AbsoluteError} (xOut, yOut)
      val mHub = MlGbdt.fitRegressor {config = cfgRob, loss = MlGbdt.Huber 1.0} (xOut, yOut)
      val xTest = Tensor.fromList TensorDtype.f64 ([3, 1], [1.0, 2.0, 3.0])
      val pL1 = MlGbdt.predictRegressor mL1 xTest
      val pHub = MlGbdt.predictRegressor mHub xTest

      (* Quantile regression ordering q10 < q90 *)
      val gen0 = Random.fromSeed 0w99
      val (xQList, yQList) =
        let
          fun gen (i, g, xs, ys) =
            if i >= 120 then (List.rev xs, List.rev ys)
            else
              let
                val xv = Real.fromInt i / 12.0
                val (u, g') = Random.real g
                val yv = 2.0 * xv + (u - 0.5) * 4.0
              in
                gen (i + 1, g', xv :: xs, yv :: ys)
              end
        in
          gen (0, gen0, [], [])
        end
      val xQ = Tensor.fromList TensorDtype.f64 ([120, 1], xQList)
      val yQ = Tensor.fromList TensorDtype.f64 ([120], yQList)
      val cfgQ = withCfg d0 {nEst = 35, lr = 0.15, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 64}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w99}
      val mQ10 = MlGbdt.fitRegressor {config = cfgQ, loss = MlGbdt.Quantile 0.1} (xQ, yQ)
      val mQ90 = MlGbdt.fitRegressor {config = cfgQ, loss = MlGbdt.Quantile 0.9} (xQ, yQ)
      val pQ10 = MlGbdt.predictRegressor mQ10 xQ
      val pQ90 = MlGbdt.predictRegressor mQ90 xQ
      val belowQ90 =
        let
          fun cnt (i, c) =
            if i >= 120 then Real.fromInt c / 120.0
            else
              let val c' = if Tensor.get (yQ, [i]) <= Tensor.get (pQ90, [i]) then c + 1 else c
              in cnt (i + 1, c') end
        in cnt (0, 0) end
      val allQ10LtQ90 =
        let
          fun chk i =
            if i >= 120 then true
            else Tensor.get (pQ10, [i]) < Tensor.get (pQ90, [i]) andalso chk (i + 1)
        in chk 0 end

      (* Poisson regression positive counts *)
      val xPois = Tensor.fromList TensorDtype.f64 ([40, 2],
        List.concat (List.tabulate (40, fn i =>
          let val x0 = Real.fromInt (i mod 5) * 0.4
              val x1 = Real.fromInt (i div 5) * 0.2
          in [x0, x1] end)))
      val yPois = Tensor.fromList TensorDtype.f64 ([40],
        List.tabulate (40, fn i =>
          let val x0 = Real.fromInt (i mod 5) * 0.4
              val x1 = Real.fromInt (i div 5) * 0.2
          in Math.exp (0.6 * x0 + 0.3 * x1) end))
      val mPois = MlGbdt.fitRegressor {config = cfgHist, loss = MlGbdt.Poisson} (xPois, yPois)
      val pPois = MlGbdt.predictRegressor mPois xPois
      val r2Pois = MlMetrics.r2 {yTrue = yPois, yPred = pPois, sampleWeight = NONE}
      val devPois = MlMetrics.meanPoissonDeviance {yTrue = yPois, yPred = pPois}
      val impSq = MlGbdt.regressorImportances {kind = "gain"} mSq
    in
      check ("SquaredError Hist and LeafWise fit Friedman1 cleanly",
        r2Sq >= 0.90 andalso r2Leaf >= 0.88 andalso maxLeafCountOk
        andalso List.length stagedSq = 60
        andalso mseLast < mse0
        andalso tensorApprox (1.0e~12, List.last stagedSq, predSq));
      check ("AbsoluteError and Huber resist extreme outlier at x=2.0",
        approx (1.5, Tensor.get (pL1, [1]), 5.0)
        andalso Tensor.get (pHub, [1]) < 15.0);
      check ("Quantile 0.1 and 0.9 satisfy ordering and coverage",
        allQ10LtQ90 andalso belowQ90 >= 0.78 andalso belowQ90 <= 0.98);
      check ("Poisson regression predicts positive rates accurately",
        r2Pois >= 0.95 andalso devPois < 0.05
        andalso approx (1.0e~11, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} impSq), 1.0))
    end

  fun testNativeNanRouting () =
    let
      val nan = 0.0 / 0.0
      (* Dataset A: finite values <= 5 give ~1.0, finite > 5 give +1.0, NaN belongs with right (+1.0) *)
      val xA = Tensor.fromList TensorDtype.f64 ([12, 1], [
        1.0, 2.0, 3.0, 4.0,
        6.0, 7.0, 8.0, 9.0,
        nan, nan, nan, nan
      ])
      val yA = Tensor.fromList TensorDtype.f64 ([12], [
        0.0, 0.0, 0.0, 0.0,
        10.0, 10.0, 10.0, 10.0,
        10.0, 10.0, 10.0, 10.0
      ])
      (* Dataset B: NaN belongs with left (0.0) *)
      val yB = Tensor.fromList TensorDtype.f64 ([12], [
        0.0, 0.0, 0.0, 0.0,
        10.0, 10.0, 10.0, 10.0,
        0.0, 0.0, 0.0, 0.0
      ])
      (* Dataset C: all finite values equal 1.0 (0.0), NaNs are 10.0 -> tests finite-vs-NaN split *)
      val xC = Tensor.fromList TensorDtype.f64 ([8, 1], [
        1.0, 1.0, 1.0, 1.0,
        nan, nan, nan, nan
      ])
      val yC = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 0, 0, 0, 1, 1, 1, 1])

      val d0 = MlGbdt.defaultConfig
      val cfgH = withCfg d0 {nEst = 15, lr = 0.3, depth = 2, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 256}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w5}
      val cfgE = withCfg d0 {nEst = 15, lr = 0.3, depth = 2, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w5}

      val mAH = MlGbdt.fitRegressor {config = cfgH, loss = MlGbdt.SquaredError} (xA, yA)
      val mBH = MlGbdt.fitRegressor {config = cfgH, loss = MlGbdt.SquaredError} (xA, yB)
      val mAE = MlGbdt.fitRegressor {config = cfgE, loss = MlGbdt.SquaredError} (xA, yA)
      val mCH = MlGbdt.fitClassifier cfgH (xC, yC)
      val mCE = MlGbdt.fitClassifier cfgE (xC, yC)

      val xNanQuery = Tensor.fromList TensorDtype.f64 ([3, 1], [2.0, 8.0, nan])
      val pAH = MlGbdt.predictRegressor mAH xNanQuery
      val pBH = MlGbdt.predictRegressor mBH xNanQuery
      val pAE = MlGbdt.predictRegressor mAE xNanQuery
      val rootA = Vector.sub (#nodes (Vector.sub (#trees (MlGbdt.regressorTrees mAH), 0)), 0)
      val rootB = Vector.sub (#nodes (Vector.sub (#trees (MlGbdt.regressorTrees mBH), 0)), 0)

      val pCH = MlGbdt.predictClassifier mCH (Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, nan]))
      val pCE = MlGbdt.predictClassifier mCE (Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, nan]))
    in
      check ("Hist and Exact learn opposite defaultLeft directions for NaN",
        Tensor.get (pAH, [2]) > 9.0
        andalso Tensor.get (pBH, [2]) < 1.0
        andalso Tensor.get (pAE, [2]) > 9.0
        andalso #defaultLeft rootA = false
        andalso #defaultLeft rootB = true);
      check ("Hist and Exact split constant-finite vs NaN cleanly",
        Tensor.get (pCH, [0]) = Int64.fromInt 0
        andalso Tensor.get (pCH, [1]) = Int64.fromInt 1
        andalso Tensor.get (pCE, [0]) = Int64.fromInt 0
        andalso Tensor.get (pCE, [1]) = Int64.fromInt 1)
    end

  fun testNativeCategoricalSplits () =
    let
      val nan = 0.0 / 0.0
      (* Non-monotone categorical problem: cats {0, 2} -> +10.0 (class 1), {1, 3} -> -10.0 (class 0) *)
      val xCat = Tensor.fromList TensorDtype.f64 ([16, 1], [
        0.0, 0.0, 0.0, 0.0,
        1.0, 1.0, 1.0, 1.0,
        2.0, 2.0, 2.0, 2.0,
        3.0, 3.0, 3.0, 3.0
      ])
      val yCatReg = Tensor.fromList TensorDtype.f64 ([16], [
        10.0, 10.0, 10.0, 10.0,
        ~10.0, ~10.0, ~10.0, ~10.0,
        10.0, 10.0, 10.0, 10.0,
        ~10.0, ~10.0, ~10.0, ~10.0
      ])
      val yCatCls = Tensor.fromList TensorDtype.i64 ([16],
        List.map Int64.fromInt [1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0])
      val d0 = MlGbdt.defaultConfig
      (* maxDepth = 1 stump CANNOT solve {0,2} vs {1,3} without native categorical subset splits! *)
      val cfgStump = withCfg d0 {nEst = 1, lr = 1.0, depth = 1, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 256}, mono = NONE, inter = NONE, cats = [0],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val mStumpReg = MlGbdt.fitRegressor {config = cfgStump, loss = MlGbdt.SquaredError} (xCat, yCatReg)
      val predReg = MlGbdt.predictRegressor mStumpReg xCat
      val r2Cat = MlMetrics.r2 {yTrue = yCatReg, yPred = predReg, sampleWeight = NONE}
      val rootNode = Vector.sub (#nodes (Vector.sub (#trees (MlGbdt.regressorTrees mStumpReg), 0)), 0)

      val cfgCls = withCfg d0 {nEst = 5, lr = 0.5, depth = 1, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 256}, mono = NONE, inter = NONE, cats = [0],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val mCatCls = MlGbdt.fitClassifier cfgCls (xCat, yCatCls)
      val accCat = MlMetrics.accuracy {yTrue = yCatCls, yPred = MlGbdt.predictClassifier mCatCls xCat, sampleWeight = NONE}

      (* Categorical with NaN *)
      val xCatNan = Tensor.fromList TensorDtype.f64 ([8, 1], [0.0, 0.0, 1.0, 1.0, 2.0, 2.0, nan, nan])
      val yCatNan = Tensor.fromList TensorDtype.f64 ([8], [0.0, 0.0, 5.0, 5.0, 0.0, 0.0, 5.0, 5.0])
      val mCatNan = MlGbdt.fitRegressor {config = cfgStump, loss = MlGbdt.SquaredError} (xCatNan, yCatNan)
      val pCatNan = MlGbdt.predictRegressor mCatNan (Tensor.fromList TensorDtype.f64 ([3, 1], [0.0, 1.0, nan]))
    in
      check ("Depth-1 categorical split solves {0,2} vs {1,3} perfectly via catLeft",
        Option.isSome (#catLeft rootNode)
        andalso r2Cat > 0.90
        andalso approx (1.0e~12, accCat, 1.0));
      check ("Categorical split routes NaN via defaultLeft",
        Tensor.get (pCatNan, [0]) < 1.0
        andalso Tensor.get (pCatNan, [1]) > 4.0
        andalso Tensor.get (pCatNan, [2]) > 4.0)
    end

  fun testMonotonicConstraints () =
    let
      val gen0 = Random.fromSeed 0w123
      val n = 120
      val (xList, yList) =
        let
          fun lp (i, g, xs, ys) =
            if i >= n then (List.rev xs, List.rev ys)
            else
              let
                val (u0, g1) = Random.real g
                val (u1, g2) = Random.real g1
                val (u2, g3) = Random.real g2
                val (noise, g4) = Random.real g3
                val x0 = u0 * 10.0
                val x1 = u1 * 10.0
                val x2 = u2 * 10.0
                (* Deliberately add local non-monotone wiggles to challenge monotonicity *)
                val y = 2.0 * x0 - 1.5 * x1 + Math.sin (2.0 * x0) * 3.0 + Math.cos (2.0 * x1) * 3.0 + x2 + (noise - 0.5) * 4.0
              in
                lp (i + 1, g4, x2 :: x1 :: x0 :: xs, y :: ys)
              end
        in lp (0, gen0, [], []) end
      val xTr = Tensor.fromList TensorDtype.f64 ([n, 3], xList)
      val yTr = Tensor.fromList TensorDtype.f64 ([n], yList)
      val d0 = MlGbdt.defaultConfig
      val mono = SOME (Vector.fromList [1, ~1, 0])
      val cfgDepth = withCfg d0 {nEst = 30, lr = 0.15, depth = 4, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 64}, mono = mono, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w123}
      val cfgLeaf = withCfg d0 {nEst = 30, lr = 0.15, depth = 5, growth = MlGbdt.LeafWise {maxLeaves = 10},
        split = MlGbdt.Exact, mono = mono, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w123}

      val mDepth = MlGbdt.fitRegressor {config = cfgDepth, loss = MlGbdt.SquaredError} (xTr, yTr)
      val mLeafL1 = MlGbdt.fitRegressor {config = cfgLeaf, loss = MlGbdt.AbsoluteError} (xTr, yTr)

      fun checkMono (m : MlGbdt.regressor_model) : bool =
        let
          val mTests = 250
          fun buildPairs (k, g, aRev, bRev, cRev) =
            if k >= mTests then (List.rev aRev, List.rev bRev, List.rev cRev)
            else
              let
                val (u0, g1) = Random.real g
                val (u1, g2) = Random.real g1
                val (u2, g3) = Random.real g2
                val (d, g4) = Random.real g3
                val x0 = u0 * 10.0
                val x1 = u1 * 10.0
                val x2 = u2 * 10.0
                val delta = d * 3.0 + 0.01
              in
                buildPairs (k + 1, g4,
                  x2 :: x1 :: x0 :: aRev,
                  x2 :: x1 :: (x0 + delta) :: bRev,
                  x2 :: (x1 + delta) :: x0 :: cRev)
              end
          val (aL, bL, cL) = buildPairs (0, Random.fromSeed 0w777, [], [], [])
          val pA = MlGbdt.predictRegressor m (Tensor.fromList TensorDtype.f64 ([mTests, 3], aL))
          val pB = MlGbdt.predictRegressor m (Tensor.fromList TensorDtype.f64 ([mTests, 3], bL))
          val pC = MlGbdt.predictRegressor m (Tensor.fromList TensorDtype.f64 ([mTests, 3], cL))
          fun verify k =
            if k >= mTests then true
            else
              Tensor.get (pB, [k]) >= Tensor.get (pA, [k]) - 1.0e~12
              andalso Tensor.get (pC, [k]) <= Tensor.get (pA, [k]) + 1.0e~12
              andalso verify (k + 1)
        in
          verify 0
        end
    in
      check ("DepthWise Hist respects global monotonic constraints (+1, -1, 0)",
        checkMono mDepth);
      check ("LeafWise Exact AbsoluteError respects global monotonic constraints (+1, -1, 0)",
        checkMono mLeafL1)
    end

  fun testInteractionConstraints () =
    let
      val reg = MlDataset.makeFriedman1 {nSamples = 100, nFeatures = 5, noise = 0.1, seed = 0w55}
      val xR = #x reg
      val yR = #y reg
      val d0 = MlGbdt.defaultConfig
      val cfg = withCfg d0 {nEst = 20, lr = 0.15, depth = 4, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 64}, mono = NONE, inter = SOME [[0, 1], [2, 3, 4]], cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w55}
      val m = MlGbdt.fitRegressor {config = cfg, loss = MlGbdt.SquaredError} (xR, yR)
      val trees = #trees (MlGbdt.regressorTrees m)

      fun checkTreePaths (t : MlGbdt.gbdt_tree) : bool =
        let
          val nodes = #nodes t
          fun dfs (u, g0ok, g1ok) =
            let val nd = Vector.sub (nodes, u)
                val f = #feature nd
            in
              if f = ~1 then g0ok orelse g1ok
              else
                let
                  val fIn0 = (f = 0 orelse f = 1)
                  val fIn1 = (f = 2 orelse f = 3 orelse f = 4)
                  val n0 = g0ok andalso fIn0
                  val n1 = g1ok andalso fIn1
                in
                  (n0 orelse n1)
                  andalso dfs (#leftChild nd, n0, n1)
                  andalso dfs (#rightChild nd, n0, n1)
                end
            end
        in
          dfs (0, true, true)
        end

      val allValid = Vector.foldl (fn (t, ok) => ok andalso checkTreePaths t) true trees
    in
      check ("Every root-to-leaf path respects interactionConstraints [[0,1],[2,3]]",
        allValid)
    end

  fun testSubsampleAndEarlyStopping () =
    let
      val reg = MlDataset.makeFriedman1 {nSamples = 120, nFeatures = 5, noise = 0.1, seed = 0w66}
      val xR = #x reg
      val yR = #y reg
      val d0 = MlGbdt.defaultConfig
      val cfgSub1 = withCfg d0 {nEst = 25, lr = 0.15, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 64}, mono = NONE, inter = NONE, cats = [],
        sub = 0.7, cTree = 0.6, cLvl = 0.8, early = NONE, seed = 0w66}
      val cfgSub2 = withCfg d0 {nEst = 25, lr = 0.15, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 64}, mono = NONE, inter = NONE, cats = [],
        sub = 0.7, cTree = 0.6, cLvl = 0.8, early = NONE, seed = 0w66}
      val m1 = MlGbdt.fitRegressor {config = cfgSub1, loss = MlGbdt.SquaredError} (xR, yR)
      val m2 = MlGbdt.fitRegressor {config = cfgSub2, loss = MlGbdt.SquaredError} (xR, yR)

      (* Force early stopping: train predicts x0, while evalSet has pure constant opposite target *)
      val xTr = Tensor.fromList TensorDtype.f64 ([20, 1], List.tabulate (20, fn i => Real.fromInt i))
      val yTr = Tensor.fromList TensorDtype.f64 ([20], List.tabulate (20, fn i => Real.fromInt i))
      val xVa = Tensor.fromList TensorDtype.f64 ([10, 1], List.tabulate (10, fn i => Real.fromInt i))
      val yVa = Tensor.fromList TensorDtype.f64 ([10], List.tabulate (10, fn i => 9.0 - Real.fromInt i))
      val cfgEs = withCfg d0 {nEst = 50, lr = 0.3, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = SOME 3, seed = 0w1}
      val mEs = MlGbdt.fitRegressorWeighted {config = cfgEs, loss = MlGbdt.SquaredError}
        {x = xTr, y = yTr, sampleWeight = NONE, evalSet = SOME (xVa, yVa)}
      val nTreesEs = Vector.length (#trees (MlGbdt.regressorTrees mEs))

      (* Early stopping via internal valFraction on Iris *)
      val iris = MlDataset.loadIris ()
      val mEsValFrac = MlGbdt.fitClassifier cfgEs (#x iris, #y iris)

      (* Exact vs Hist {maxBins = 256} parity when distinct values <= 255 *)
      val cfgExactP = withCfg d0 {nEst = 10, lr = 0.2, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w42}
      val cfgHistP = withCfg d0 {nEst = 10, lr = 0.2, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 256}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w42}
      val mIrisExact = MlGbdt.fitClassifier cfgExactP (#x iris, #y iris)
      val mIrisHist = MlGbdt.fitClassifier cfgHistP (#x iris, #y iris)

      (* regAlpha and minSplitGain produce shallower/zero-split trees *)
      val cfgHighGain = {
        nEstimators = 5, learningRate = 0.1, maxDepth = 4,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Hist {maxBins = 64},
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 1000.0, minSplitGain = 100.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w1
      }
      val mReg = MlGbdt.fitRegressor {config = cfgHighGain, loss = MlGbdt.SquaredError} (xR, yR)
      val allStumps = Vector.foldl (fn (t, ok) => ok andalso Vector.length (#nodes t) = 1) true
        (#trees (MlGbdt.regressorTrees mReg))
    in
      check ("Subsample + colsampleByTree/Level is deterministic by seed",
        tensorApprox (1.0e~12, MlGbdt.predictRegressor m1 xR, MlGbdt.predictRegressor m2 xR));
      check ("Hist 256-bin matches Exact greedy on Iris (<= 255 distinct values per feature)",
        tensorApprox (1.0e~11, MlGbdt.predictProba mIrisHist (#x iris), MlGbdt.predictProba mIrisExact (#x iris)));
      check ("High regAlpha and minSplitGain suppress splits to root leaves",
        allStumps);
      check ("earlyStoppingRounds stops before nEstimators when validation diverges",
        nTreesEs >= 1 andalso nTreesEs < 50);
      check ("earlyStoppingRounds with valFraction fits Iris cleanly",
        MlMetrics.accuracy {yTrue = #y iris, yPred = MlGbdt.predictClassifier mEsValFrac (#x iris), sampleWeight = NONE} >= 0.94)
    end

  fun testLambdaRank () =
    let
      val nGroups = 4
      val gSize = 8
      val n = nGroups * gSize
      val xRows =
        List.concat (List.tabulate (n, fn i =>
          let
            val r = Real.fromInt (i mod gSize)
            val f0 = r * 0.5
            val f1 = Real.fromInt ((i * 3) mod 5) * 0.2
          in [f0, f1] end))
      val yVals = List.tabulate (n, fn i => Real.fromInt ((i mod gSize) div 2))
      val x = Tensor.fromList TensorDtype.f64 ([n, 2], xRows)
      val y = Tensor.fromList TensorDtype.f64 ([n], yVals)
      val groups = Vector.tabulate (nGroups, fn _ => gSize)
      val d0 = MlGbdt.defaultConfig
      val cfg = withCfg d0 {nEst = 25, lr = 0.2, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w88}
      val ranker = MlGbdt.fitRanker cfg {x = x, y = y, groups = groups}
      val scores = MlGbdt.predictRanker ranker x
      fun avgNdcg q =
        if q >= nGroups then 0.0
        else
          let
            val off = q * gSize
            val rSlice = Tensor.Range {start = SOME off, stop = SOME (off + gSize), step = NONE}
            val yQ = Tensor.slice (y, [rSlice])
            val sQ = Tensor.slice (scores, [rSlice])
          in
            MlMetrics.ndcgScore {k = NONE, yTrue = yQ, yScore = sQ} + avgNdcg (q + 1)
          end
      val meanNdcg = avgNdcg 0 / Real.fromInt nGroups
    in
      check ("LambdaRank achieves high mean NDCG across query groups",
        meanNdcg >= 0.95)
    end

  fun testFromSpecAndBombs () =
    let
      val iris = MlDataset.loadIris ()
      val d0 = MlGbdt.defaultConfig
      val cfg = withCfg d0 {nEst = 8, lr = 0.15, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 32}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w3}
      val mC = MlGbdt.fitClassifier cfg (#x iris, #y iris)
      val specC = MlGbdt.classifierTrees mC
      val mC2 = MlGbdt.fromClassifierSpec specC

      val xR = Tensor.fromList TensorDtype.f64 ([6, 2], [0.0, 1.0, 1.0, 2.0, 2.0, 3.0, 3.0, 4.0, 4.0, 5.0, 5.0, 6.0])
      val yR = Tensor.fromList TensorDtype.f64 ([6], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val mR = MlGbdt.fitRegressor {config = cfg, loss = MlGbdt.SquaredError} (xR, yR)
      val specR = MlGbdt.regressorTrees mR
      val mR2 = MlGbdt.fromRegressorSpec specR

      fun mkLeaf v : MlGbdt.tree_node = {
        feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
        leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = v
      }
      val cyclicTree : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 0, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 0, rightChild = 1, gain = 1.0, cover = 2.0, value = 0.0},
        mkLeaf 1.0
      ]}
      val dagTree : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 0, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 1, rightChild = 2, gain = 1.0, cover = 2.0, value = 0.0},
        {feature = 0, threshold = 0.2, catLeft = NONE, defaultLeft = false,
         leftChild = 2, rightChild = 3, gain = 0.5, cover = 1.0, value = 0.0},
        mkLeaf 0.0,
        mkLeaf 1.0
      ]}
      val nanTree : MlGbdt.gbdt_tree = {nodes = Vector.fromList [mkLeaf (0.0 / 0.0)]}
      val deepNodes = Vector.tabulate (133, fn i =>
        if i >= 66 then mkLeaf 0.0
        else {feature = 0, threshold = 0.0, catLeft = NONE, defaultLeft = false,
              leftChild = i + 1, rightChild = 67 + i, gain = 0.1, cover = 1.0, value = 0.0})
      val cls2 = Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])
    in
      check ("fromClassifierSpec and fromRegressorSpec round-trip predictions exactly",
        tensorApprox (1.0e~12, MlGbdt.predictProba mC (#x iris), MlGbdt.predictProba mC2 (#x iris))
        andalso tensorApprox (1.0e~12, MlGbdt.predictRegressor mR xR, MlGbdt.predictRegressor mR2 xR));
      Expect.raises ("cyclic tree raises InvalidInput",
        isMlErr MlError.InvalidInput,
        fn () => MlGbdt.fromRegressorSpec {
          baseScore = 0.0, trees = Vector.fromList [cyclicTree], nFeatures = 2,
          learningRate = 0.1, loss = MlGbdt.SquaredError
        });
      Expect.raises ("shared DAG tree raises InvalidInput",
        isMlErr MlError.InvalidInput,
        fn () => MlGbdt.fromRegressorSpec {
          baseScore = 0.0, trees = Vector.fromList [dagTree], nFeatures = 2,
          learningRate = 0.1, loss = MlGbdt.SquaredError
        });
      Expect.raises ("NaN leaf value raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGbdt.fromClassifierSpec {
          classes = cls2, baseScores = Vector.fromList [0.0],
          trees = Vector.fromList [nanTree], nFeatures = 2, learningRate = 0.1
        });
      Expect.raises ("tree depth > maxTreeDepth raises LimitExceeded",
        isMlErr MlError.LimitExceeded,
        fn () => MlGbdt.fromRegressorSpec {
          baseScore = 0.0, trees = Vector.fromList [{nodes = deepNodes}], nFeatures = 2,
          learningRate = 0.1, loss = MlGbdt.SquaredError
        });
      Expect.raises ("nFeatures > maxFeatures raises LimitExceeded",
        isMlErr MlError.LimitExceeded,
        fn () => MlGbdt.fromRegressorSpec {
          baseScore = 0.0, trees = Vector.fromList [{nodes = Vector.fromList [mkLeaf 0.0]}],
          nFeatures = 2000000, learningRate = 0.1, loss = MlGbdt.SquaredError
        })
    end

  fun testPipeAdapters () =
    let
      val iris = MlDataset.loadIris ()
      val d0 = MlGbdt.defaultConfig
      val cfg = withCfg d0 {nEst = 20, lr = 0.15, depth = 4, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 64}, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w42}
      val pipeC = MlGbdt.asClassifier cfg
      val fittedC = #fit pipeC (#x iris, #y iris, NONE)
      val acc = MlMetrics.accuracy {yTrue = #y iris, yPred = #predict fittedC (#x iris), sampleWeight = NONE}

      val reg = MlDataset.makeFriedman1 {nSamples = 80, nFeatures = 5, noise = 0.1, seed = 0w9}
      val pipeR = MlGbdt.asRegressor {config = cfg, loss = MlGbdt.SquaredError}
      val fittedR = #fit pipeR (#x reg, #y reg, NONE)
      val r2 = MlMetrics.r2 {yTrue = #y reg, yPred = #predict fittedR (#x reg), sampleWeight = NONE}
    in
      check ("MlPipe.asClassifier integrates cleanly with predictProba and decisionFunction",
        acc >= 0.96
        andalso Option.isSome (#predictProba fittedC)
        andalso Option.isSome (#decisionFunction fittedC));
      check ("MlPipe.asRegressor integrates cleanly",
        r2 >= 0.85)
    end

  fun testAuditRegressions () =
    let
      val d0 = MlGbdt.defaultConfig
      val nan = 0.0 / 0.0

      (* 1. Small-scale targets (y ~ 1e-7) must still split cleanly *)
      val xTiny = Tensor.fromList TensorDtype.f64 ([6, 1], [1.0, 2.0, 3.0, 7.0, 8.0, 9.0])
      val yTiny = Tensor.fromList TensorDtype.f64 ([6], [1.0e~7, 1.0e~7, 1.0e~7, 5.0e~7, 5.0e~7, 5.0e~7])
      val cfgTiny = withCfg d0 {nEst = 15, lr = 0.3, depth = 2, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
      val mTiny = MlGbdt.fitRegressor {config = cfgTiny, loss = MlGbdt.SquaredError} (xTiny, yTiny)
      val pTiny = MlGbdt.predictRegressor mTiny xTiny

      (* 2. Early stopping truncates to bestRound + 1 even when nEst reached before patience *)
      val xTr = Tensor.fromList TensorDtype.f64 ([10, 1], List.tabulate (10, Real.fromInt))
      val yTr = Tensor.fromList TensorDtype.f64 ([10], List.tabulate (10, Real.fromInt))
      val xVa = Tensor.fromList TensorDtype.f64 ([6, 1], List.tabulate (6, Real.fromInt))
      val yVa = Tensor.fromList TensorDtype.f64 ([6], List.tabulate (6, fn i => 5.0 - Real.fromInt i))
      val cfgEsTrunc = withCfg d0 {nEst = 4, lr = 0.4, depth = 2, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = SOME 10, seed = 0w1}
      val mEsTrunc = MlGbdt.fitRegressorWeighted {config = cfgEsTrunc, loss = MlGbdt.SquaredError}
        {x = xTr, y = yTr, sampleWeight = NONE, evalSet = SOME (xVa, yVa)}
      val nTreesTrunc = Vector.length (#trees (MlGbdt.regressorTrees mEsTrunc))

      (* 3. AbsoluteError + monotonicConstraints on large-scale targets [0..100] (depth 3) *)
      val xMono = Tensor.fromList TensorDtype.f64 ([12, 1],
        List.tabulate (12, fn i => Real.fromInt i))
      val yMono = Tensor.fromList TensorDtype.f64 ([12],
        List.tabulate (12, fn i => 10.0 * Real.fromInt i))
      val cfgMonoL1 = withCfg d0 {nEst = 15, lr = 0.5, depth = 3, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = SOME (Vector.fromList [1]), inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w2}
      val mMonoL1 = MlGbdt.fitRegressor {config = cfgMonoL1, loss = MlGbdt.AbsoluteError} (xMono, yMono)
      val pMonoL1 = MlGbdt.predictRegressor mMonoL1 xMono
      val monoL1NonDec =
        let
          fun lp i =
            if i >= 12 then true
            else Tensor.get (pMonoL1, [i]) >= Tensor.get (pMonoL1, [i - 1]) - 1.0e~12 andalso lp (i + 1)
        in lp 1 end

      (* 4. Multi-category (kCats = 2) categorical split separating {0, 1} from NaN in 1 stump *)
      val xCatNan = Tensor.fromList TensorDtype.f64 ([9, 1], [0.0, 0.0, 0.0, 1.0, 1.0, 1.0, nan, nan, nan])
      val yCatNan = Tensor.fromList TensorDtype.f64 ([9], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 10.0, 10.0, 10.0])
      val cfgCatStump = withCfg d0 {nEst = 1, lr = 1.0, depth = 1, growth = MlGbdt.DepthWise,
        split = MlGbdt.Hist {maxBins = 16}, mono = NONE, inter = NONE, cats = [0],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w3}
      val mCatNan = MlGbdt.fitRegressor {config = cfgCatStump, loss = MlGbdt.SquaredError} (xCatNan, yCatNan)
      val pCatNan = MlGbdt.predictRegressor mCatNan (Tensor.fromList TensorDtype.f64 ([3, 1], [0.0, 1.0, nan]))

      (* 5. Tiny sample weights (1e-15) yield unbiased baseScore; extreme features avoid overflow *)
      val wTiny = Tensor.full TensorDtype.f64 ([4], 1.0e~15)
      val xExt = Tensor.fromList TensorDtype.f64 ([4, 1], [~1.0e308, ~0.5e308, 0.5e308, 1.0e308])
      val yExt = Tensor.fromList TensorDtype.f64 ([4], [10.0, 10.0, 30.0, 30.0])
      val cfgExt = withCfg d0 {nEst = 2, lr = 0.2, depth = 1, growth = MlGbdt.DepthWise,
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w4}
      val mTinyW = MlGbdt.fitRegressorWeighted {config = cfgExt, loss = MlGbdt.SquaredError}
        {x = xExt, y = yExt, sampleWeight = SOME wTiny, evalSet = NONE}
      val bsTinyW = #baseScore (MlGbdt.regressorTrees mTinyW)

      (* 6. LeafWise maxLeaves exceeding (maxNodes + 1) div 2 raises LimitExceeded *)
      val cfgTooManyLeaves = withCfg d0 {nEst = 1, lr = 0.1, depth = 4,
        growth = MlGbdt.LeafWise {maxLeaves = (#maxNodes MlError.defaultLimits div 2) + 2},
        split = MlGbdt.Exact, mono = NONE, inter = NONE, cats = [],
        sub = 1.0, cTree = 1.0, cLvl = 1.0, early = NONE, seed = 0w1}
    in
      check ("Small-scale targets (1e-7) split and predict accurately",
        approx (1.0e~8, Tensor.get (pTiny, [0]), 1.0e~7)
        andalso approx (1.0e~8, Tensor.get (pTiny, [5]), 5.0e~7));
      check ("Early stopping truncates to bestRound + 1 even when nEst finishes before patience",
        nTreesTrunc = 1);
      check ("AbsoluteError with monotonic constraint reaches full [0..110] scale monotonically",
        monoL1NonDec
        andalso Tensor.get (pMonoL1, [0]) < 15.0
        andalso Tensor.get (pMonoL1, [11]) > 95.0);
      check ("Categorical depth-1 stump splits multi-category {0,1} vs NaN cleanly",
        Tensor.get (pCatNan, [0]) < 2.0
        andalso Tensor.get (pCatNan, [1]) < 2.0
        andalso Tensor.get (pCatNan, [2]) > 7.0);
      check ("Tiny sample weights (1e-15) keep exact baseScore and extreme features stay finite",
        approx (1.0e~10, bsTinyW, 20.0)
        andalso Real.isFinite (Tensor.get (MlGbdt.predictRegressor mTinyW xExt, [0])));
      Expect.raises ("LeafWise maxLeaves > (maxNodes + 1) div 2 raises LimitExceeded",
        isMlErr MlError.LimitExceeded,
        fn () => MlGbdt.fitRegressor {config = cfgTooManyLeaves, loss = MlGbdt.SquaredError} (xExt, yExt))
    end

  val tests =
    Test.describe "ml/gbdt"
      [Test.it "validation-and-errors" testValidationAndErrors,
       Test.it "classifier-binary-and-multiclass" testClassifierBinaryAndMulticlass,
       Test.it "regression-losses" testRegressionLosses,
       Test.it "native-nan-routing" testNativeNanRouting,
       Test.it "native-categorical-splits" testNativeCategoricalSplits,
       Test.it "monotonic-constraints" testMonotonicConstraints,
       Test.it "interaction-constraints" testInteractionConstraints,
       Test.it "subsample-and-early-stopping" testSubsampleAndEarlyStopping,
       Test.it "lambdarank" testLambdaRank,
       Test.it "from-spec-and-bombs" testFromSpecAndBombs,
       Test.it "mlpipe-adapters" testPipeAdapters,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlGbdtTestsMain =
  Main (struct val name = "ml/gbdt" val tests = MlGbdtTests.tests end)
val () = MlGbdtTestsMain.main ()
