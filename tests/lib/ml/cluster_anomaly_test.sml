(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlCluster and MlAnomaly: Elkan/Lloyd parity, MiniBatchKMeans,
   FasterPAM KMedoids, DBSCAN, OPTICS, HDBSCAN (MST/condensed tree/EOM/Leaf/GLOSH),
   NN-chain Agglomerative + linkage/cutTree, GMM (Full/Tied/Diag/Spherical +
   BIC/AIC/fromGmmSpec), Variational BGMM, SpectralClustering, MeanShift,
   AffinityPropagation, BIRCH, IsolationForest, LOF, FastMCD EllipticEnvelope,
   OneClassSVM adapter, MlPipe adapters, and NonFiniteInput fast-fail checks. *)
structure MlClusterAnomalyTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun countEq (target : Int64.int, t : Tensor.i64) : int =
    List.foldl (fn (v, acc) => if v = target then acc + 1 else acc) 0 (Tensor.toList t)

  fun testKMeansLloydElkanAndMiniBatch () =
    let
      val {x, y, ...} = MlDataset.makeBlobs {nSamples = 90, nFeatures = 4, centers = 3, clusterStd = 0.5, seed = 0w11}
      val cfgLloyd : MlCluster.kmeans_config = {
        nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Lloyd,
        nInit = 3, maxIter = 100, tol = 1.0e~6, seed = 0w17
      }
      val cfgElkan : MlCluster.kmeans_config = {
        nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
        nInit = 3, maxIter = 100, tol = 1.0e~6, seed = 0w17
      }
      val mLloyd = MlCluster.fitKMeans cfgLloyd x
      val mElkan = MlCluster.fitKMeans cfgElkan x
      val infoL = MlCluster.kmeansInfo mLloyd
      val infoE = MlCluster.kmeansInfo mElkan
      val ari = MlMetrics.adjustedRandScore {labelsTrue = y, labelsPred = #labels infoL}
      val dists = MlCluster.transformKMeans mElkan x
      val pred = MlCluster.predictKMeans mElkan x
      val recon = MlCluster.fromKMeansSpec infoE
      val predRecon = MlCluster.predictKMeans recon x

      (* RandomInit parity too *)
      val mLloydRnd = MlCluster.fitKMeans {
        nClusters = 3, init = MlCluster.RandomInit, algo = MlCluster.Lloyd,
        nInit = 2, maxIter = 100, tol = 1.0e~6, seed = 0w99
      } x
      val mElkanRnd = MlCluster.fitKMeans {
        nClusters = 3, init = MlCluster.RandomInit, algo = MlCluster.Elkan,
        nInit = 2, maxIter = 100, tol = 1.0e~6, seed = 0w99
      } x

      (* MiniBatchKMeans & partialFit *)
      val mbModel = MlCluster.fitMiniBatchKMeans {
        nClusters = 3, batchSize = 30, maxIter = 80, tol = 1.0e~4,
        maxNoImprovement = 10, reassignmentRatio = 0.01, seed = 0w21
      } x
      val mbInfo = MlCluster.kmeansInfo mbModel
      val mbAri = MlMetrics.adjustedRandScore {labelsTrue = y, labelsPred = #labels mbInfo}
      val p1 = MlCluster.partialFitMiniBatchKMeans MlCluster.defaultMiniBatchConfig NONE
                 (Tensor.slice (x, [Tensor.Range {start = SOME 0, stop = SOME 45, step = NONE}, Tensor.All]))
      val p2 = MlCluster.partialFitMiniBatchKMeans MlCluster.defaultMiniBatchConfig (SOME p1)
                 (Tensor.slice (x, [Tensor.Range {start = SOME 45, stop = SOME 90, step = NONE}, Tensor.All]))
    in
      check ("Elkan == Lloyd labels (KMeans++)", Tensor.toList (#labels infoL) = Tensor.toList (#labels infoE));
      check ("Elkan == Lloyd centers (KMeans++)",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (#centers infoL, #centers infoE));
      check ("Elkan == Lloyd inertia (KMeans++)", approx (1.0e~10, #inertia infoL, #inertia infoE));
      check ("Elkan == Lloyd nIter (KMeans++)", #nIter infoL = #nIter infoE);
      check ("Elkan == Lloyd labels (RandomInit)",
        Tensor.toList (#labels (MlCluster.kmeansInfo mLloydRnd)) =
        Tensor.toList (#labels (MlCluster.kmeansInfo mElkanRnd)));
      check ("KMeans high ARI on blobs", ari > 0.95);
      check ("transformKMeans shape", Tensor.shape dists = [90, 3]);
      check ("predictKMeans matches fit labels", Tensor.toList pred = Tensor.toList (#labels infoE));
      check ("fromKMeansSpec predict parity", Tensor.toList predRecon = Tensor.toList pred);
      check ("kmeansCenters matches info",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlCluster.kmeansCenters mElkan, #centers infoE));
      check ("MiniBatchKMeans high ARI", mbAri > 0.9);
      check ("MiniBatch partialFit centers shape", Tensor.shape (MlCluster.kmeansCenters p2) = [8, 4])
    end

  fun testKMedoidsFasterPam () =
    let
      val {x, y, ...} = MlDataset.makeBlobs {nSamples = 60, nFeatures = 3, centers = 3, clusterStd = 0.45, seed = 0w31}
      val mPlus = MlCluster.fitKMedoids {
        nClusters = 3, metric = Tensor.DistEuclidean, init = MlCluster.KMedoidsPlusPlus, maxIter = 100, seed = 0w5
      } x
      val mBuild = MlCluster.fitKMedoids {
        nClusters = 3, metric = Tensor.DistManhattan, init = MlCluster.BuildInit, maxIter = 100, seed = 0w5
      } x
      val info = MlCluster.kmedoidsInfo mPlus
      val expectedMedoids = MlMatrix.takeRows (x, #medoidIndices info)
      val ari = MlMetrics.adjustedRandScore {labelsTrue = y, labelsPred = #labels info}
      val pred = MlCluster.predictKMedoids mPlus x
      val dists = MlCluster.transformKMedoids mPlus x
      val ariManh = MlMetrics.adjustedRandScore {labelsTrue = y, labelsPred = #labels (MlCluster.kmedoidsInfo mBuild)}
    in
      check ("KMedoids medoids match indexed rows",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (expectedMedoids, #medoids info));
      check ("KMedoids high ARI on blobs", ari > 0.95);
      check ("KMedoids BuildInit Manhattan high ARI", ariManh > 0.95);
      check ("KMedoids predict parity", Tensor.toList pred = Tensor.toList (#labels info));
      check ("KMedoids transform shape", Tensor.shape dists = [60, 3])
    end

  fun testDbscanOpticsHdbscan () =
    let
      val {x = xBlobs, y = yBlobs, ...} =
        MlDataset.makeBlobs {nSamples = 60, nFeatures = 4, centers = 3, clusterStd = 0.35, seed = 0w11}
      val outlier = Tensor.fromList TensorDtype.f64 ([1, 4], [25.0, 25.0, 25.0, 25.0])
      val xWithOut = Tensor.concat {axis = 0} [xBlobs, outlier]

      val dbRes = MlCluster.fitDbscan {
        eps = 1.8, minSamples = 4, metric = MlNeighbors.MetricEuclidean,
        algo = MlNeighbors.AutoAlgo, leafSize = 15
      } xWithOut
      val dbLbls = MlCluster.dbscanLabels dbRes
      val dbTrim = Tensor.slice (dbLbls, [Tensor.Range {start = SOME 0, stop = SOME 60, step = NONE}])
      val dbAri = MlMetrics.adjustedRandScore {labelsTrue = yBlobs, labelsPred = dbTrim}
      val lastLbl = List.nth (Tensor.toList dbLbls, 60)

      val optRes = MlCluster.fitOptics {
        minSamples = 4, maxEps = NONE, metric = MlNeighbors.MetricEuclidean,
        xi = 0.05, minClusterSize = SOME 8
      } xWithOut
      val optInfo = MlCluster.opticsInfo optRes

      val hdbEom = MlCluster.fitHdbscan {
        minClusterSize = 8, minSamples = SOME 4, metric = MlNeighbors.MetricEuclidean,
        clusterSelection = MlCluster.EomSelect, clusterSelectionEpsilon = 0.0,
        allowSingleCluster = false
      } xWithOut
      val hdbLeaf = MlCluster.fitHdbscan {
        minClusterSize = 8, minSamples = SOME 4, metric = MlNeighbors.MetricEuclidean,
        clusterSelection = MlCluster.LeafSelect, clusterSelectionEpsilon = 0.0,
        allowSingleCluster = false
      } xWithOut
      val hLbls = MlCluster.hdbscanLabels hdbEom
      val hTrim = Tensor.slice (hLbls, [Tensor.Range {start = SOME 0, stop = SOME 60, step = NONE}])
      val hAri = MlMetrics.adjustedRandScore {labelsTrue = yBlobs, labelsPred = hTrim}
      val glosh = MlCluster.outlierScores hdbEom
      val gloshList = Tensor.toList glosh
      val gloshOut = List.nth (gloshList, 60)
      val gloshInMean = List.foldl op+ 0.0 (List.take (gloshList, 60)) / 60.0
      val cTree = MlCluster.condensedTree hdbEom
      val sLink = MlCluster.hdbscanSingleLinkage hdbEom
    in
      check ("DBSCAN outlier labeled ~1", lastLbl = Int64.fromInt (~1));
      check ("DBSCAN high ARI on blobs", dbAri > 0.9);
      check ("DBSCAN core components non-empty", Tensor.dim (MlCluster.dbscanComponents dbRes, 0) > 30);
      check ("OPTICS ordering length", Tensor.size (#ordering optInfo) = 61);
      check ("OPTICS reachability length", Tensor.size (#reachability optInfo) = 61);
      check ("HDBSCAN EOM high ARI on blobs", hAri > 0.9);
      check ("HDBSCAN outlier GLOSH higher than inlier mean", gloshOut > gloshInMean);
      check ("HDBSCAN outlier labeled ~1", List.nth (Tensor.toList hLbls, 60) = Int64.fromInt (~1));
      check ("HDBSCAN condensedTree non-empty", Vector.length cTree > 0);
      check ("HDBSCAN singleLinkage shape", Tensor.shape sLink = [60, 4]);
      check ("HDBSCAN LeafSelect valid length", Tensor.size (MlCluster.hdbscanLabels hdbLeaf) = 61)
    end

  fun testAgglomerativeAndLinkage () =
    let
      (* Hand-verifiable 5-point dataset: {0,1} near (0,0), {2,3} near (5,0), {4} at (20,0) *)
      val xSmall = Tensor.fromList TensorDtype.f64 ([5, 1], [0.0, 1.0, 5.0, 6.5, 20.0])
      val mSingle = MlCluster.fitAgglomerative {
        nClusters = SOME 2, distanceThreshold = NONE,
        linkage = MlCluster.SingleLinkage, metric = Tensor.DistEuclidean
      } xSmall
      val mComplete = MlCluster.fitAgglomerative {
        nClusters = SOME 3, distanceThreshold = NONE,
        linkage = MlCluster.CompleteLinkage, metric = Tensor.DistEuclidean
      } xSmall
      val mAvg = MlCluster.fitAgglomerative {
        nClusters = SOME 3, distanceThreshold = NONE,
        linkage = MlCluster.AverageLinkage, metric = Tensor.DistEuclidean
      } xSmall
      val mWard = MlCluster.fitAgglomerative {
        nClusters = SOME 3, distanceThreshold = NONE,
        linkage = MlCluster.WardLinkage, metric = Tensor.DistEuclidean
      } xSmall
      val mThresh = MlCluster.fitAgglomerative {
        nClusters = NONE, distanceThreshold = SOME 3.0,
        linkage = MlCluster.SingleLinkage, metric = Tensor.DistEuclidean
      } xSmall

      val zSingle = MlCluster.agglomerativeLinkage mSingle
      val zv = Tensor.toRealVector (Tensor.contiguous zSingle)
      val cut3 = MlCluster.cutTree (zSingle, 3)
      val lSingle2 = Tensor.toList (MlCluster.agglomerativeLabels mSingle)
      val lThresh = Tensor.toList (MlCluster.agglomerativeLabels mThresh)
      val lWard3 = Tensor.toList (MlCluster.agglomerativeLabels mWard)

      val {x = xBlobs, y = yBlobs, ...} =
        MlDataset.makeBlobs {nSamples = 75, nFeatures = 3, centers = 3, clusterStd = 0.5, seed = 0w55}
      val mBlobsWard = MlCluster.fitAgglomerative {
        nClusters = SOME 3, distanceThreshold = NONE,
        linkage = MlCluster.WardLinkage, metric = Tensor.DistEuclidean
      } xBlobs
      val wardAri = MlMetrics.adjustedRandScore {labelsTrue = yBlobs, labelsPred = MlCluster.agglomerativeLabels mBlobsWard}
    in
      check ("Linkage shape [4, 4]", Tensor.shape zSingle = [4, 4]);
      check ("Single merge 0 dist = 1.0", approx (1.0e~12, RealVector.sub (zv, 2), 1.0));
      check ("Single merge 1 dist = 1.5", approx (1.0e~12, RealVector.sub (zv, 6), 1.5));
      check ("Single merge 2 dist = 4.0", approx (1.0e~12, RealVector.sub (zv, 10), 4.0));
      check ("Single merge 3 dist = 13.5", approx (1.0e~12, RealVector.sub (zv, 14), 13.5));
      check ("Single k=2 isolates point 4", List.nth (lSingle2, 0) = List.nth (lSingle2, 3) andalso List.nth (lSingle2, 4) <> List.nth (lSingle2, 0));
      check ("Single distanceThreshold=3.0 gives 3 clusters",
        List.nth (lThresh, 0) = List.nth (lThresh, 1)
        andalso List.nth (lThresh, 2) = List.nth (lThresh, 3)
        andalso List.nth (lThresh, 0) <> List.nth (lThresh, 2)
        andalso List.nth (lThresh, 4) <> List.nth (lThresh, 2));
      check ("cutTree k=3 matches Ward k=3", Tensor.toList cut3 = lWard3);
      check ("Complete/Average valid length",
        Tensor.size (MlCluster.agglomerativeLabels mComplete) = 5
        andalso Tensor.size (MlCluster.agglomerativeLabels mAvg) = 5);
      check ("Ward high ARI on blobs", wardAri > 0.95)
    end

  fun testGmmAndBgmm () =
    let
      val {x, y, ...} = MlDataset.makeBlobs {nSamples = 90, nFeatures = 3, centers = 3, clusterStd = 0.5, seed = 0w61}
      val covTypes = [MlCluster.FullCov, MlCluster.TiedCov, MlCluster.DiagCov, MlCluster.SphericalCov]
      val () =
        List.app (fn ct =>
          let
            val m1 = MlCluster.fitGmm {nComponents = 3, covType = ct, regCovar = 1.0e~6, tol = 1.0e~12, maxIter = 1, nInit = 1, seed = 0w77} x
            val m5 = MlCluster.fitGmm {nComponents = 3, covType = ct, regCovar = 1.0e~6, tol = 1.0e~12, maxIter = 5, nInit = 1, seed = 0w77} x
            val m20 = MlCluster.fitGmm {nComponents = 3, covType = ct, regCovar = 1.0e~6, tol = 1.0e~12, maxIter = 20, nInit = 1, seed = 0w77} x
            val ll1 = MlCluster.scoreGmm m1 x
            val ll5 = MlCluster.scoreGmm m5 x
            val ll20 = MlCluster.scoreGmm m20 x
            val probs = MlCluster.predictProbaGmm m20 x
            val rowSums = Tensor.sum {axes = SOME [1], keepdims = false} probs
            val pred = MlCluster.predictGmm m20 x
            val ari = MlMetrics.adjustedRandScore {labelsTrue = y, labelsPred = pred}
            val ps = MlCluster.gmmParams m20
            val recon = MlCluster.fromGmmSpec {
              weights = #weights ps, means = #means ps, covariances = #covariances ps, covType = #covType ps
            }
            val (sampX, sampY) = MlCluster.sampleGmm recon {nSamples = 20, seed = 0w88}
          in
            check ("GMM monotone LL 1<=5", ll5 >= ll1 - 1.0e~10);
            check ("GMM monotone LL 5<=20", ll20 >= ll5 - 1.0e~10);
            check ("GMM probs rows sum to 1",
              Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                (rowSums, Tensor.ones TensorDtype.f64 [90]));
            check ("GMM high ARI on blobs", ari > 0.95);
            check ("GMM fromGmmSpec score parity", approx (1.0e~10, MlCluster.scoreGmm recon x, ll20));
            check ("GMM BIC/AIC finite", Real.isFinite (MlCluster.gmmBic m20 x) andalso Real.isFinite (MlCluster.gmmAic m20 x));
            check ("GMM sample shapes", Tensor.shape sampX = [20, 3] andalso Tensor.shape sampY = [20])
          end) covTypes

      (* Variational Bayesian GMM *)
      val bg = MlCluster.fitBgmm {
        nComponents = 5, covType = MlCluster.FullCov, weightConcentrationPrior = SOME 0.05,
        regCovar = 1.0e~6, tol = 1.0e~4, maxIter = 80, nInit = 1, seed = 0w91
      } x
      val bgInfo = MlCluster.bgmmParams bg
      val bgPred = MlCluster.predictBgmm bg x
      val bgAri = MlMetrics.adjustedRandScore {labelsTrue = y, labelsPred = bgPred}
      val bgDiag = MlCluster.fitBgmm {
        nComponents = 4, covType = MlCluster.DiagCov, weightConcentrationPrior = NONE,
        regCovar = 1.0e~6, tol = 1.0e~4, maxIter = 60, nInit = 1, seed = 0w92
      } x
    in
      check ("BGMM weightConcentration shape", Tensor.shape (#weightConcentration bgInfo) = [5, 2]);
      check ("BGMM recovers clusters on blobs", bgAri > 0.85);
      check ("BGMM DiagCov valid predictions", Tensor.shape (MlCluster.predictBgmm bgDiag x) = [90])
    end

  fun testSpectralMeanShiftAffinityBirch () =
    let
      (* Concentric circles separated by SpectralClustering *)
      val {x = xCirc, y = yCirc} = MlDataset.makeCircles {nSamples = 80, noise = 0.03, factor = 0.35, shuffle = true, seed = 0w101}
      val specRbf = MlCluster.fitSpectral {
        nClusters = 2, affinity = MlCluster.RbfAffinity 10.0, nInit = 5, seed = 0w102
      } xCirc
      val specNn = MlCluster.fitSpectral {
        nClusters = 2, affinity = MlCluster.NearestNeighborsAffinity 8, nInit = 5, seed = 0w102
      } xCirc
      val ariSpecRbf = MlMetrics.adjustedRandScore {labelsTrue = yCirc, labelsPred = MlCluster.spectralLabels specRbf}
      val ariSpecNn = MlMetrics.adjustedRandScore {labelsTrue = yCirc, labelsPred = MlCluster.spectralLabels specNn}

      (* Blobs for MeanShift, AffinityPropagation, BIRCH *)
      val {x = xBlobs, y = yBlobs, ...} =
        MlDataset.makeBlobs {nSamples = 60, nFeatures = 2, centers = 3, clusterStd = 0.4, seed = 0w103}
      val bw = MlCluster.estimateBandwidth {quantile = 0.3, nSamples = NONE, seed = 0w104} xBlobs
      val ms = MlCluster.fitMeanShift {
        bandwidth = SOME bw, binSeeding = false, minBinFreq = 1, clusterAll = true, maxIter = 200
      } xBlobs
      val msInfo = MlCluster.meanShiftInfo ms
      val msAri = MlMetrics.adjustedRandScore {labelsTrue = yBlobs, labelsPred = #labels msInfo}

      val ap = MlCluster.fitAffinityProp {
        damping = 0.7, maxIter = 200, convergenceIter = 15, preference = NONE
      } xBlobs
      val apInfo = MlCluster.affinityPropInfo ap
      val apPred = MlCluster.predictAffinityProp ap xBlobs

      val birch = MlCluster.fitBirch {threshold = 0.6, branchingFactor = 10, nClusters = SOME 3} xBlobs
      val bInfo = MlCluster.birchInfo birch
      val bAri = MlMetrics.adjustedRandScore {labelsTrue = yBlobs, labelsPred = #labels bInfo}
      val bPred = MlCluster.predictBirch birch xBlobs
    in
      check ("Spectral RBF separates circles", ariSpecRbf > 0.9);
      check ("Spectral kNN separates circles", ariSpecNn > 0.9);
      check ("MeanShift bandwidth > 0", bw > 0.0);
      check ("MeanShift high ARI on blobs", msAri > 0.9);
      check ("MeanShift predict parity", Tensor.toList (MlCluster.predictMeanShift ms xBlobs) = Tensor.toList (#labels msInfo));
      check ("AffinityProp centers non-empty", Tensor.size (#clusterCentersIndices apInfo) >= 1);
      check ("AffinityProp predict shape", Tensor.shape apPred = [60]);
      check ("BIRCH high ARI on blobs", bAri > 0.9);
      check ("BIRCH predict parity", Tensor.toList bPred = Tensor.toList (#labels bInfo))
    end

  fun testAnomalyDetectors () =
    let
      val (xIn, _) = Tensor.randNormal {mean = 0.0, std = 0.4} [80, 3] (Random.fromSeed 0w201)
      val xOut = Tensor.fromList TensorDtype.f64 ([4, 3], [
        8.0, 8.0, 8.0,
        ~8.0, 7.5, ~8.0,
        9.0, ~9.0, 0.0,
        ~7.5, ~7.5, 8.5
      ])
      val xAll = Tensor.concat {axis = 0} [xIn, xOut]

      (* Isolation Forest *)
      val ifModel = MlAnomaly.fitIForest {
        nEstimators = 60, maxSamples = SOME 64, contamination = SOME 0.05,
        maxFeatures = 1.0, bootstrap = false, seed = 0w202
      } xAll
      val ifPred = MlAnomaly.predictIForest ifModel xAll
      val ifScores = MlAnomaly.scoreSamplesIForest ifModel xAll
      val ifOutPred = Tensor.slice (ifPred, [Tensor.Range {start = SOME 80, stop = SOME 84, step = NONE}])
      val ifInfo = MlAnomaly.iforestTrees ifModel
      val ifRecon = MlAnomaly.fromIForestSpec ifInfo

      (* Local Outlier Factor *)
      val lofModel = MlAnomaly.fitLof {
        nNeighbors = 10, algo = MlNeighbors.AutoAlgo, metric = MlNeighbors.MetricEuclidean,
        leafSize = 15, contamination = SOME 0.05, novelty = true
      } xIn
      val lofTrainPred = MlAnomaly.fitPredictLof MlAnomaly.defaultLofConfig xAll
      val lofOutPred = MlAnomaly.predictLof lofModel xOut
      val lofInPred = MlAnomaly.predictLof lofModel xIn
      val lofNeg = MlAnomaly.negativeOutlierFactor lofModel
      val lofNoNov = MlAnomaly.fitLof MlAnomaly.defaultLofConfig xAll

      (* Elliptic Envelope (FastMCD) *)
      val eeModel = MlAnomaly.fitEllipticEnvelope {
        contamination = 0.05, supportFraction = NONE, assumeCentered = false, seed = 0w203
      } xAll
      val eePred = MlAnomaly.predictEllipticEnvelope eeModel xAll
      val eeOutPred = Tensor.slice (eePred, [Tensor.Range {start = SOME 80, stop = SOME 84, step = NONE}])
      val eeMaha = MlAnomaly.mahalanobisEllipticEnvelope eeModel xAll
      val eeParams = MlAnomaly.ellipticEnvelopeParams eeModel
      val eeRecon = MlAnomaly.fromEllipticEnvelopeSpec eeParams
      val eeReconMaha = MlAnomaly.mahalanobisEllipticEnvelope eeRecon xAll
    in
      check ("IForest detects all 4 outliers", countEq (Int64.fromInt (~1), ifOutPred) = 4);
      check ("IForest fromIForestSpec score parity",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (ifScores, MlAnomaly.scoreSamplesIForest ifRecon xAll));
      check ("LOF fitPredict detects outliers",
        countEq (Int64.fromInt (~1), Tensor.slice (lofTrainPred, [Tensor.Range {start = SOME 80, stop = SOME 84, step = NONE}])) = 4);
      check ("LOF novelty detects unseen outliers", countEq (Int64.fromInt (~1), lofOutPred) = 4);
      check ("LOF novelty keeps majority of inliers", countEq (Int64.fromInt 1, lofInPred) >= 70);
      check ("LOF negativeOutlierFactor <= 0", List.all (fn v => v <= 0.0) (Tensor.toList lofNeg));
      Expect.raises ("LOF predict without novelty raises UnsupportedOperation",
        isMlErr MlError.UnsupportedOperation,
        fn () => MlAnomaly.predictLof lofNoNov xOut);
      check ("EllipticEnvelope detects all 4 outliers", countEq (Int64.fromInt (~1), eeOutPred) = 4);
      check ("EllipticEnvelope Mahalanobis non-negative", List.all (fn v => v >= 0.0) (Tensor.toList eeMaha));
      check ("EllipticEnvelope fromEllipticEnvelopeSpec parity",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (eeMaha, eeReconMaha))
    end

  fun testPipeAdaptersAndErrors () =
    let
      val {x, ...} = MlDataset.makeBlobs {nSamples = 45, nFeatures = 3, centers = 3, clusterStd = 0.5, seed = 0w301}
      val clusterSpecs = [
        MlCluster.asKMeans {nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan, nInit = 1, maxIter = 50, tol = 1.0e~4, seed = 0w1},
        MlCluster.asMiniBatchKMeans {nClusters = 3, batchSize = 15, maxIter = 20, tol = 1.0e~4, maxNoImprovement = 5, reassignmentRatio = 0.01, seed = 0w1},
        MlCluster.asKMedoids {nClusters = 3, metric = Tensor.DistEuclidean, init = MlCluster.KMedoidsPlusPlus, maxIter = 50, seed = 0w1},
        MlCluster.asDbscan MlCluster.defaultDbscanConfig,
        MlCluster.asOptics MlCluster.defaultOpticsConfig,
        MlCluster.asHdbscan MlCluster.defaultHdbscanConfig,
        MlCluster.asAgglomerative MlCluster.defaultAgglomerativeConfig,
        MlCluster.asGmm MlCluster.defaultGmmConfig,
        MlCluster.asBgmm MlCluster.defaultBgmmConfig,
        MlCluster.asSpectral {nClusters = 3, affinity = MlCluster.RbfAffinity 1.0, nInit = 2, seed = 0w1},
        MlCluster.asMeanShift MlCluster.defaultMeanShiftConfig,
        MlCluster.asAffinityProp MlCluster.defaultAffinityPropConfig,
        MlCluster.asBirch MlCluster.defaultBirchConfig
      ]
      val allAnomSpecs = [
        MlAnomaly.asIForest MlAnomaly.defaultIForestConfig,
        MlAnomaly.asLof MlAnomaly.defaultLofConfig,
        MlAnomaly.asEllipticEnvelope MlAnomaly.defaultEllipticEnvelopeConfig,
        MlAnomaly.asOneClassSvm {nu = 0.1, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3, maxIter = 1000, shrinking = true, cacheSizeMb = 50.0}
      ]

      val xNan = Tensor.fromList TensorDtype.f64 ([4, 2], [0.0, 1.0, 0.0 / 0.0, 2.0, 1.0, 1.0, 2.0, 2.0])
      val xInf = Tensor.fromList TensorDtype.f64 ([4, 2], [0.0, 1.0, 1.0 / 0.0, 2.0, 1.0, 1.0, 2.0, 2.0])
      val badTree : MlAnomaly.itree = {
        maxSamples = 4,
        nodes = Vector.fromList [{feature = 0, splitVal = 0.5, leftChild = 0, rightChild = 0, size = 4}]
      }
    in
      List.app (fn (spec : MlPipe.clusterer_spec) =>
        let val fitted = #fit spec x
        in check ("Pipe clusterer " ^ #name spec ^ " labels length", Tensor.size (#labels fitted) = 45) end) clusterSpecs;
      List.app (fn (spec : MlPipe.anomaly_spec) =>
        let
          val fitted = #fit spec x
          val p = #predict fitted x
        in
          check ("Pipe anomaly " ^ #name spec ^ " predict length", Tensor.size p = 45)
        end) allAnomSpecs;

      Expect.raises ("KMeans rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlCluster.fitKMeans MlCluster.defaultKMeansConfig xNan);
      Expect.raises ("GMM rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlCluster.fitGmm MlCluster.defaultGmmConfig xInf);
      Expect.raises ("EllipticEnvelope rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlAnomaly.fitEllipticEnvelope MlAnomaly.defaultEllipticEnvelopeConfig xNan);
      Expect.raises ("IForest rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlAnomaly.fitIForest MlAnomaly.defaultIForestConfig xNan);
      Expect.raises ("LOF rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlAnomaly.fitLof MlAnomaly.defaultLofConfig xInf);
      Expect.raises ("WardLinkage rejects Manhattan", isMlErr MlError.InvalidConfig,
        fn () => MlCluster.fitAgglomerative {
          nClusters = SOME 2, distanceThreshold = NONE,
          linkage = MlCluster.WardLinkage, metric = Tensor.DistManhattan
        } x);
      Expect.raises ("fromIForestSpec rejects cyclic tree", isMlErr MlError.InvalidFormat,
        fn () => MlAnomaly.fromIForestSpec {
          trees = Vector.fromList [badTree], maxSamples = 4, nFeatures = 2, offset = ~0.5
        });
      let
        val gmmSmall = MlCluster.fitGmm MlCluster.defaultGmmConfig x
        val xScalar = Tensor.scalar TensorDtype.f64 1.0
        val x1d = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0])
      in
        Expect.raises ("gmmBic rejects scalar rank-0", isMlErr MlError.ShapeMismatch,
          fn () => MlCluster.gmmBic gmmSmall xScalar);
        Expect.raises ("gmmAic rejects scalar rank-0", isMlErr MlError.ShapeMismatch,
          fn () => MlCluster.gmmAic gmmSmall xScalar);
        Expect.raises ("gmmBic rejects 1-D rank-1", isMlErr MlError.ShapeMismatch,
          fn () => MlCluster.gmmBic gmmSmall x1d);
        Expect.raises ("gmmAic rejects 1-D rank-1", isMlErr MlError.ShapeMismatch,
          fn () => MlCluster.gmmAic gmmSmall x1d)
      end
    end

  fun testClusterAuditRegressions () =
    let
      (* 1. K-Means extreme scale (1e200 & 1e-200) Lloyd/Elkan parity + duplicate points (k > nUnique) *)
      val xKmBig = Tensor.fromList TensorDtype.f64 ([6, 2], [
        ~5.0e200, 0.0,
        ~5.0e200, 0.0,
        ~5.0e200, 0.0,
        5.0e200, 0.0,
        5.0e200, 0.0,
        5.0e200, 0.0
      ])
      val kmBigL = MlCluster.fitKMeans {
        nClusters = 2, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Lloyd,
        nInit = 2, maxIter = 50, tol = 1.0e~6, seed = 0w7
      } xKmBig
      val kmBigE = MlCluster.fitKMeans {
        nClusters = 2, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
        nInit = 2, maxIter = 50, tol = 1.0e~6, seed = 0w7
      } xKmBig
      val infoBigL = MlCluster.kmeansInfo kmBigL
      val infoBigE = MlCluster.kmeansInfo kmBigE
      val predBig = MlCluster.predictKMeans kmBigE xKmBig

      val xKmSmall = Tensor.fromList TensorDtype.f64 ([6, 2], [
        ~5.0e~200, 0.0,
        ~4.9e~200, 0.0,
        ~5.1e~200, 0.0,
        5.0e~200, 0.0,
        4.9e~200, 0.0,
        5.1e~200, 0.0
      ])
      val kmSmall = MlCluster.fitKMeans {
        nClusters = 2, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
        nInit = 2, maxIter = 50, tol = 1.0e~6, seed = 0w7
      } xKmSmall
      val infoSmall = MlCluster.kmeansInfo kmSmall
      val predSmall = MlCluster.predictKMeans kmSmall xKmSmall

      val xKmDup = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, 2.0,
        1.0, 2.0,
        1.0, 2.0,
        5.0, 6.0
      ])
      val kmDup = MlCluster.fitKMeans {
        nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Lloyd,
        nInit = 1, maxIter = 30, tol = 1.0e~6, seed = 0w3
      } xKmDup
      val infoDup = MlCluster.kmeansInfo kmDup

      (* 2. K-Medoids k = 1 exact 1-medoid (no posInf - posInf NaN) *)
      val xMed1 = Tensor.fromList TensorDtype.f64 ([5, 2], [
        0.0, 0.0,
        1.0, 0.0,
        1.1, 0.0,
        1.2, 0.0,
        100.0, 0.0
      ])
      val kmed1Rnd = MlCluster.fitKMedoids {
        nClusters = 1, metric = Tensor.DistEuclidean, init = MlCluster.RandomMedoids, maxIter = 50, seed = 0w13
      } xMed1
      val kmed1Pp = MlCluster.fitKMedoids {
        nClusters = 1, metric = Tensor.DistEuclidean, init = MlCluster.KMedoidsPlusPlus, maxIter = 50, seed = 0w13
      } xMed1
      val infoMed1Rnd = MlCluster.kmedoidsInfo kmed1Rnd
      val infoMed1Pp = MlCluster.kmedoidsInfo kmed1Pp

      (* 3. OPTICS: 3 blobs recovery (including cluster 0 & last), disconnected maxEps, minSamples > n *)
      val {x = xOpt3, ...} = MlDataset.makeBlobs {nSamples = 30, nFeatures = 2, centers = 3, clusterStd = 0.2, seed = 0w41}
      val optRes3 = MlCluster.fitOptics {
        minSamples = 3, maxEps = NONE, metric = MlNeighbors.MetricEuclidean, xi = 0.05, minClusterSize = SOME 4
      } xOpt3
      val optLbl3 = Tensor.toList (MlCluster.opticsLabels optRes3)
      val optMaxLbl3 = List.foldl Int64.max (Int64.fromInt ~1) optLbl3
      val optNonNoise3 = List.foldl (fn (v, a) => if v >= Int64.fromInt 0 then a + 1 else a) 0 optLbl3
      val optDisconn = MlCluster.fitOptics {
        minSamples = 3, maxEps = SOME 1.0, metric = MlNeighbors.MetricEuclidean, xi = 0.05, minClusterSize = SOME 3
      } xOpt3
      val xOptSmall = Tensor.fromList TensorDtype.f64 ([3, 2], [0.0, 0.0, 1.0, 0.0, 2.0, 0.0])
      val optBigMin = MlCluster.fitOptics {
        minSamples = 5, maxEps = NONE, metric = MlNeighbors.MetricEuclidean, xi = 0.05, minClusterSize = NONE
      } xOptSmall
      val optBigCore = Tensor.toList (#coreDistances (MlCluster.opticsInfo optBigMin))

      (* 4. HDBSCAN: allowSingleCluster with n < minClusterSize must label all noise; epsilon merge *)
      val hdbTiny = MlCluster.fitHdbscan {
        minClusterSize = 5, minSamples = SOME 2, metric = MlNeighbors.MetricEuclidean,
        clusterSelection = MlCluster.EomSelect, clusterSelectionEpsilon = 0.0, allowSingleCluster = true
      } xOptSmall
      val hdbEps = MlCluster.fitHdbscan {
        minClusterSize = 4, minSamples = SOME 2, metric = MlNeighbors.MetricEuclidean,
        clusterSelection = MlCluster.EomSelect, clusterSelectionEpsilon = 2.0, allowSingleCluster = false
      } xOpt3

      (* 5. Agglomerative Ward exact SciPy linkage match + 1e200 Ward + cutTree on n = 1 *)
      val xWard5 = Tensor.fromList TensorDtype.f64 ([5, 2], [
        0.0, 0.0,
        1.0, 0.0,
        10.0, 0.0,
        11.5, 0.0,
        25.0, 0.0
      ])
      val ward5 = MlCluster.fitAgglomerative {
        nClusters = SOME 2, distanceThreshold = NONE,
        linkage = MlCluster.WardLinkage, metric = Tensor.DistEuclidean
      } xWard5
      val zWard5 = MlCluster.agglomerativeLinkage ward5
      val wardBig = MlCluster.fitAgglomerative {
        nClusters = SOME 2, distanceThreshold = NONE,
        linkage = MlCluster.WardLinkage, metric = Tensor.DistEuclidean
      } xKmBig
      val zWardBig = MlCluster.agglomerativeLinkage wardBig
      val xSinglePt = Tensor.fromList TensorDtype.f64 ([1, 2], [3.0, 4.0])
      val agg1 = MlCluster.fitAgglomerative {
        nClusters = SOME 1, distanceThreshold = NONE,
        linkage = MlCluster.WardLinkage, metric = Tensor.DistEuclidean
      } xSinglePt
      val cut1 = MlCluster.cutTree (MlCluster.agglomerativeLinkage agg1, 1)

      (* 6. GMM weight sum = 1, extreme outlier predictProba finite, asymmetric covariance rejected, BGMM TiedCov scale *)
      val gmmM = MlCluster.fitGmm {
        nComponents = 3, covType = MlCluster.FullCov, regCovar = 1.0e~6,
        tol = 1.0e~4, maxIter = 50, nInit = 1, seed = 0w5
      } xOpt3
      val gmmW = Tensor.toList (#weights (MlCluster.gmmParams gmmM))
      val gmmWSum = List.foldl op+ 0.0 gmmW
      val farOut = Tensor.fromList TensorDtype.f64 ([1, 2], [1.0e9, 1.0e9])
      val farProba = Tensor.toList (MlCluster.predictProbaGmm gmmM farOut)
      val farProbaSum = List.foldl op+ 0.0 farProba
      val asymCov = Tensor.fromList TensorDtype.f64 ([1, 2, 2], [2.0, 1.0, 0.0, 2.0])
      val asymTied = Tensor.fromList TensorDtype.f64 ([2, 2], [2.0, 1.0, 0.0, 2.0])
      val oneW = Tensor.fromList TensorDtype.f64 ([1], [1.0])
      val oneMean = Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0])

      val (xBgmm, _) = Tensor.randNormal {mean = 0.0, std = 2.0} [24, 6] (Random.fromSeed 0w77)
      val bgmmTied = MlCluster.fitBgmm {
        nComponents = 8, covType = MlCluster.TiedCov, weightConcentrationPrior = NONE,
        regCovar = 1.0e~6, tol = 1.0e~3, maxIter = 40, nInit = 1, seed = 0w77
      } xBgmm
      val bgmmCov = #covariances (MlCluster.bgmmParams bgmmTied)
      val bgmmDiagMean =
        let
          fun lp (c, acc) = if c >= 6 then acc / 6.0 else lp (c + 1, acc + Tensor.get (bgmmCov, [c, c]))
        in lp (0, 0.0) end

      (* 7. MeanShift binSeeding on 1e100 coordinates (no Real.round Overflow) *)
      val xMsBig = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0e100, 1.0e100,
        1.0e100, 1.0e100,
        1.0e100, 1.0e100,
        ~1.0e100, ~1.0e100,
        ~1.0e100, ~1.0e100,
        ~1.0e100, ~1.0e100
      ])
      val msBig = MlCluster.fitMeanShift {
        bandwidth = SOME 1.0e99, binSeeding = true, minBinFreq = 1, clusterAll = true, maxIter = 50
      } xMsBig
      val msInfo = MlCluster.meanShiftInfo msBig

      (* 8. AffinityPropagation: every exemplar is assigned to its own cluster *)
      val apM = MlCluster.fitAffinityProp {
        damping = 0.7, maxIter = 100, convergenceIter = 15, preference = NONE
      } xOpt3
      val apInfo = MlCluster.affinityPropInfo apM
      val apEx = Tensor.toList (#clusterCentersIndices apInfo)
      val apLbl = #labels apInfo
      val apPred = MlCluster.predictAffinityProp apM xOpt3
      fun exemplarsOwnCluster (_, []) = true
        | exemplarsOwnCluster (c, exId :: rest) =
            let val idx = Int64.toInt exId
            in
              Tensor.get (apLbl, [idx]) = Int64.fromInt c
              andalso Tensor.get (apPred, [idx]) = Int64.fromInt c
              andalso exemplarsOwnCluster (c + 1, rest)
            end

      (* 9. BIRCH on large-offset (1e9) tight clusters: Welford/Chan avoids cancellation *)
      val xBirch = Tensor.fromList TensorDtype.f64 ([10, 2], [
        1.0e9 + 0.00, 1.0e9 + 0.00,
        1.0e9 + 0.05, 1.0e9 + 0.02,
        1.0e9 + 0.02, 1.0e9 + 0.06,
        1.0e9 + 0.08, 1.0e9 + 0.04,
        1.0e9 + 0.03, 1.0e9 + 0.01,
        1.0e9 + 20.00, 1.0e9 + 20.00,
        1.0e9 + 20.05, 1.0e9 + 20.03,
        1.0e9 + 20.02, 1.0e9 + 20.04,
        1.0e9 + 20.07, 1.0e9 + 20.01,
        1.0e9 + 20.01, 1.0e9 + 20.06
      ])
      val birchM = MlCluster.fitBirch {threshold = 0.5, branchingFactor = 50, nClusters = NONE} xBirch
      val birchNSub = Tensor.dim (#subclusterCenters (MlCluster.birchInfo birchM), 0)
    in
      check ("KMeans 1e200 Lloyd == Elkan labels", Tensor.toList (#labels infoBigL) = Tensor.toList (#labels infoBigE));
      check ("KMeans 1e200 centers finite", List.all Real.isFinite (Tensor.toList (#centers infoBigE)));
      check ("KMeans 1e200 predict matches fit labels", Tensor.toList predBig = Tensor.toList (#labels infoBigE));
      check ("KMeans 1e200 two exact clusters",
        Tensor.get (#labels infoBigE, [0]) = Tensor.get (#labels infoBigE, [2])
        andalso Tensor.get (#labels infoBigE, [3]) = Tensor.get (#labels infoBigE, [5])
        andalso Tensor.get (#labels infoBigE, [0]) <> Tensor.get (#labels infoBigE, [3]));
      check ("KMeans 1e-200 centers finite & exact clusters",
        List.all Real.isFinite (Tensor.toList (#centers infoSmall))
        andalso Tensor.toList predSmall = Tensor.toList (#labels infoSmall)
        andalso Tensor.get (#labels infoSmall, [0]) <> Tensor.get (#labels infoSmall, [3]));
      check ("KMeans duplicate points k > nUnique finite",
        List.all Real.isFinite (Tensor.toList (#centers infoDup))
        andalso Real.isFinite (#inertia infoDup));

      check ("KMedoids k=1 RandomMedoids finds exact medoid index 2",
        Tensor.get (#medoidIndices infoMed1Rnd, [0]) = Int64.fromInt 2
        andalso approx (1.0e~9, #inertia infoMed1Rnd, 100.2));
      check ("KMedoids k=1 KMedoids++ finds exact medoid index 2",
        Tensor.get (#medoidIndices infoMed1Pp, [0]) = Int64.fromInt 2
        andalso approx (1.0e~9, #inertia infoMed1Pp, 100.2));

      check ("OPTICS extracts >= 2 clusters & > 15 non-noise pts on 3 blobs",
        optMaxLbl3 >= Int64.fromInt 1 andalso optNonNoise3 > 15);
      check ("OPTICS disconnected maxEps succeeds cleanly",
        Tensor.size (MlCluster.opticsLabels optDisconn) = 30);
      check ("OPTICS minSamples > n gives +Inf core distances",
        List.all (fn v => not (Real.isFinite v) andalso v > 0.0) optBigCore);

      check ("HDBSCAN allowSingleCluster with n < minClusterSize labels all noise",
        countEq (Int64.fromInt ~1, MlCluster.hdbscanLabels hdbTiny) = 3);
      check ("HDBSCAN clusterSelectionEpsilon produces valid labels",
        Tensor.size (MlCluster.hdbscanLabels hdbEps) = 30);

      check ("Ward 5-point SciPy exact linkage distances",
        approx (1.0e~6, Tensor.get (zWard5, [0, 2]), 1.0)
        andalso approx (1.0e~6, Tensor.get (zWard5, [1, 2]), 1.5)
        andalso approx (1.0e~6, Tensor.get (zWard5, [2, 2]), 14.495689014)
        andalso approx (1.0e~6, Tensor.get (zWard5, [3, 2]), 24.507651866));
      check ("Ward 1e200 linkage finite & no NaN",
        List.all Real.isFinite (Tensor.toList zWardBig));
      check ("cutTree on n=1 empty linkage returns [0]",
        Tensor.toList cut1 = [Int64.fromInt 0]);

      check ("GMM weights sum == 1.0", approx (1.0e~12, gmmWSum, 1.0));
      check ("GMM extreme outlier predictProba finite & sums to 1",
        List.all Real.isFinite farProba andalso approx (1.0e~9, farProbaSum, 1.0));
      Expect.raises ("fromGmmSpec rejects asymmetric FullCov", isMlErr MlError.SingularCovariance,
        fn () => MlCluster.fromGmmSpec {weights = oneW, means = oneMean, covariances = asymCov, covType = MlCluster.FullCov});
      Expect.raises ("fromGmmSpec rejects asymmetric TiedCov", isMlErr MlError.SingularCovariance,
        fn () => MlCluster.fromGmmSpec {weights = oneW, means = oneMean, covariances = asymTied, covType = MlCluster.TiedCov});
      check ("BGMM TiedCov diagonal not shrunk by k (nuTied = nuPrior + n)",
        Real.isFinite bgmmDiagMean andalso bgmmDiagMean > 2.2 andalso bgmmDiagMean < 8.0);

      check ("MeanShift binSeeding 1e100 finite centers",
        List.all Real.isFinite (Tensor.toList (#clusterCenters msInfo))
        andalso Tensor.dim (#clusterCenters msInfo, 0) = 2);

      check ("AffinityPropagation every exemplar assigned to own cluster",
        not (List.null apEx) andalso exemplarsOwnCluster (0, apEx));

      check ("BIRCH large-offset 1e9 merges into 2 subclusters (no cancellation)",
        birchNSub = 2)
    end

  fun testAnomalyAuditRegressions () =
    let
      (* 1. IsolationForest: maxSamples = 1 neutral score ~0.5, exact harmonic c(3)=5/3, duplicates, extreme range *)
      val x4 = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        1.0, 1.0,
        2.0, 2.0,
        3.0, 3.0
      ])
      val if1 = MlAnomaly.fitIForest {
        nEstimators = 10, maxSamples = SOME 1, contamination = NONE,
        maxFeatures = 1.0, bootstrap = false, seed = 0w5
      } x4
      val sc1 = Tensor.toList (MlAnomaly.scoreSamplesIForest if1 x4)

      (* Exact harmonic oracle: maxSamples = 3 => c(3) = 5/3; tree with root split at x0 < 0.5 -> left leaf size=2, right leaf size=1 *)
      val exactTree : MlAnomaly.itree = {
        maxSamples = 3,
        nodes = Vector.fromList [
          {feature = 0, splitVal = 0.5, leftChild = 1, rightChild = 2, size = 3},
          {feature = ~1, splitVal = 0.0, leftChild = ~1, rightChild = ~1, size = 2},
          {feature = ~1, splitVal = 0.0, leftChild = ~1, rightChild = ~1, size = 1}
        ]
      }
      val ifExact = MlAnomaly.fromIForestSpec {
        trees = Vector.fromList [exactTree], maxSamples = 3, nFeatures = 2, offset = ~0.5
      }
      val qExact = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 0.0, 1.0, 0.0])
      val scExact = MlAnomaly.scoreSamplesIForest ifExact qExact
      (* Left leaf: depth 1 + c(2)=1 => path=2, score = -2^(-2 / (5/3)) = -2^(-1.2) *)
      (* Right leaf: depth 1 + c(1)=0 => path=1, score = -2^(-1 / (5/3)) = -2^(-0.6) *)
      val expLeft = ~(Math.pow (2.0, ~1.2))
      val expRight = ~(Math.pow (2.0, ~0.6))

      val xDup6 = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 2.0,
        1.0, 2.0,
        1.0, 2.0,
        1.0, 2.0,
        1.0, 2.0,
        1.0, 2.0
      ])
      val ifDup = MlAnomaly.fitIForest {
        nEstimators = 15, maxSamples = SOME 6, contamination = NONE,
        maxFeatures = 1.0, bootstrap = false, seed = 0w9
      } xDup6
      val scDup = Tensor.toList (MlAnomaly.scoreSamplesIForest ifDup xDup6)

      val xExtRange = Tensor.fromList TensorDtype.f64 ([4, 1], [~1.0e308, ~0.5e308, 0.5e308, 1.0e308])
      val ifExt = MlAnomaly.fitIForest {
        nEstimators = 15, maxSamples = SOME 4, contamination = NONE,
        maxFeatures = 1.0, bootstrap = false, seed = 0w11
      } xExtRange
      val scExt = Tensor.toList (MlAnomaly.scoreSamplesIForest ifExt xExtRange)

      (* 2. LOF: all-identical duplicates (no Inf/Inf NaN), n=2 with k=5, extreme SqEuclidean (posInf reach) *)
      val lofDup = MlAnomaly.fitLof {
        nNeighbors = 3, algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean,
        leafSize = 10, contamination = NONE, novelty = true
      } xDup6
      val nofDup = Tensor.toList (MlAnomaly.negativeOutlierFactor lofDup)
      val scLofDup = Tensor.toList (MlAnomaly.scoreSamplesLof lofDup (Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 2.0, 10.0, 10.0])))

      val xInfLof = Tensor.fromList TensorDtype.f64 ([4, 1], [0.0, 1.0e200, 2.0e200, 3.0e200])
      val lofInf = MlAnomaly.fitLof {
        nNeighbors = 2, algo = MlNeighbors.Brute, metric = MlNeighbors.MetricSqEuclidean,
        leafSize = 10, contamination = NONE, novelty = false
      } xInfLof
      val nofInf = Tensor.toList (MlAnomaly.negativeOutlierFactor lofInf)

      (* 3. EllipticEnvelope: small-scale (1e-9) SPD accepted + asymmetric covariance/precision rejected *)
      val (xEeSmall, _) = Tensor.randNormal {mean = 0.0, std = 1.0e~9} [30, 2] (Random.fromSeed 0w33)
      val eeSmall = MlAnomaly.fitEllipticEnvelope {
        contamination = 0.1, supportFraction = NONE, assumeCentered = false, seed = 0w33
      } xEeSmall
      val eeMahaSmall = Tensor.toList (MlAnomaly.mahalanobisEllipticEnvelope eeSmall xEeSmall)
      val eeP = MlAnomaly.ellipticEnvelopeParams eeSmall
      val asym2 = Tensor.fromList TensorDtype.f64 ([2, 2], [2.0, 1.0, 0.0, 2.0])
      val eye2 = Tensor.identity TensorDtype.f64 2
    in
      check ("IForest maxSamples=1 gives neutral ~0.5 scores",
        List.all (fn v => approx (1.0e~12, v, ~0.5)) sc1);
      check ("IForest exact harmonic c(3)=5/3 oracle scores",
        approx (1.0e~10, Tensor.get (scExact, [0]), expLeft)
        andalso approx (1.0e~10, Tensor.get (scExact, [1]), expRight));
      check ("IForest all-duplicate points finite scores",
        List.all Real.isFinite scDup);
      check ("IForest extreme ~1e308..1e308 range finite scores",
        List.all Real.isFinite scExt);

      check ("LOF all-duplicate points finite NOF ~ -1.0 (no NaN)",
        List.all (fn v => approx (1.0e~9, v, ~1.0)) nofDup);
      check ("LOF novelty score on duplicates & far point finite",
        List.all Real.isFinite scLofDup);
      check ("LOF SqEuclidean 1e200 finite NOF (no 0/0 NaN)",
        List.all Real.isFinite nofInf);

      check ("EllipticEnvelope 1e-9 scale Mahalanobis finite & non-negative",
        List.all (fn v => Real.isFinite v andalso v >= 0.0) eeMahaSmall);
      Expect.raises ("fromEllipticEnvelopeSpec rejects asymmetric covariance", isMlErr MlError.SingularCovariance,
        fn () => MlAnomaly.fromEllipticEnvelopeSpec {
          location = #location eeP, covariance = asym2, precision = eye2,
          offset = #offset eeP, support = #support eeP
        });
      Expect.raises ("fromEllipticEnvelopeSpec rejects asymmetric precision", isMlErr MlError.SingularCovariance,
        fn () => MlAnomaly.fromEllipticEnvelopeSpec {
          location = #location eeP, covariance = eye2, precision = asym2,
          offset = #offset eeP, support = #support eeP
        })
    end

  val tests =
    Test.describe "ml/cluster_anomaly"
      [Test.it "kmeans-lloyd-elkan-minibatch" testKMeansLloydElkanAndMiniBatch,
       Test.it "kmedoids-fasterpam" testKMedoidsFasterPam,
       Test.it "dbscan-optics-hdbscan" testDbscanOpticsHdbscan,
       Test.it "agglomerative-linkage-cuttree" testAgglomerativeAndLinkage,
       Test.it "gmm-and-bgmm" testGmmAndBgmm,
       Test.it "spectral-meanshift-affinity-birch" testSpectralMeanShiftAffinityBirch,
       Test.it "anomaly-detectors" testAnomalyDetectors,
       Test.it "pipe-adapters-and-errors" testPipeAdaptersAndErrors,
       Test.it "cluster-audit-regressions" testClusterAuditRegressions,
       Test.it "anomaly-audit-regressions" testAnomalyAuditRegressions]
end

structure MlClusterAnomalyTestsMain =
  Main (struct val name = "ml/cluster_anomaly" val tests = MlClusterAnomalyTests.tests end)
val () = MlClusterAnomalyTestsMain.main ()
