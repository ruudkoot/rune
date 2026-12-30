(* libraries: test/unit random tensor sparse math/float stats/core ml *)
(* Unit tests for MlNeighbors: Brute/KdTree/BallTree parity, all distance
   metrics, sparse CSR queries, kneighborsGraph, k-NN/radius/NearestCentroid
   estimators, MlPipe adapters, and error handling. *)
structure MlNeighborsTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun genMatrix (rows : int, cols : int, seed : Word64.word) : Tensor.f64 =
    let
      val (x, _) = Tensor.randNormal {mean = 0.0, std = 1.5} [rows, cols] (Random.fromSeed seed)
    in
      x
    end

  fun assertKnnParity (label : string, metric : MlNeighbors.distance_metric,
                       algos : MlNeighbors.neighbor_algo list,
                       xTrain : Tensor.f64, xQuery : Tensor.f64, k : int, leafSize : int) : unit =
    let
      val bruteIdx = MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = metric, leafSize = leafSize}
                       (MlMatrix.Dense xTrain)
      val refRes = MlNeighbors.kneighbors bruteIdx {x = MlMatrix.Dense xQuery, nNeighbors = k}
    in
      List.app (fn alg =>
        let
          val idx = MlNeighbors.fitIndex {algo = alg, metric = metric, leafSize = leafSize}
                      (MlMatrix.Dense xTrain)
          val res = MlNeighbors.kneighbors idx {x = MlMatrix.Dense xQuery, nNeighbors = k}
        in
          check (label ^ " indices parity",
            Tensor.toList (#indices refRes) = Tensor.toList (#indices res));
          check (label ^ " distances parity",
            Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
              (#distances refRes, #distances res))
        end) algos
    end

  fun assertRadiusParity (label : string, metric : MlNeighbors.distance_metric,
                          algos : MlNeighbors.neighbor_algo list,
                          xTrain : Tensor.f64, xQuery : Tensor.f64, radius : real, leafSize : int) : unit =
    let
      val bruteIdx = MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = metric, leafSize = leafSize}
                       (MlMatrix.Dense xTrain)
      val refRes = MlNeighbors.radiusNeighbors bruteIdx {x = MlMatrix.Dense xQuery, radius = radius}
      val m = Vector.length (#indices refRes)
    in
      List.app (fn alg =>
        let
          val idx = MlNeighbors.fitIndex {algo = alg, metric = metric, leafSize = leafSize}
                      (MlMatrix.Dense xTrain)
          val res = MlNeighbors.radiusNeighbors idx {x = MlMatrix.Dense xQuery, radius = radius}
          fun rowOk r =
            if r >= m then true
            else
              let
                val refI = Vector.sub (#indices refRes, r)
                val gotI = Vector.sub (#indices res, r)
                val refD = Vector.sub (#distances refRes, r)
                val gotD = Vector.sub (#distances res, r)
              in
                Tensor.toList refI = Tensor.toList gotI
                andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (refD, gotD)
                andalso rowOk (r + 1)
              end
        in
          check (label ^ " radius parity", rowOk 0)
        end) algos
    end

  fun testTreeBruteParityMinkowski () =
    let
      val xTrain = genMatrix (45, 5, 0w101)
      val xQuery = genMatrix (12, 5, 0w202)
      val metrics = [
        ("Euclidean", MlNeighbors.MetricEuclidean, 3.0),
        ("SqEuclidean", MlNeighbors.MetricSqEuclidean, 9.0),
        ("Manhattan", MlNeighbors.MetricManhattan, 6.0),
        ("Chebyshev", MlNeighbors.MetricChebyshev, 2.0),
        ("Minkowski1.5", MlNeighbors.MetricMinkowski 1.5, 4.0),
        ("Minkowski3.0", MlNeighbors.MetricMinkowski 3.0, 2.5)
      ]
      val algos = [MlNeighbors.KdTree, MlNeighbors.BallTree, MlNeighbors.AutoAlgo]
    in
      List.app (fn (name, met, rad) =>
        (assertKnnParity (name ^ " leaf=3", met, algos, xTrain, xQuery, 5, 3);
         assertKnnParity (name ^ " leaf=1", met, algos, xTrain, xQuery, 1, 1);
         assertRadiusParity (name ^ " leaf=4", met, algos, xTrain, xQuery, rad, 4))) metrics;
      (* Exact duplicate points & equidistant tie-breaking *)
      let
        val xDup = Tensor.fromList TensorDtype.f64 ([8, 2], [
          0.0, 0.0,
          1.0, 0.0,
          0.0, 1.0,
          ~1.0, 0.0,
          0.0, ~1.0,
          0.0, 0.0,
          0.0, 0.0,
          2.0, 2.0
        ])
        val qDup = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 0.0, 0.5, 0.5])
      in
        assertKnnParity ("DupTie Euclidean", MlNeighbors.MetricEuclidean,
          [MlNeighbors.KdTree, MlNeighbors.BallTree], xDup, qDup, 5, 2);
        assertRadiusParity ("DupTie radius=1.0", MlNeighbors.MetricEuclidean,
          [MlNeighbors.KdTree, MlNeighbors.BallTree], xDup, qDup, 1.0, 2)
      end
    end

  fun testBallTreeAndBruteSpecialMetrics () =
    let
      (* Cosine including zero-norm rows *)
      val xCos = Tensor.fromList TensorDtype.f64 ([10, 4], [
        1.0, 0.0, 0.0, 0.0,
        0.0, 2.0, 0.0, 0.0,
        1.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 0.0, 0.0,
        ~1.0, 0.0, 0.0, 0.0,
        2.0, 1.0, 0.5, 0.0,
        0.0, 0.0, 3.0, 1.0,
        1.0, 0.5, 0.5, 0.5,
        ~0.5, 1.5, 0.0, 0.2,
        0.2, 0.2, 0.2, 0.2
      ])
      val qCos = Tensor.fromList TensorDtype.f64 ([3, 4], [
        1.0, 0.1, 0.0, 0.0,
        0.0, 0.0, 0.0, 0.0,
        ~1.0, 1.0, 0.0, 0.0
      ])

      (* Mahalanobis with SPD inverse covariance VI *)
      val vi = Tensor.fromList TensorDtype.f64 ([3, 3], [
        2.0, 0.5, 0.0,
        0.5, 1.5, ~0.2,
        0.0, ~0.2, 3.0
      ])
      val xMah = genMatrix (25, 3, 0w303)
      val qMah = genMatrix (8, 3, 0w404)

      (* Haversine: [lat, lon] in radians *)
      val deg2rad = Math.pi / 180.0
      val xHav = Tensor.fromList TensorDtype.f64 ([6, 2], [
        51.5074 * deg2rad, ~0.1278 * deg2rad,  (* London *)
        48.8566 * deg2rad,  2.3522 * deg2rad,  (* Paris *)
        40.7128 * deg2rad, ~74.0060 * deg2rad, (* NYC *)
        35.6762 * deg2rad, 139.6503 * deg2rad, (* Tokyo *)
        52.5200 * deg2rad, 13.4050 * deg2rad,  (* Berlin *)
        41.9028 * deg2rad, 12.4964 * deg2rad   (* Rome *)
      ])
      val qHav = Tensor.fromList TensorDtype.f64 ([2, 2], [
        50.8503 * deg2rad, 4.3517 * deg2rad,   (* Brussels - near Paris/London *)
        34.0522 * deg2rad, ~118.2437 * deg2rad (* LA - near NYC *)
      ])
      val havIdx = MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricHaversine, leafSize = 2}
                     (MlMatrix.Dense xHav)
      val havRes = MlNeighbors.kneighbors havIdx {x = MlMatrix.Dense qHav, nNeighbors = 2}
      (* London-Paris great-circle check: ~343.5 km / 6371 km = ~0.0539 rad *)
      val lpRes = MlNeighbors.kneighbors havIdx {
        x = MlMatrix.Dense (Tensor.slice (xHav, [Tensor.Range {start = SOME 0, stop = SOME 1, step = NONE}, Tensor.All])),
        nNeighbors = 2
      }

      (* Custom weighted L1 metric *)
      val wCustom = MlNeighbors.MetricCustom (fn (a, b) =>
        let
          val av = Tensor.toRealVector a
          val bv = Tensor.toRealVector b
          val d0 = Real.abs (RealVector.sub (av, 0) - RealVector.sub (bv, 0)) * 2.0
          val d1 = Real.abs (RealVector.sub (av, 1) - RealVector.sub (bv, 1)) * 0.5
          val d2 = Real.abs (RealVector.sub (av, 2) - RealVector.sub (bv, 2)) * 1.0
        in
          d0 + d1 + d2
        end)
    in
      assertKnnParity ("Cosine", MlNeighbors.MetricCosine,
        [MlNeighbors.BallTree, MlNeighbors.AutoAlgo], xCos, qCos, 4, 2);
      assertRadiusParity ("Cosine rad=0.5", MlNeighbors.MetricCosine,
        [MlNeighbors.BallTree], xCos, qCos, 0.5, 2);
      assertRadiusParity ("Cosine rad=1.1", MlNeighbors.MetricCosine,
        [MlNeighbors.BallTree], xCos, qCos, 1.1, 2);

      assertKnnParity ("Mahalanobis", MlNeighbors.MetricMahalanobis vi,
        [MlNeighbors.BallTree, MlNeighbors.AutoAlgo], xMah, qMah, 5, 3);
      assertRadiusParity ("Mahalanobis rad=3.5", MlNeighbors.MetricMahalanobis vi,
        [MlNeighbors.BallTree], xMah, qMah, 3.5, 3);

      assertKnnParity ("Haversine", MlNeighbors.MetricHaversine,
        [MlNeighbors.BallTree, MlNeighbors.AutoAlgo], xHav, qHav, 3, 2);
      assertRadiusParity ("Haversine rad=0.2", MlNeighbors.MetricHaversine,
        [MlNeighbors.BallTree], xHav, qHav, 0.2, 2);
      check ("Brussels closest is Paris (idx 1) or London (idx 0)",
        Tensor.get (#indices havRes, [0, 0]) = Int64.fromInt 1);
      check ("London to Paris angular distance ~0.054 rad",
        approx (0.002, Tensor.get (#distances lpRes, [0, 1]), 343.5 / 6371.0));

      assertKnnParity ("Custom", wCustom, [MlNeighbors.BallTree], xMah, qMah, 4, 3);
      assertRadiusParity ("Custom rad=3.0", wCustom, [MlNeighbors.BallTree], xMah, qMah, 3.0, 3)
    end

  fun testSparseCsrQueriesAndGraph () =
    let
      val spTrain = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 6, cols = 5,
        entries = [
          (0, 0, 1.0), (0, 3, 2.0),
          (1, 1, 3.0), (1, 4, ~1.0),
          (2, 0, 1.1), (2, 3, 1.9),
          (3, 2, 4.0),
          (4, 1, 2.8), (4, 4, ~1.2),
          (5, 0, 0.0) (* empty/zero row *)
        ]
      }
      val spQuery = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 3, cols = 5,
        entries = [
          (0, 0, 1.0), (0, 3, 2.0),
          (1, 1, 2.9), (1, 4, ~1.1),
          (2, 2, 3.5)
        ]
      }
      val denseTrain = SparseMat.toTensor spTrain
      val denseQuery = SparseMat.toTensor spQuery
      val metrics = [
        ("Sparse Euclidean", MlNeighbors.MetricEuclidean, 1.5),
        ("Sparse SqEuclidean", MlNeighbors.MetricSqEuclidean, 2.0),
        ("Sparse Manhattan", MlNeighbors.MetricManhattan, 2.0),
        ("Sparse Chebyshev", MlNeighbors.MetricChebyshev, 1.0),
        ("Sparse Minkowski3", MlNeighbors.MetricMinkowski 3.0, 1.5),
        ("Sparse Cosine", MlNeighbors.MetricCosine, 0.5)
      ]
    in
      List.app (fn (name, met, rad) =>
        let
          val dIdx = MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = met, leafSize = 10}
                       (MlMatrix.Dense denseTrain)
          val sIdx = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = met, leafSize = 10}
                       (MlMatrix.Sparse spTrain)
          val refKnn = MlNeighbors.kneighbors dIdx {x = MlMatrix.Dense denseQuery, nNeighbors = 3}
          val ssKnn = MlNeighbors.kneighbors sIdx {x = MlMatrix.Sparse spQuery, nNeighbors = 3}
          val sdKnn = MlNeighbors.kneighbors sIdx {x = MlMatrix.Dense denseQuery, nNeighbors = 3}
          val dsKnn = MlNeighbors.kneighbors dIdx {x = MlMatrix.Sparse spQuery, nNeighbors = 3}

          val refRad = MlNeighbors.radiusNeighbors dIdx {x = MlMatrix.Dense denseQuery, radius = rad}
          val ssRad = MlNeighbors.radiusNeighbors sIdx {x = MlMatrix.Sparse spQuery, radius = rad}
          val dsRad = MlNeighbors.radiusNeighbors dIdx {x = MlMatrix.Sparse spQuery, radius = rad}

          (* Non-CSR (COO / CSC) sparse inputs against Dense Brute and Sparse Brute *)
          val spQueryCoo = SparseMat.toCoo spQuery
          val spQueryCsc = SparseMat.toCsc spQuery
          val spTrainCoo = SparseMat.toCoo spTrain
          val sCooIdx = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = met, leafSize = 10}
                          (MlMatrix.Sparse spTrainCoo)
          val dsCooKnn = MlNeighbors.kneighbors dIdx {x = MlMatrix.Sparse spQueryCoo, nNeighbors = 3}
          val dsCscKnn = MlNeighbors.kneighbors dIdx {x = MlMatrix.Sparse spQueryCsc, nNeighbors = 3}
          val dsCooRad = MlNeighbors.radiusNeighbors dIdx {x = MlMatrix.Sparse spQueryCoo, radius = rad}
          val dsCscRad = MlNeighbors.radiusNeighbors dIdx {x = MlMatrix.Sparse spQueryCsc, radius = rad}
          val ssCooKnn = MlNeighbors.kneighbors sCooIdx {x = MlMatrix.Sparse spQueryCsc, nNeighbors = 3}
          val ssCooRad = MlNeighbors.radiusNeighbors sCooIdx {x = MlMatrix.Sparse spQueryCsc, radius = rad}
        in
          check (name ^ " sparse-sparse indices",
            Tensor.toList (#indices refKnn) = Tensor.toList (#indices ssKnn));
          check (name ^ " sparse-sparse distances",
            Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
              (#distances refKnn, #distances ssKnn));
          check (name ^ " sparse-dense indices",
            Tensor.toList (#indices refKnn) = Tensor.toList (#indices sdKnn));
          check (name ^ " dense-sparse indices",
            Tensor.toList (#indices refKnn) = Tensor.toList (#indices dsKnn));
          check (name ^ " dense-sparse COO/CSC kneighbors indices & distances",
            Tensor.toList (#indices refKnn) = Tensor.toList (#indices dsCooKnn)
            andalso Tensor.toList (#indices refKnn) = Tensor.toList (#indices dsCscKnn)
            andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
                      (#distances refKnn, #distances dsCooKnn)
            andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
                      (#distances refKnn, #distances dsCscKnn));
          check (name ^ " sparse-sparse COO/CSC kneighbors indices",
            Tensor.toList (#indices refKnn) = Tensor.toList (#indices ssCooKnn));
          check (name ^ " sparse radius row 0 indices",
            Tensor.toList (Vector.sub (#indices refRad, 0)) =
            Tensor.toList (Vector.sub (#indices ssRad, 0))
            andalso Tensor.toList (Vector.sub (#indices refRad, 0)) =
                    Tensor.toList (Vector.sub (#indices dsRad, 0))
            andalso Tensor.toList (Vector.sub (#indices refRad, 0)) =
                    Tensor.toList (Vector.sub (#indices dsCooRad, 0))
            andalso Tensor.toList (Vector.sub (#indices refRad, 0)) =
                    Tensor.toList (Vector.sub (#indices dsCscRad, 0))
            andalso Tensor.toList (Vector.sub (#indices refRad, 0)) =
                    Tensor.toList (Vector.sub (#indices ssCooRad, 0)))
        end) metrics;

      (* kneighborsGraph connectivity and distance modes *)
      let
        val idx = MlNeighbors.fitIndex MlNeighbors.defaultIndexConfig (MlMatrix.Dense denseTrain)
        val gConn = MlNeighbors.kneighborsGraph idx {x = MlMatrix.Dense denseTrain, nNeighbors = 2, mode = "connectivity"}
        val gDist = MlNeighbors.kneighborsGraph idx {x = MlMatrix.Dense denseTrain, nNeighbors = 2, mode = "distance"}
        val gConnT = SparseMat.toTensor gConn
        val rowSums = Tensor.sum {axes = SOME [1], keepdims = false} gConnT
      in
        check ("kneighborsGraph connectivity shape and nnz",
          SparseMat.rows gConn = 6
          andalso SparseMat.cols gConn = 6
          andalso SparseMat.nnz gConn = 12
          andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                  (rowSums, Tensor.full TensorDtype.f64 ([6], 2.0)));
        check ("kneighborsGraph distance preserves zero self-edge",
          SparseMat.rows gDist = 6
          andalso SparseMat.cols gDist = 6
          andalso SparseMat.nnz gDist = 12
          andalso approx (1.0e~12, Tensor.get (SparseMat.toTensor gDist, [0, 0]), 0.0)
          andalso Tensor.get (SparseMat.toTensor gDist, [0, 2]) > 0.0)
      end
    end

  fun testClassifiersRegressorsAndNearestCentroid () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val cfgUniform : MlNeighbors.knn_config = {
        nNeighbors = 5,
        weights = MlNeighbors.UniformWeights,
        algo = MlNeighbors.KdTree,
        metric = MlNeighbors.MetricEuclidean,
        leafSize = 15
      }
      val cfgDist : MlNeighbors.knn_config = {
        nNeighbors = 5,
        weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.BallTree,
        metric = MlNeighbors.MetricEuclidean,
        leafSize = 15
      }
      val knnU = MlNeighbors.fitKnnClassifier cfgUniform (x, y)
      val knnD = MlNeighbors.fitKnnClassifier cfgDist (x, y)
      val predU = MlNeighbors.predictKnnClassifier knnU x
      val predD = MlNeighbors.predictKnnClassifier knnD x
      val probaD = MlNeighbors.predictProbaKnn knnD x
      val accU = MlMetrics.accuracy {yTrue = y, yPred = predU, sampleWeight = NONE}
      val accD = MlMetrics.accuracy {yTrue = y, yPred = predD, sampleWeight = NONE}

      (* Exact match zero-distance weighting check *)
      val xToy = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        0.1, 0.0,
        0.2, 0.0,
        10.0, 10.0
      ])
      val yToy = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [10, 20, 20, 20])
      val toyKnn = MlNeighbors.fitKnnClassifier {
        nNeighbors = 3, weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 10
      } (xToy, yToy)
      val toyQuery = Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0])
      val toyProba = MlNeighbors.predictProbaKnn toyKnn toyQuery
      val toyPred = MlNeighbors.predictKnnClassifier toyKnn toyQuery

      (* KNeighborsRegressor *)
      val xReg = Tensor.fromList TensorDtype.f64 ([5, 1], [0.0, 1.0, 2.0, 3.0, 4.0])
      val yReg = Tensor.fromList TensorDtype.f64 ([5], [0.0, 2.0, 4.0, 6.0, 8.0])
      val knnReg = MlNeighbors.fitKnnRegressor {
        nNeighbors = 2, weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricEuclidean, leafSize = 2
      } (xReg, yReg)
      val yRegPred = MlNeighbors.predictKnnRegressor knnReg
                       (Tensor.fromList TensorDtype.f64 ([2, 1], [0.5, 2.0]))

      (* RadiusNeighborsClassifier with outlierLabel and RadiusNeighborsRegressor *)
      val radClf = MlNeighbors.fitRadiusClassifier {
        radius = 0.5, weights = MlNeighbors.UniformWeights,
        algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricEuclidean,
        leafSize = 10, outlierLabel = SOME (Int64.fromInt ~1)
      } (xToy, yToy)
      val radPred = MlNeighbors.predictRadiusClassifier radClf
                      (Tensor.fromList TensorDtype.f64 ([2, 2], [0.15, 0.0, 50.0, 50.0]))

      val radReg = MlNeighbors.fitRadiusRegressor {
        radius = 1.1, weights = MlNeighbors.UniformWeights,
        algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricEuclidean,
        leafSize = 2, outlierLabel = NONE
      } (xReg, yReg)
      val radRegPred = MlNeighbors.predictRadiusRegressor radReg
                         (Tensor.fromList TensorDtype.f64 ([1, 1], [1.0]))

      (* NearestCentroid: standard, Manhattan median, and shrinkThreshold *)
      val nc = MlNeighbors.fitNearestCentroid {metric = MlNeighbors.MetricEuclidean, shrinkThreshold = NONE} (x, y)
      val ncAcc = MlMetrics.accuracy {yTrue = y, yPred = MlNeighbors.predictNearestCentroid nc x, sampleWeight = NONE}
      val ncMan = MlNeighbors.fitNearestCentroid {metric = MlNeighbors.MetricManhattan, shrinkThreshold = NONE} (x, y)
      val {centroids = cMan, ...} = MlNeighbors.centroids ncMan
      val ncShrinkNone = MlNeighbors.fitNearestCentroid {metric = MlNeighbors.MetricEuclidean, shrinkThreshold = NONE} (x, y)
      val ncShrinkLarge = MlNeighbors.fitNearestCentroid {metric = MlNeighbors.MetricEuclidean, shrinkThreshold = SOME 100.0} (x, y)
      val {centroids = cNone, ...} = MlNeighbors.centroids ncShrinkNone
      val {centroids = cShrunk, ...} = MlNeighbors.centroids ncShrinkLarge
      val overallMean = Tensor.mean {axes = SOME [0], keepdims = true} x
      val overallBroadcast = Tensor.broadcastTo (overallMean, [3, 4])

      (* MlPipe integration *)
      val pipeClf = MlPipe.pipelineClassifier ([], MlNeighbors.asKnnClassifier cfgUniform)
      val fPipeClf = #fit pipeClf (x, y, NONE)
      val pipeNc = MlNeighbors.asNearestCentroid {metric = MlNeighbors.MetricEuclidean, shrinkThreshold = NONE}
      val fPipeNc = #fit pipeNc (x, y, NONE)
      val pipeReg = MlNeighbors.asKnnRegressor {
        nNeighbors = 2, weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 10
      }
      val fPipeReg = #fit pipeReg (xReg, yReg, NONE)
      val pipeRadClf = MlNeighbors.asRadiusClassifier {
        radius = 1.0, weights = MlNeighbors.UniformWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean,
        leafSize = 10, outlierLabel = SOME (Int64.fromInt ~1)
      }
      val fPipeRadClf = #fit pipeRadClf (xToy, yToy, NONE)
      val pipeRadReg = MlNeighbors.asRadiusRegressor {
        radius = 1.1, weights = MlNeighbors.UniformWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean,
        leafSize = 10, outlierLabel = NONE
      }
      val fPipeRadReg = #fit pipeRadReg (xReg, yReg, NONE)
    in
      check ("KnnClassifier on Iris",
        accU > 0.95 andalso approx (1.0e~12, accD, 1.0) andalso Tensor.shape probaD = [150, 3]);
      check ("DistanceWeights zero-distance exact match gets 1.0 prob",
        Tensor.get (toyPred, [0]) = Int64.fromInt 10
        andalso approx (1.0e~12, Tensor.get (toyProba, [0, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (toyProba, [0, 1]), 0.0));
      check ("KnnRegressor interpolation and exact point",
        approx (1.0e~12, Tensor.get (yRegPred, [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (yRegPred, [1]), 4.0));
      check ("RadiusClassifier predicts neighborhood and outlierLabel",
        Tensor.get (radPred, [0]) = Int64.fromInt 20
        andalso Tensor.get (radPred, [1]) = Int64.fromInt ~1);
      check ("RadiusRegressor predicts neighborhood mean",
        approx (1.0e~12, Tensor.get (radRegPred, [0]), 2.0));
      check ("NearestCentroid Iris accuracy and shrinkThreshold",
        ncAcc > 0.90
        andalso Tensor.shape cMan = [3, 4]
        andalso not (Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false} (cNone, cShrunk))
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (cShrunk, overallBroadcast));
      check ("MlPipe adapters",
        MlMetrics.accuracy {yTrue = y, yPred = #predict fPipeClf x, sampleWeight = NONE} > 0.95
        andalso isSome (#predictProba fPipeClf)
        andalso isSome (#decisionFunction fPipeNc)
        andalso approx (1.0e~12, Tensor.get (#predict fPipeReg (Tensor.fromList TensorDtype.f64 ([1, 1], [0.5])), [0]), 1.0)
        andalso Tensor.get (#predict fPipeRadClf (Tensor.fromList TensorDtype.f64 ([1, 2], [50.0, 50.0])), [0]) = Int64.fromInt ~1
        andalso approx (1.0e~12, Tensor.get (#predict fPipeRadReg (Tensor.fromList TensorDtype.f64 ([1, 1], [1.0])), [0]), 2.0))
    end

  fun testErrorHandling () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([4, 3], [
        1.0, 0.0, 0.0,
        0.0, 1.0, 0.0,
        0.0, 0.0, 1.0,
        1.0, 1.0, 1.0
      ])
      val y = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 0, 1])
      val sp = SparseMat.fromTensor {tol = 0.0} x
      val idx = MlNeighbors.fitIndex MlNeighbors.defaultIndexConfig (MlMatrix.Dense x)
      val nonSpd = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 2.0, 0.0,
        2.0, 1.0, 0.0,
        0.0, 0.0, 1.0
      ])
      val asym = Tensor.fromList TensorDtype.f64 ([3, 3], [
        2.0, 1.0, 0.0,
        0.0, 2.0, 0.0,
        0.0, 0.0, 2.0
      ])
      val radNoOutlier = MlNeighbors.fitRadiusClassifier {
        radius = 0.01, weights = MlNeighbors.UniformWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean,
        leafSize = 10, outlierLabel = NONE
      } (x, y)
    in
      Expect.raises ("leafSize < 1", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = MlNeighbors.MetricEuclidean, leafSize = 0} (MlMatrix.Dense x));
      Expect.raises ("Minkowski p <= 0", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricMinkowski 0.0, leafSize = 10} (MlMatrix.Dense x));
      Expect.raises ("KdTree with Cosine rejected", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricCosine, leafSize = 10} (MlMatrix.Dense x));
      Expect.raises ("KdTree with Minkowski 0.5 rejected", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricMinkowski 0.5, leafSize = 10} (MlMatrix.Dense x));
      Expect.raises ("BallTree with Minkowski 0.5 rejected", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricMinkowski 0.5, leafSize = 10} (MlMatrix.Dense x));
      Expect.raises ("KdTree on Sparse rejected", isMlErr MlError.UnsupportedOperation,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricEuclidean, leafSize = 10} (MlMatrix.Sparse sp));
      Expect.raises ("BallTree on Sparse rejected", isMlErr MlError.UnsupportedOperation,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricEuclidean, leafSize = 10} (MlMatrix.Sparse sp));
      Expect.raises ("Haversine with 3 features rejected", isMlErr MlError.ShapeMismatch,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricHaversine, leafSize = 10} (MlMatrix.Dense x));
      Expect.raises ("Mahalanobis non-SPD rejected", isMlErr MlError.SingularCovariance,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricMahalanobis nonSpd, leafSize = 10} (MlMatrix.Dense x));
      Expect.raises ("Mahalanobis asymmetric rejected", isMlErr MlError.SingularCovariance,
        fn () => MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricMahalanobis asym, leafSize = 10} (MlMatrix.Dense x));
      Expect.raises ("nNeighbors > nTrain rejected", isMlErr MlError.InvalidInput,
        fn () => MlNeighbors.kneighbors idx {x = MlMatrix.Dense x, nNeighbors = 5});
      Expect.raises ("nNeighbors <= 0 rejected", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.kneighbors idx {x = MlMatrix.Dense x, nNeighbors = 0});
      Expect.raises ("radius < 0 rejected", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.radiusNeighbors idx {x = MlMatrix.Dense x, radius = ~0.1});
      Expect.raises ("kneighborsGraph invalid mode", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.kneighborsGraph idx {x = MlMatrix.Dense x, nNeighbors = 2, mode = "bogus"});
      Expect.raises ("query feature mismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlNeighbors.kneighbors idx {x = MlMatrix.Dense (Tensor.ones TensorDtype.f64 [2, 2]), nNeighbors = 1});
      Expect.raises ("radiusClassifier empty neighborhood without outlierLabel", isMlErr MlError.InvalidInput,
        fn () => MlNeighbors.predictRadiusClassifier radNoOutlier (Tensor.fromList TensorDtype.f64 ([1, 3], [50.0, 50.0, 50.0])));
      Expect.raises ("shrinkThreshold < 0 rejected", isMlErr MlError.InvalidConfig,
        fn () => MlNeighbors.fitNearestCentroid {metric = MlNeighbors.MetricEuclidean, shrinkThreshold = SOME ~1.0} (x, y))
    end

  fun testAuditEdgeCasesAndNumericalStability () =
    let
      (* 1. Extreme-scale (1e200 and 1e-200) Euclidean & Cosine parity across Brute/KdTree/BallTree/Sparse *)
      val xBig = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        3.0e200, 4.0e200,
        6.0e200, 8.0e200,
        ~4.0e200, 3.0e200
      ])
      val qBig = Tensor.fromList TensorDtype.f64 ([2, 2], [
        0.0, 0.0,
        3.0e200, 4.0e200
      ])
      val xSmall = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        3.0e~200, 4.0e~200,
        6.0e~200, 8.0e~200,
        ~4.0e~200, 3.0e~200
      ])
      val qSmall = Tensor.fromList TensorDtype.f64 ([2, 2], [
        0.0, 0.0,
        3.0e~200, 4.0e~200
      ])
      val bigBruteEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xBig))
        {x = MlMatrix.Dense qBig, nNeighbors = 3}
      val bigKdEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xBig))
        {x = MlMatrix.Dense qBig, nNeighbors = 3}
      val bigBallEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xBig))
        {x = MlMatrix.Dense qBig, nNeighbors = 3}
      val bigSpEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 1}
          (MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} xBig)))
        {x = MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} qBig), nNeighbors = 3}
      val smallBruteEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xSmall))
        {x = MlMatrix.Dense qSmall, nNeighbors = 3}
      val smallKdEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xSmall))
        {x = MlMatrix.Dense qSmall, nNeighbors = 3}
      val smallBallEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xSmall))
        {x = MlMatrix.Dense qSmall, nNeighbors = 3}
      val smallSpEuc = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 1}
          (MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} xSmall)))
        {x = MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} qSmall), nNeighbors = 3}

      val bigBruteCos = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricCosine, leafSize = 1} (MlMatrix.Dense xBig))
        {x = MlMatrix.Dense qBig, nNeighbors = 4}
      val bigBallCos = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricCosine, leafSize = 1} (MlMatrix.Dense xBig))
        {x = MlMatrix.Dense qBig, nNeighbors = 4}
      val bigSpCos = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricCosine, leafSize = 1}
          (MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} xBig)))
        {x = MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} qBig), nNeighbors = 4}
      val smallBruteCos = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricCosine, leafSize = 1} (MlMatrix.Dense xSmall))
        {x = MlMatrix.Dense qSmall, nNeighbors = 4}
      val smallBallCos = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricCosine, leafSize = 1} (MlMatrix.Dense xSmall))
        {x = MlMatrix.Dense qSmall, nNeighbors = 4}
      val smallSpCos = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.Brute, metric = MlNeighbors.MetricCosine, leafSize = 1}
          (MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} xSmall)))
        {x = MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} qSmall), nNeighbors = 4}

      (* 2. DistanceWeights with subnormal tiny distances (1e-312, 1/d = +Inf) and all-+Inf distances (SqEuclidean on 1e200) *)
      val xTiny = Tensor.fromList TensorDtype.f64 ([3, 1], [1.0e~312, 2.0e~312, 4.0e~312])
      val yCls3 = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 1, 1])
      val yReg3 = Tensor.fromList TensorDtype.f64 ([3], [10.0, 20.0, 40.0])
      val qZero = Tensor.fromList TensorDtype.f64 ([1, 1], [0.0])
      val clfTiny = MlNeighbors.fitKnnClassifier {
        nNeighbors = 3, weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 5
      } (xTiny, yCls3)
      val regTiny = MlNeighbors.fitKnnRegressor {
        nNeighbors = 3, weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 5
      } (xTiny, yReg3)
      val probaTiny = MlNeighbors.predictProbaKnn clfTiny qZero
      val predClsTiny = MlNeighbors.predictKnnClassifier clfTiny qZero
      val predRegTiny = MlNeighbors.predictKnnRegressor regTiny qZero

      val xInfDist = Tensor.fromList TensorDtype.f64 ([3, 1], [1.0e200, 2.0e200, 3.0e200])
      val clfInf = MlNeighbors.fitKnnClassifier {
        nNeighbors = 3, weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricSqEuclidean, leafSize = 5
      } (xInfDist, yCls3)
      val regInf = MlNeighbors.fitKnnRegressor {
        nNeighbors = 3, weights = MlNeighbors.DistanceWeights,
        algo = MlNeighbors.Brute, metric = MlNeighbors.MetricSqEuclidean, leafSize = 5
      } (xInfDist, yReg3)
      val probaInf = MlNeighbors.predictProbaKnn clfInf qZero
      val predRegInf = MlNeighbors.predictKnnRegressor regInf qZero

      (* 3. Collinear & exact-boundary radius queries (Euclidean, Minkowski 3, Haversine) *)
      val xCol = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.0, 0.0,
        1.0, 0.0,
        2.0, 0.0,
        3.0, 0.0,
        4.0, 0.0,
        5.0, 0.0
      ])
      val qCol = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 2.5, 0.0])
      val xGeo = Tensor.fromList TensorDtype.f64 ([5, 2], [
        0.0, 0.0,
        0.0, 0.5,
        0.5, 0.0,
        0.5, 0.5,
        ~0.5, ~0.5
      ])
      val qGeo = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 0.0, 0.25, 0.25])

      (* 4. NearestCentroid Manhattan with shrinkThreshold = SOME 0.0 matches NONE (median) *)
      val xNc = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.0, 0.0,
        1.0, 1.0,
        100.0, 100.0,
        10.0, 10.0,
        11.0, 11.0,
        12.0, 12.0
      ])
      val yNc = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])
      val ncNone = MlNeighbors.fitNearestCentroid {metric = MlNeighbors.MetricManhattan, shrinkThreshold = NONE} (xNc, yNc)
      val ncZero = MlNeighbors.fitNearestCentroid {metric = MlNeighbors.MetricManhattan, shrinkThreshold = SOME 0.0} (xNc, yNc)

      (* 5. BallTree 1e308 center overflow guard + 1-point & all-duplicate trees *)
      val xMax = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0e308, ~1.0e308,
        1.0e308, ~1.0e308,
        ~1.0e308, 1.0e308,
        0.0, 0.0
      ])
      val ballMax = MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricEuclidean, leafSize = 1}
                      (MlMatrix.Dense xMax)
      val resMax = MlNeighbors.kneighbors ballMax {x = MlMatrix.Dense (Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0])), nNeighbors = 2}
      val xOne = Tensor.fromList TensorDtype.f64 ([1, 2], [3.0, 4.0])
      val resOneKd = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xOne))
        {x = MlMatrix.Dense xOne, nNeighbors = 1}
      val resOneBall = MlNeighbors.kneighbors
        (MlNeighbors.fitIndex {algo = MlNeighbors.BallTree, metric = MlNeighbors.MetricEuclidean, leafSize = 1} (MlMatrix.Dense xOne))
        {x = MlMatrix.Dense xOne, nNeighbors = 1}
    in
      check ("Euclidean 1e200 Brute exact distance",
        approx (1.0e188, Tensor.get (#distances bigBruteEuc, [0, 1]), 5.0e200));
      check ("Euclidean 1e200 KdTree parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 0.0, equalNan = false} (#distances bigBruteEuc, #distances bigKdEuc));
      check ("Euclidean 1e200 BallTree parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 0.0, equalNan = false} (#distances bigBruteEuc, #distances bigBallEuc));
      check ("Euclidean 1e200 Sparse parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 0.0, equalNan = false} (#distances bigBruteEuc, #distances bigSpEuc));
      check ("Euclidean 1e-200 Brute exact distance (no underflow)",
        approx (1.0e~212, Tensor.get (#distances smallBruteEuc, [0, 1]), 5.0e~200));
      check ("Euclidean 1e-200 KdTree parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 0.0, equalNan = false} (#distances smallBruteEuc, #distances smallKdEuc));
      check ("Euclidean 1e-200 BallTree parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 0.0, equalNan = false} (#distances smallBruteEuc, #distances smallBallEuc));
      check ("Euclidean 1e-200 Sparse parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 0.0, equalNan = false} (#distances smallBruteEuc, #distances smallSpEuc));

      check ("Cosine 1e200 BallTree parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (#distances bigBruteCos, #distances bigBallCos));
      check ("Cosine 1e200 Sparse parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (#distances bigBruteCos, #distances bigSpCos));
      check ("Cosine 1e-200 BallTree parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (#distances smallBruteCos, #distances smallBallCos));
      check ("Cosine 1e-200 Sparse parity",
        Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (#distances smallBruteCos, #distances smallSpCos));
      check ("Cosine 1e-200 parallel query distance ~ 0",
        approx (1.0e~11, Tensor.get (#distances smallBallCos, [1, 0]), 0.0));

      (* Subnormal DistanceWeights: weights proportional to [1, 1/2, 1/4] -> sum 7/4, p0=4/7, p1=3/7, y=(10+10+10)/1.75=120/7 *)
      check ("DistanceWeights subnormal proba finite & exact",
        approx (1.0e~7, Tensor.get (probaTiny, [0, 0]), 4.0 / 7.0)
        andalso approx (1.0e~7, Tensor.get (probaTiny, [0, 1]), 3.0 / 7.0));
      check ("DistanceWeights subnormal class prediction",
        Tensor.get (predClsTiny, [0]) = Int64.fromInt 0);
      check ("DistanceWeights subnormal regressor exact",
        approx (1.0e~7, Tensor.get (predRegTiny, [0]), 120.0 / 7.0));

      (* All-posInf DistanceWeights: uniform fallback [1/3, 2/3] and mean 70/3 *)
      check ("DistanceWeights all-posInf proba finite & uniform",
        approx (1.0e~9, Tensor.get (probaInf, [0, 0]), 1.0 / 3.0)
        andalso approx (1.0e~9, Tensor.get (probaInf, [0, 1]), 2.0 / 3.0));
      check ("DistanceWeights all-posInf regressor finite & mean",
        approx (1.0e~9, Tensor.get (predRegInf, [0]), 70.0 / 3.0));

      assertRadiusParity ("Collinear boundary Euclidean", MlNeighbors.MetricEuclidean,
        [MlNeighbors.KdTree, MlNeighbors.BallTree], xCol, qCol, 1.5, 1);
      assertRadiusParity ("Collinear boundary Minkowski3", MlNeighbors.MetricMinkowski 3.0,
        [MlNeighbors.KdTree, MlNeighbors.BallTree], xCol, qCol, 2.0, 1);
      assertRadiusParity ("Haversine boundary BallTree", MlNeighbors.MetricHaversine,
        [MlNeighbors.BallTree], xGeo, qGeo, 0.5, 1);

      check ("NearestCentroid Manhattan shrinkThreshold=SOME 0 matches NONE",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (#centroids (MlNeighbors.centroids ncNone), #centroids (MlNeighbors.centroids ncZero)));

      check ("BallTree 1e308 query exact self-match",
        Tensor.get (#indices resMax, [0, 0]) = Int64.fromInt 3
        andalso approx (1.0e~12, Tensor.get (#distances resMax, [0, 0]), 0.0));
      check ("1-point KdTree and BallTree exact match",
        Tensor.get (#indices resOneKd, [0, 0]) = Int64.fromInt 0
        andalso Tensor.get (#indices resOneBall, [0, 0]) = Int64.fromInt 0)
    end

  val tests =
    Test.describe "ml/neighbors"
      [Test.it "tree-brute-parity-minkowski" testTreeBruteParityMinkowski,
       Test.it "balltree-brute-special-metrics" testBallTreeAndBruteSpecialMetrics,
       Test.it "sparse-csr-and-graph" testSparseCsrQueriesAndGraph,
       Test.it "classifiers-regressors-centroid" testClassifiersRegressorsAndNearestCentroid,
       Test.it "error-handling" testErrorHandling,
       Test.it "audit-edge-cases-and-numerical-stability" testAuditEdgeCasesAndNumericalStability]
end

structure MlNeighborsTestsMain =
  Main (struct val name = "ml/neighbors" val tests = MlNeighborsTests.tests end)
val () = MlNeighborsTestsMain.main ()
