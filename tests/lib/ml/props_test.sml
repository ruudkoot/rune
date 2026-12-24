(* libraries: test/unit test/property collections random tensor sparse math/float math/stats ml *)
(* QuickCheck algebraic laws and invariance properties for lib/ml:
   1. Preprocessing round-trip invertibility (inverseTransform o transform = id)
      across StandardScaler, MinMaxScaler, RobustScaler, MaxAbsScaler (dense &
      sparse), and PowerTransformer (YeoJohnson & BoxCox).
   2. KMeans Elkan triangle-inequality acceleration bit-identical parity with
      Lloyd's algorithm and monotonically non-increasing inertia across steps.
   3. GaussianMixture EM log-likelihood monotonicity, row probability
      conservation (sum = 1.0), and BIC/AIC ordering.
   4. PCA orthonormal components (V V^T = I_k) and total variance conservation.
   5. Deterministic Word64 seed reproducibility across RandomForest, HistGbdt,
      KMeans, IsolationForest, Tsne, Umap, and BayesSearchCV.
   6. Algebraic invariants across MlPreproc, MlNeighbors, and MlMetrics:
      cdist symmetry and triangle inequality, k-NN Brute/KdTree/BallTree parity,
      rocAuc invariance under strictly monotonic score transforms, and
      silhouetteScore boundedness in [-1, 1]. *)
structure MlPropsTests =
struct
  fun runProp (name : string, cases : int, smallScope : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = smallScope
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.abs b)

  fun f64BitEq (a : Tensor.f64, b : Tensor.f64) : bool =
    let
      val va = Tensor.toRealVector (Tensor.contiguous a)
      val vb = Tensor.toRealVector (Tensor.contiguous b)
      val na = RealVector.length va
      fun lp i =
        if i >= na then true
        else Real.== (RealVector.sub (va, i), RealVector.sub (vb, i)) andalso lp (i + 1)
    in
      Tensor.shape a = Tensor.shape b andalso lp 0
    end

  fun paramValEq (MlHpo.ParamInt a, MlHpo.ParamInt b) = a = b
    | paramValEq (MlHpo.ParamReal a, MlHpo.ParamReal b) = Real.== (a, b)
    | paramValEq (MlHpo.ParamBool a, MlHpo.ParamBool b) = a = b
    | paramValEq (MlHpo.ParamStr a, MlHpo.ParamStr b) = a = b
    | paramValEq _ = false

  fun paramRowEq (r1 : MlHpo.param_row, r2 : MlHpo.param_row) : bool =
    List.length r1 = List.length r2
    andalso ListPair.all (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso paramValEq (v1, v2)) (r1, r2)

  fun makeRandomDense (seed : Word64.word, n : int, p : int, low : real, high : real) : Tensor.f64 =
    let
      val (t, _) = Tensor.randUniform {low = low, high = high} [n, p] (Random.fromSeed seed)
    in
      t
    end

  (* Law 1: Preprocessing inverseTransform o transform = id *)
  fun lawPreprocInverseTransform () =
    let
      val gen = Gen.triple (Gen.intRange (6, 18), Gen.intRange (1, 4), Gen.intRange (1, 100000))
      fun show (n, p, seed) =
        "n=" ^ Int.toString n ^ " p=" ^ Int.toString p ^ " seed=" ^ Int.toString seed
    in
      runProp ("ml-preproc-inverse-transform", 30, 8,
        Prop.forAllGen (gen, show) (fn (n, p, seed) =>
          let
            val wSeed = Word64.fromInt seed
            val xGen = makeRandomDense (wSeed, n, p, ~12.0, 12.0)
            val xPos = makeRandomDense (wSeed + 0w17, n, p, 0.25, 18.0)

            (* StandardScaler *)
            val withMean = (seed mod 2) = 0
            val withStd = ((seed div 2) mod 2) = 0
            val ss = MlPreproc.fitStandardScaler {withMean = withMean, withStd = withStd} xGen
            val xSsInv = MlPreproc.inverseTransformStandardScaler ss (MlPreproc.transformStandardScaler ss xGen)
            val ssOk = Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xGen, xSsInv)

            (* MinMaxScaler *)
            val lo = Real.fromInt ((seed mod 7) - 3)
            val hi = lo + 1.0 + Real.fromInt ((seed div 7) mod 5)
            val mm = MlPreproc.fitMinMaxScaler {featureRange = (lo, hi)} xGen
            val xMmInv = MlPreproc.inverseTransformMinMaxScaler mm (MlPreproc.transformMinMaxScaler mm xGen)
            val mmOk = Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xGen, xMmInv)

            (* RobustScaler *)
            val rs = MlPreproc.fitRobustScaler {
              withCentering = withMean, withScaling = withStd, quantileRange = (20.0, 80.0)
            } xGen
            val xRsInv = MlPreproc.inverseTransformRobustScaler rs (MlPreproc.transformRobustScaler rs xGen)
            val rsOk = Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xGen, xRsInv)

            (* MaxAbsScaler dense & sparse *)
            val maD = MlPreproc.fitMaxAbsScaler (MlMatrix.Dense xGen)
            val xMaDInv = MlMatrix.toDense
              (MlPreproc.inverseTransformMaxAbsScaler maD
                (MlPreproc.transformMaxAbsScaler maD (MlMatrix.Dense xGen)))
            val maDOk = Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xGen, xMaDInv)

            val sp = SparseMat.fromTensor {tol = 0.0} xGen
            val maS = MlPreproc.fitMaxAbsScaler (MlMatrix.Sparse sp)
            val xMaSInv = MlMatrix.toDense
              (MlPreproc.inverseTransformMaxAbsScaler maS
                (MlPreproc.transformMaxAbsScaler maS (MlMatrix.Sparse sp)))
            val maSOk = Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xGen, xMaSInv)

            (* PowerTransformer YeoJohnson & BoxCox *)
            val stdz = (seed mod 3) <> 0
            val ptYj = MlPreproc.fitPowerTransformer {method = MlPreproc.YeoJohnson, standardize = stdz} xGen
            val xYjInv = MlPreproc.inverseTransformPowerTransformer ptYj (MlPreproc.transformPowerTransformer ptYj xGen)
            val yjOk = Tensor.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (xGen, xYjInv)

            val ptBc = MlPreproc.fitPowerTransformer {method = MlPreproc.BoxCox, standardize = stdz} xPos
            val xBcInv = MlPreproc.inverseTransformPowerTransformer ptBc (MlPreproc.transformPowerTransformer ptBc xPos)
            val bcOk = Tensor.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (xPos, xBcInv)
          in
            Prop.holds (ssOk andalso mmOk andalso rsOk andalso maDOk andalso maSOk andalso yjOk andalso bcOk)
          end))
    end

  (* Law 2: KMeans Elkan == Lloyd bit-identical parity and monotonically non-increasing inertia *)
  fun lawKMeansElkanLloydAndInertia () =
    let
      val gen = Gen.triple (Gen.intRange (2, 5), Gen.intRange (2, 5), Gen.intRange (1, 100000))
      fun show (k, p, seed) =
        "k=" ^ Int.toString k ^ " p=" ^ Int.toString p ^ " seed=" ^ Int.toString seed
    in
      runProp ("ml-kmeans-elkan-lloyd-monotone", 24, 6,
        Prop.forAllGen (gen, show) (fn (k, p, seed) =>
          let
            val wSeed = Word64.fromInt seed
            val n = k * 8 + 4
            val {x, ...} = MlDataset.makeBlobs {
              nSamples = n, nFeatures = p, centers = k, clusterStd = 0.85, seed = wSeed
            }
            val initMode = if (seed mod 2) = 0 then MlCluster.KMeansPlusPlus else MlCluster.RandomInit
            val cfgL : MlCluster.kmeans_config = {
              nClusters = k, init = initMode, algo = MlCluster.Lloyd,
              nInit = 2, maxIter = 50, tol = 1.0e~6, seed = wSeed + 0w3
            }
            val cfgE : MlCluster.kmeans_config = {
              nClusters = k, init = initMode, algo = MlCluster.Elkan,
              nInit = 2, maxIter = 50, tol = 1.0e~6, seed = wSeed + 0w3
            }
            val infoL = MlCluster.kmeansInfo (MlCluster.fitKMeans cfgL x)
            val infoE = MlCluster.kmeansInfo (MlCluster.fitKMeans cfgE x)

            val bitParity =
              Tensor.toList (#labels infoL) = Tensor.toList (#labels infoE)
              andalso #nIter infoL = #nIter infoE
              andalso Real.== (#inertia infoL, #inertia infoE)
              andalso f64BitEq (#centers infoL, #centers infoE)

            fun inertiaAt (algo : MlCluster.kmeans_algo, it : int) : real =
              #inertia (MlCluster.kmeansInfo (MlCluster.fitKMeans {
                nClusters = k, init = initMode, algo = algo,
                nInit = 1, maxIter = it, tol = 0.0, seed = wSeed + 0w9
              } x))

            val iters = [1, 2, 3, 5, 10, 20]
            val inertsE = List.map (fn it => inertiaAt (MlCluster.Elkan, it)) iters
            val inertsL = List.map (fn it => inertiaAt (MlCluster.Lloyd, it)) iters

            fun isNonInc [] = true
              | isNonInc [_] = true
              | isNonInc (a :: b :: rest) = b <= a + 1.0e~12 andalso isNonInc (b :: rest)

            val stepParity =
              ListPair.all (fn (a, b) => Real.== (a, b)) (inertsE, inertsL)
          in
            Prop.holds (bitParity andalso stepParity andalso isNonInc inertsE)
          end))
    end

  (* Law 3: GaussianMixture EM monotonic LL, row proba sum = 1.0, and BIC/AIC ordering *)
  fun lawGmmEmMonotoneAndInfoCriteria () =
    let
      val gen = Gen.pair (Gen.intRange (0, 3), Gen.intRange (1, 100000))
      fun show (cIdx, seed) =
        "covType=" ^ Int.toString cIdx ^ " seed=" ^ Int.toString seed
      fun covOf idx =
        case idx of
          0 => MlCluster.FullCov
        | 1 => MlCluster.TiedCov
        | 2 => MlCluster.DiagCov
        | _ => MlCluster.SphericalCov
    in
      runProp ("ml-gmm-em-monotone-bic-aic", 20, 4,
        Prop.forAllGen (gen, show) (fn (cIdx, seed) =>
          let
            val ct = covOf cIdx
            val wSeed = Word64.fromInt seed
            val n = 60
            val p = 3
            val {x, ...} = MlDataset.makeBlobs {
              nSamples = n, nFeatures = p, centers = 3, clusterStd = 0.45, seed = wSeed
            }
            fun fitAt (k : int, it : int) =
              MlCluster.fitGmm {
                nComponents = k, covType = ct, regCovar = 1.0e~6,
                tol = 0.0, maxIter = it, nInit = 1, seed = wSeed + 0w5
              } x

            val m1 = fitAt (3, 1)
            val m4 = fitAt (3, 4)
            val m12 = fitAt (3, 12)
            val m25 = fitAt (3, 25)
            val lls = [MlCluster.scoreGmm m1 x, MlCluster.scoreGmm m4 x,
                       MlCluster.scoreGmm m12 x, MlCluster.scoreGmm m25 x]
            fun isNonDec [] = true
              | isNonDec [_] = true
              | isNonDec (a :: b :: rest) = b >= a - 1.0e~10 andalso isNonDec (b :: rest)

            val probs = MlCluster.predictProbaGmm m25 x
            val rowSums = Tensor.sum {axes = SOME [1], keepdims = false} probs
            val probaSumOk =
              Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                (rowSums, Tensor.ones TensorDtype.f64 [n])
            val probaBoundsOk =
              List.all (fn v => Real.isFinite v andalso v >= ~1.0e~15 andalso v <= 1.0 + 1.0e~15)
                (Tensor.toList probs)

            val mK1 = MlCluster.fitGmm {
              nComponents = 1, covType = ct, regCovar = 1.0e~6,
              tol = 1.0e~6, maxIter = 50, nInit = 1, seed = wSeed + 0w5
            } x
            val mK3 = MlCluster.fitGmm {
              nComponents = 3, covType = ct, regCovar = 1.0e~6,
              tol = 1.0e~6, maxIter = 50, nInit = 1, seed = wSeed + 0w5
            } x
            val bic1 = MlCluster.gmmBic mK1 x
            val aic1 = MlCluster.gmmAic mK1 x
            val bic3 = MlCluster.gmmBic mK3 x
            val aic3 = MlCluster.gmmAic mK3 x
            (* Because n = 60 >= 8 (ln 60 > 2), BIC penalty exceeds AIC penalty for any parameter count >= 1 *)
            val icOrderingOk =
              bic1 > aic1 andalso bic3 > aic3 andalso bic3 < bic1 andalso aic3 < aic1
          in
            Prop.holds (isNonDec lls andalso probaSumOk andalso probaBoundsOk andalso icOrderingOk)
          end))
    end

  (* Law 4: PCA orthogonal components V V^T = I_k and total variance conservation *)
  fun lawPcaOrthogonalityAndVariance () =
    let
      val gen = Gen.triple (Gen.intRange (2, 6), Gen.intRange (1, 5), Gen.intRange (1, 100000))
      fun show (p, kRaw, seed) =
        "p=" ^ Int.toString p ^ " kRaw=" ^ Int.toString kRaw ^ " seed=" ^ Int.toString seed
    in
      runProp ("ml-pca-orthogonality-variance", 30, 8,
        Prop.forAllGen (gen, show) (fn (p, kRaw, seed) =>
          let
            val k = Int.min (kRaw, p)
            val n = p + 10 + (seed mod 10)
            val x = makeRandomDense (Word64.fromInt seed, n, p, ~5.0, 5.0)
            val solver = if (seed mod 2) = 0 then MlDimReduce.FullSvd else MlDimReduce.AutoSvd
            val whiten = (seed mod 3) = 0

            val mFull = MlDimReduce.fitPca {
              nComponents = SOME p, svdSolver = solver, whiten = whiten, iteratedPower = 4, seed = Word64.fromInt seed
            } x
            val infoFull = MlDimReduce.pcaInfo mFull
            val compsFull = #components infoFull (* [p, p] *)
            val vvtFull = Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = 1.0, a = compsFull, b = compsFull, beta = 0.0, c = NONE
            }
            val vtvFull = Blas.gemm {
              transA = Blas.Trans, transB = Blas.NoTrans,
              alpha = 1.0, a = compsFull, b = compsFull, beta = 0.0, c = NONE
            }
            val eyeP = Tensor.identity TensorDtype.f64 p
            val orthoFullOk =
              Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (vvtFull, eyeP)
              andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (vtvFull, eyeP)

            val colVars = Tensor.variance {axes = SOME [0], keepdims = false, ddof = 1} x
            val totalVar = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} colVars)
            val sumExpVar = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (#explainedVariance infoFull))
            val sumEvr = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (#explainedVarianceRatio infoFull))
            val reconFull = MlDimReduce.inverseTransformPca mFull (MlDimReduce.transformPca mFull x)
            val reconFullOk = Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (x, reconFull)

            (* Truncated rank-k PCA variance conservation: explained + residual = total *)
            val mK = MlDimReduce.fitPca {
              nComponents = SOME k, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 4, seed = Word64.fromInt seed
            } x
            val infoK = MlDimReduce.pcaInfo mK
            val compsK = #components infoK (* [k, p] *)
            val vvtK = Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = 1.0, a = compsK, b = compsK, beta = 0.0, c = NONE
            }
            val orthoKOk =
              Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                (vvtK, Tensor.identity TensorDtype.f64 k)
            val xHat = MlDimReduce.inverseTransformPca mK (MlDimReduce.transformPca mK x)
            val diff = Tensor.sub (x, xHat)
            val residualVar =
              Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (diff, diff)))
              / Real.fromInt (n - 1)
            val explainedK = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (#explainedVariance infoK))
            val evList = Tensor.toList (#explainedVariance infoK)
            fun nonInc [] = true
              | nonInc [_] = true
              | nonInc (a :: b :: rest) = b <= a + 1.0e~12 andalso a >= ~1.0e~12 andalso nonInc (b :: rest)
          in
            Prop.holds (
              orthoFullOk andalso orthoKOk andalso reconFullOk
              andalso relApprox (1.0e~10, sumExpVar, totalVar)
              andalso approx (1.0e~10, sumEvr, 1.0)
              andalso relApprox (1.0e~10, explainedK + residualVar, totalVar)
              andalso nonInc evList
            )
          end))
    end

  (* Law 5: Random seed determinism across randomized ML algorithms *)
  fun lawRandomSeedDeterminism () =
    let
      val gen = Gen.word64
      fun show w = "seed=" ^ Word64.toString w
    in
      runProp ("ml-random-seed-determinism", 8, 0,
        Prop.forAllGen (gen, show) (fn seed =>
          let
            val regData = MlDataset.makeFriedman1 {nSamples = 30, nFeatures = 5, noise = 0.2, seed = 0w11}
            val xR = #x regData
            val yR = #y regData
            val blobData = MlDataset.makeBlobs {nSamples = 36, nFeatures = 4, centers = 3, clusterStd = 0.7, seed = 0w29}
            val xC = #x blobData
            val yC = #y blobData

            (* RandomForest *)
            val rfCfg : MlTree.forest_config = {
              nEstimators = 10,
              tree = {
                maxDepth = SOME 4, minSamplesSplit = 2, minSamplesLeaf = 1,
                minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
                minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = seed
              },
              bootstrap = true, oobScore = false, maxSamples = SOME 0.8
            }
            val rf1 = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = rfCfg} (xC, yC)
            val rf2 = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = rfCfg} (xC, yC)
            val rfOk =
              f64BitEq (MlTree.predictProbaRf rf1 xC, MlTree.predictProbaRf rf2 xC)
              andalso Tensor.toList (MlTree.predictRfClassifier rf1 xC) = Tensor.toList (MlTree.predictRfClassifier rf2 xC)

            (* HistGbdt with subsampling & column subsampling *)
            val d0 = MlGbdt.defaultConfig
            val gbdtCfg : MlGbdt.config = {
              nEstimators = 8, learningRate = 0.15, maxDepth = 3,
              growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Hist {maxBins = 32},
              minChildWeight = #minChildWeight d0, minSamplesLeaf = 2,
              regLambda = #regLambda d0, regAlpha = #regAlpha d0, minSplitGain = #minSplitGain d0,
              subsample = 0.75, colsampleByTree = 0.75, colsampleByLevel = 0.8,
              categoricalFeatures = [], monotonicConstraints = NONE,
              interactionConstraints = NONE, earlyStoppingRounds = NONE,
              valFraction = 0.1, seed = seed
            }
            val gb1 = MlGbdt.fitRegressor {config = gbdtCfg, loss = MlGbdt.SquaredError} (xR, yR)
            val gb2 = MlGbdt.fitRegressor {config = gbdtCfg, loss = MlGbdt.SquaredError} (xR, yR)
            val gbOk = f64BitEq (MlGbdt.predictRegressor gb1 xR, MlGbdt.predictRegressor gb2 xR)

            (* KMeans *)
            val kmCfg : MlCluster.kmeans_config = {
              nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
              nInit = 3, maxIter = 40, tol = 1.0e~5, seed = seed
            }
            val km1 = MlCluster.kmeansInfo (MlCluster.fitKMeans kmCfg xC)
            val km2 = MlCluster.kmeansInfo (MlCluster.fitKMeans kmCfg xC)
            val kmOk =
              Tensor.toList (#labels km1) = Tensor.toList (#labels km2)
              andalso f64BitEq (#centers km1, #centers km2)
              andalso Real.== (#inertia km1, #inertia km2)

            (* IsolationForest *)
            val ifCfg : MlAnomaly.iforest_config = {
              nEstimators = 15, maxSamples = SOME 24, contamination = SOME 0.1,
              maxFeatures = 0.75, bootstrap = true, seed = seed
            }
            val if1 = MlAnomaly.fitIForest ifCfg xC
            val if2 = MlAnomaly.fitIForest ifCfg xC
            val ifOk =
              f64BitEq (MlAnomaly.scoreSamplesIForest if1 xC, MlAnomaly.scoreSamplesIForest if2 xC)
              andalso Tensor.toList (MlAnomaly.predictIForest if1 xC) = Tensor.toList (MlAnomaly.predictIForest if2 xC)

            (* Tsne (Exact & BarnesHut) *)
            val tsneCfg : MlDimReduce.tsne_config = {
              nComponents = 2, perplexity = 8.0, earlyExaggeration = 4.0,
              learningRate = 50.0, nIter = 30, method = MlDimReduce.BarnesHutTsne,
              angle = 0.5, init = "random", seed = seed
            }
            val ts1 = MlDimReduce.tsneEmbedding (MlDimReduce.fitTsne tsneCfg xC)
            val ts2 = MlDimReduce.tsneEmbedding (MlDimReduce.fitTsne tsneCfg xC)
            val tsneOk = f64BitEq (ts1, ts2)

            (* Umap *)
            val umapCfg : MlDimReduce.umap_config = {
              nNeighbors = 6, nComponents = 2, minDist = 0.1, spread = 1.0,
              nEpochs = 25, learningRate = 1.0, negativeSampleRate = 3,
              metric = MlNeighbors.MetricEuclidean, seed = seed
            }
            val um1 = MlDimReduce.fitUmap umapCfg xC
            val um2 = MlDimReduce.fitUmap umapCfg xC
            val umOk =
              f64BitEq (MlDimReduce.umapEmbedding um1, MlDimReduce.umapEmbedding um2)
              andalso f64BitEq (MlDimReduce.transformUmap um1 xC, MlDimReduce.transformUmap um2 xC)

            (* BayesSearchCV *)
            val cvReg = MlSelect.kFold {nSamples = 30, nSplits = 3, shuffle = true, seed = 0w7}
            fun runBayes () = MlHpo.bayesSearchReg {
              buildEstimator = fn row =>
                let
                  val a =
                    case List.find (fn (k, _) => k = "alpha") row of
                      SOME (_, MlHpo.ParamReal v) => v
                    | _ => 1.0
                in
                  MlLinear.asRidge {alpha = a, fitIntercept = true, tol = 1.0e~6, maxIter = 200}
                end,
              paramDists = [("alpha", MlHpo.LogUniform (0.01, 10.0))],
              nIter = 5,
              nInitialPoints = 3,
              acq = MlHpo.AcqEi,
              x = xR,
              y = yR,
              sampleWeight = NONE,
              cv = cvReg,
              scorer = MlMetrics.r2Scorer,
              seed = seed
            }
            val bs1 = runBayes ()
            val bs2 = runBayes ()
            val bsOk =
              Real.== (#bestScore bs1, #bestScore bs2)
              andalso paramRowEq (#bestParams bs1, #bestParams bs2)
          in
            Prop.holds (rfOk andalso gbOk andalso kmOk andalso ifOk andalso tsneOk andalso umOk andalso bsOk)
          end))
    end

  (* Law 6: MlPreproc / MlNeighbors / MlMetrics algebraic invariants *)
  fun lawDistancesNeighborsAndMetrics () =
    let
      val gen = Gen.triple (Gen.intRange (8, 16), Gen.intRange (2, 5), Gen.intRange (1, 100000))
      fun show (n, p, seed) =
        "n=" ^ Int.toString n ^ " p=" ^ Int.toString p ^ " seed=" ^ Int.toString seed
    in
      runProp ("ml-distances-neighbors-metrics", 30, 6,
        Prop.forAllGen (gen, show) (fn (n, p, seed) =>
          let
            val wSeed = Word64.fromInt seed
            val x = makeRandomDense (wSeed, n, p, ~4.0, 4.0)
            val y = makeRandomDense (wSeed + 0w11, n - 2, p, ~4.0, 4.0)
            val z = makeRandomDense (wSeed + 0w23, n - 3, p, ~4.0, 4.0)

            fun checkMetric (tm : Tensor.dist_metric, nm : MlNeighbors.distance_metric) : bool =
              let
                val dxy = Tensor.cdist tm (x, y)
                val dyxT = Tensor.transpose2d (Tensor.cdist tm (y, x))
                val symOk = Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (dxy, dyxT)
                val nonNegOk = List.all (fn v => Real.isFinite v andalso v >= 0.0) (Tensor.toList dxy)

                val px = Tensor.pdist tm x
                val diagZeroOk =
                  List.all (fn i => approx (1.0e~12, Tensor.get (px, [i, i]), 0.0))
                    (List.tabulate (n, fn i => i))

                val dxz = Tensor.cdist tm (x, z)
                val dyz = Tensor.cdist tm (y, z)
                val triOk =
                  approx (0.0, 0.0, 0.0)
                  andalso Tensor.get (dxz, [0, 0]) <= Tensor.get (dxy, [0, 0]) + Tensor.get (dyz, [0, 0]) + 1.0e~11
                  andalso Tensor.get (dxz, [n - 1, n - 4]) <= Tensor.get (dxy, [n - 1, n - 3]) + Tensor.get (dyz, [n - 3, n - 4]) + 1.0e~11

                val kN = Int.min (4, n)
                val idxBrute = MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = nm, leafSize = 3} (MlMatrix.Dense x)
                val idxKd = MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = nm, leafSize = 3} (MlMatrix.Dense x)
                val idxBall = MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = nm, leafSize = 3} (MlMatrix.Dense x)
                val rB = MlNeighbors.kneighbors idxBrute {x = MlMatrix.Dense y, nNeighbors = kN}
                val rK = MlNeighbors.kneighbors idxKd {x = MlMatrix.Dense y, nNeighbors = kN}
                val rBa = MlNeighbors.kneighbors idxBall {x = MlMatrix.Dense y, nNeighbors = kN}
                val knnOk =
                  Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (#distances rB, #distances rK)
                  andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (#distances rB, #distances rBa)
              in
                symOk andalso nonNegOk andalso diagZeroOk andalso triOk andalso knnOk
              end

            val distOk =
              checkMetric (Tensor.DistEuclidean, MlNeighbors.MetricEuclidean)
              andalso checkMetric (Tensor.DistManhattan, MlNeighbors.MetricManhattan)
              andalso checkMetric (Tensor.DistChebyshev, MlNeighbors.MetricChebyshev)

            (* rocAuc monotonic score transform invariance *)
            val (sRaw, g1) = Tensor.randUniform {low = ~3.0, high = 3.0} [n] (Random.fromSeed (wSeed + 0w41))
            val (_, _) = (sRaw, g1)
            val yBin = Tensor.tabulate TensorDtype.i64 ([n], fn [i] =>
              if i < n div 2 then Int64.fromInt 0 else Int64.fromInt 1
            | _ => Int64.fromInt 0)
            val sTrans = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
              let val v = Tensor.get (sRaw, [i])
              in 2.5 * Math.exp (0.4 * v) + 0.3 * v - 1.0 end
            | _ => 0.0)
            val auc1 = MlMetrics.rocAuc {yTrue = yBin, yScore = sRaw}
            val auc2 = MlMetrics.rocAuc {yTrue = yBin, yScore = sTrans}
            val yFlip = Tensor.tabulate TensorDtype.i64 ([n], fn [i] =>
              Int64.fromInt (1 - Int64.toInt (Tensor.get (yBin, [i])))
            | _ => Int64.fromInt 0)
            val aucFlip = MlMetrics.rocAuc {yTrue = yFlip, yScore = Tensor.neg sRaw}
            val rocOk = approx (1.0e~12, auc1, auc2) andalso approx (1.0e~12, auc1, aucFlip)

            (* silhouetteScore in [-1, 1] *)
            val lbls = Tensor.tabulate TensorDtype.i64 ([n], fn [i] =>
              Int64.fromInt ((i + seed) mod 3)
            | _ => Int64.fromInt 0)
            val silEuc = MlMetrics.silhouetteScore {metric = Tensor.DistEuclidean, x = x, labels = lbls}
            val silMan = MlMetrics.silhouetteScore {metric = Tensor.DistManhattan, x = x, labels = lbls}
            val silCos = MlMetrics.silhouetteScore {metric = Tensor.DistCosine, x = x, labels = lbls}
            val silSamples = MlMetrics.silhouetteSamples {metric = Tensor.DistEuclidean, x = x, labels = lbls}
            val silOk =
              silEuc >= ~1.0 - 1.0e~12 andalso silEuc <= 1.0 + 1.0e~12
              andalso silMan >= ~1.0 - 1.0e~12 andalso silMan <= 1.0 + 1.0e~12
              andalso silCos >= ~1.0 - 1.0e~12 andalso silCos <= 1.0 + 1.0e~12
              andalso List.all (fn v => Real.isFinite v andalso v >= ~1.0 - 1.0e~12 andalso v <= 1.0 + 1.0e~12)
                        (Tensor.toList silSamples)
          in
            Prop.holds (distOk andalso rocOk andalso silOk)
          end))
    end

  val tests =
    Test.describe "ml/props"
      [Test.it "law-preproc-inverse-transform" lawPreprocInverseTransform,
       Test.it "law-kmeans-elkan-lloyd-inertia" lawKMeansElkanLloydAndInertia,
       Test.it "law-gmm-em-monotone-bic-aic" lawGmmEmMonotoneAndInfoCriteria,
       Test.it "law-pca-orthogonality-variance" lawPcaOrthogonalityAndVariance,
       Test.it "law-random-seed-determinism" lawRandomSeedDeterminism,
       Test.it "law-distances-neighbors-metrics" lawDistancesNeighborsAndMetrics]
end

structure MlPropsTestsMain =
  Main (struct val name = "ml/props" val tests = MlPropsTests.tests end)
val () = MlPropsTestsMain.main ()
