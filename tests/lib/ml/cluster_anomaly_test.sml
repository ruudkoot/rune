(* libraries: test/unit random tensor math/float math/stats ml *)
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

  val tests =
    Test.describe "ml/cluster_anomaly"
      [Test.it "kmeans-lloyd-elkan-minibatch" testKMeansLloydElkanAndMiniBatch,
       Test.it "kmedoids-fasterpam" testKMedoidsFasterPam,
       Test.it "dbscan-optics-hdbscan" testDbscanOpticsHdbscan,
       Test.it "agglomerative-linkage-cuttree" testAgglomerativeAndLinkage,
       Test.it "gmm-and-bgmm" testGmmAndBgmm,
       Test.it "spectral-meanshift-affinity-birch" testSpectralMeanShiftAffinityBirch,
       Test.it "anomaly-detectors" testAnomalyDetectors,
       Test.it "pipe-adapters-and-errors" testPipeAdaptersAndErrors]
end

structure MlClusterAnomalyTestsMain =
  Main (struct val name = "ml/cluster_anomaly" val tests = MlClusterAnomalyTests.tests end)
val () = MlClusterAnomalyTestsMain.main ()
