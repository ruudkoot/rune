(* libraries: test/unit random tensor sparse math/float stats/core ml *)
(* Unit tests for MlError, MlMatrix, and MlDataset. *)
structure MlCoreTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.Error {code, ...} => code = expectedCode
    | _ => false

  fun testMlError () =
    let
      val lim = MlLimits.default
      val strLim = MlLimits.strict
      val unlLim = MlLimits.unlimited
      val msg = MlError.format {code = MlError.NonFiniteInput, message = "bad nan"}
      val badIntLim : MlLimits.t = {
        maxSamples = 0, maxFeatures = 10, maxClasses = 10, maxTrees = 10,
        maxTreeDepth = 4, maxNodes = 100, maxSupportVectors = 100,
        maxBins = 16, maxClusters = 10, maxComponents = 10, maxIter = 100,
        maxBytes = IntInf.fromInt 1024, maxJsonDepth = 16, maxPmmlDepth = 16
      }
      val badBytesLim : MlLimits.t = {
        maxSamples = 10, maxFeatures = 10, maxClasses = 10, maxTrees = 10,
        maxTreeDepth = 4, maxNodes = 100, maxSupportVectors = 100,
        maxBins = 16, maxClusters = 10, maxComponents = 10, maxIter = 100,
        maxBytes = IntInf.fromInt ~1, maxJsonDepth = 16, maxPmmlDepth = 16
      }
    in
      check ("codeToString",
        MlError.codeToString MlError.InvalidConfig = "InvalidConfig"
        andalso MlError.codeToString MlError.LimitExceeded = "LimitExceeded"
        andalso MlError.codeToString MlError.UnsupportedOperation = "UnsupportedOperation");
      check ("format", msg = "[NonFiniteInput] bad nan");
      check ("defaultLimits",
        #maxSamples lim = 10000000
        andalso #maxFeatures lim = 1000000
        andalso #maxBins lim = 256
        andalso #maxTreeDepth lim = 64
        andalso #maxBytes lim = IntInf.fromInt 536870912
        andalso #maxSamples strLim <= #maxSamples lim
        andalso #maxSamples unlLim >= #maxSamples lim);
      MlLimits.validate lim;
      MlLimits.validate strLim;
      MlLimits.validate unlLim;
      check ("MlLimits.validate accepts default/strict/unlimited", true);
      Expect.raises ("MlLimits.validate rejects maxSamples=0", isMlErr MlError.InvalidConfig,
        fn () => MlLimits.validate badIntLim);
      Expect.raises ("MlLimits.validate rejects maxBytes<0", isMlErr MlError.InvalidConfig,
        fn () => MlLimits.validate badBytesLim);
      Expect.raises ("fail raises MlError.Error", isMlErr MlError.EmptyData,
        fn () => MlError.fail (MlError.EmptyData, "empty"))
    end

  fun testMlMatrix () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, 2.0,
        3.0, 4.0,
        5.0, 6.0,
        7.0, 8.0
      ])
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val xNan = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, nan, 2.0, 3.0])
      val xInf = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, posInf, 2.0, 3.0])
      val sp = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 3, cols = 2,
        entries = [(0, 0, 2.0), (1, 1, ~1.5), (2, 0, 4.0)]
      }
      val dDense = MlMatrix.Dense x
      val dSparse = MlMatrix.Sparse sp
      val yLbl = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [2, 0, 2, 1])
      val {classes, counts} = MlMatrix.validateLabels (4, yLbl)
      val wDefault = MlMatrix.validateWeights (4, NONE)
      val wCustom = MlMatrix.validateWeights (4, SOME (Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 0.0, 3.0])))
      val idx = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [3, 0, 2])
      val xTaken = MlMatrix.takeRows (x, idx)
      val spTaken = MlMatrix.takeRowsDesign (dSparse, Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [2, 0]))
      val yTaken = MlMatrix.takeLabels (yLbl, idx)
      val t2d = Tensor.fromList TensorDtype.f64 ([4, 2], [10.0, 11.0, 20.0, 21.0, 30.0, 31.0, 40.0, 41.0])
      val t2dTaken = MlMatrix.takeTargets (t2d, idx)
    in
      check ("nSamples and nFeatures",
        MlMatrix.nSamples dDense = 4 andalso MlMatrix.nFeatures dDense = 2
        andalso MlMatrix.nSamples dSparse = 3 andalso MlMatrix.nFeatures dSparse = 2);
      check ("toDense matches sparse",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (MlMatrix.toDense dSparse, SparseMat.toTensor sp));
      check ("validateDense2d valid and allowNaN",
        MlMatrix.validateDense2d {allowNaN = false} x = (4, 2)
        andalso MlMatrix.validateDense2d {allowNaN = true} xNan = (2, 2));
      Expect.raises ("validateDense2d rejects NaN when allowNaN=false",
        isMlErr MlError.NonFiniteInput,
        fn () => MlMatrix.validateDense2d {allowNaN = false} xNan);
      Expect.raises ("validateDense2d rejects Inf even when allowNaN=true",
        isMlErr MlError.NonFiniteInput,
        fn () => MlMatrix.validateDense2d {allowNaN = true} xInf);
      Expect.raises ("validateDense2d rejects empty",
        isMlErr MlError.EmptyData,
        fn () => MlMatrix.validateDense2d {allowNaN = false} (Tensor.zeros TensorDtype.f64 [0, 3]));
      Expect.raises ("validateDense2d rejects 1-D",
        isMlErr MlError.ShapeMismatch,
        fn () => MlMatrix.validateDense2d {allowNaN = false} (Tensor.zeros TensorDtype.f64 [4]));
      check ("validateSparse", MlMatrix.validateSparse sp = (3, 2));
      check ("validateLabels sorted classes and counts",
        Tensor.toList classes = List.map Int64.fromInt [0, 1, 2]
        andalso Tensor.toList counts = List.map Int64.fromInt [1, 1, 2]);
      check ("validateTarget1d and 2d",
        (MlMatrix.validateTarget1d (4, Tensor.ones TensorDtype.f64 [4]);
         MlMatrix.validateTarget2d (4, t2d) = 2));
      check ("validateWeights",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (wDefault, Tensor.ones TensorDtype.f64 [4])
        andalso approx (1.0e~12, Tensor.get (wCustom, [3]), 3.0));
      Expect.raises ("validateWeights rejects negative",
        isMlErr MlError.InvalidInput,
        fn () => MlMatrix.validateWeights (2, SOME (Tensor.fromList TensorDtype.f64 ([2], [1.0, ~0.1]))));
      Expect.raises ("validateWeights rejects zero sum",
        isMlErr MlError.InvalidInput,
        fn () => MlMatrix.validateWeights (2, SOME (Tensor.zeros TensorDtype.f64 [2])));
      check ("takeRows and takeLabels and takeTargets",
        Tensor.shape xTaken = [3, 2]
        andalso approx (1.0e~12, Tensor.get (xTaken, [0, 0]), 7.0)
        andalso approx (1.0e~12, Tensor.get (xTaken, [1, 1]), 2.0)
        andalso Tensor.toList yTaken = List.map Int64.fromInt [1, 2, 2]
        andalso Tensor.shape t2dTaken = [3, 2]
        andalso approx (1.0e~12, Tensor.get (t2dTaken, [0, 1]), 41.0));
      check ("takeRowsDesign sparse",
        MlMatrix.nSamples spTaken = 2
        andalso approx (1.0e~12, Tensor.get (MlMatrix.toDense spTaken, [0, 0]), 4.0)
        andalso approx (1.0e~12, Tensor.get (MlMatrix.toDense spTaken, [1, 0]), 2.0));
      Expect.raises ("takeRows rejects negative index",
        isMlErr MlError.InvalidInput,
        fn () => MlMatrix.takeRows (x, Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt ~1])));
      Expect.raises ("takeRows rejects out of range index",
        isMlErr MlError.InvalidInput,
        fn () => MlMatrix.takeRows (x, Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 4])));
      Expect.raises ("validateWeights rejects overflowing weight sum",
        isMlErr MlError.InvalidInput,
        fn () => MlMatrix.validateWeights (2, SOME (Tensor.fromList TensorDtype.f64 ([2], [1.0e308, 1.0e308]))))
    end

  fun testBenchmarks () =
    let
      val iris = MlDataset.loadIris ()
      val wine = MlDataset.loadWine ()
      val irisMean = Tensor.mean {axes = SOME [0], keepdims = false} (#x iris)
      val {counts = irisCounts, ...} = MlMatrix.validateLabels (150, #y iris)
      val {counts = wineCounts, ...} = MlMatrix.validateLabels (178, #y wine)
    in
      check ("Iris shapes and names",
        Tensor.shape (#x iris) = [150, 4]
        andalso Tensor.shape (#y iris) = [150]
        andalso Vector.length (#featureNames iris) = 4
        andalso Vector.length (#targetNames iris) = 3
        andalso Tensor.toList irisCounts = List.map Int64.fromInt [50, 50, 50]);
      check ("Iris known values and column means",
        approx (1.0e~12, Tensor.get (#x iris, [0, 0]), 5.1)
        andalso approx (1.0e~12, Tensor.get (#x iris, [149, 3]), 1.8)
        andalso approx (1.0e~4, Tensor.get (irisMean, [0]), 5.84333333333)
        andalso approx (1.0e~4, Tensor.get (irisMean, [1]), 3.05733333333)
        andalso approx (1.0e~4, Tensor.get (irisMean, [2]), 3.758)
        andalso approx (1.0e~4, Tensor.get (irisMean, [3]), 1.19933333333));
      check ("Wine shapes and counts",
        Tensor.shape (#x wine) = [178, 13]
        andalso Tensor.shape (#y wine) = [178]
        andalso Vector.length (#featureNames wine) = 13
        andalso Vector.length (#targetNames wine) = 3
        andalso Tensor.toList wineCounts = List.map Int64.fromInt [59, 71, 48]
        andalso approx (1.0e~6, Tensor.get (#x wine, [0, 0]), 14.23)
        andalso approx (1.0e~6, Tensor.get (#x wine, [0, 12]), 1065.0)
        andalso approx (1.0e~6, Tensor.get (#x wine, [177, 12]), 560.0))
    end

  fun testSyntheticGenerators () =
    let
      val blobs1 = MlDataset.makeBlobs {nSamples = 60, nFeatures = 4, centers = 3, clusterStd = 0.5, seed = 0w42}
      val blobs2 = MlDataset.makeBlobs {nSamples = 60, nFeatures = 4, centers = 3, clusterStd = 0.5, seed = 0w42}
      val moons = MlDataset.makeMoons {nSamples = 40, noise = 0.05, shuffle = true, seed = 0w7}
      val circles = MlDataset.makeCircles {nSamples = 40, noise = 0.0, factor = 0.4, shuffle = false, seed = 0w9}
      val clf = MlDataset.makeClassification {
        nSamples = 80, nFeatures = 10, nInformative = 4, nRedundant = 2,
        nClasses = 3, classSep = 1.5, flipY = 0.05, seed = 0w11
      }
      val reg = MlDataset.makeRegression {
        nSamples = 50, nFeatures = 6, nInformative = 3, nTargets = 1,
        bias = 2.5, noise = 0.0, seed = 0w13
      }
      val yRegFromFormula = Tensor.add (
        Blas.mv (#x reg, #coef reg),
        Tensor.scalar TensorDtype.f64 2.5)
      val regMulti = MlDataset.makeRegression {
        nSamples = 30, nFeatures = 5, nInformative = 3, nTargets = 2,
        bias = ~1.0, noise = 0.1, seed = 0w14
      }
      val f1 = MlDataset.makeFriedman1 {nSamples = 25, nFeatures = 6, noise = 0.0, seed = 0w15}
      val f2 = MlDataset.makeFriedman2 {nSamples = 25, noise = 0.0, seed = 0w16}
      val f3 = MlDataset.makeFriedman3 {nSamples = 25, noise = 0.0, seed = 0w17}
      val swiss = MlDataset.makeSwissRoll {nSamples = 30, noise = 0.0, seed = 0w18}
      val scurve = MlDataset.makeSCurve {nSamples = 30, noise = 0.0, seed = 0w19}
      val sparseU = MlDataset.makeSparseUncorrelated {nSamples = 30, nFeatures = 6, seed = 0w20}
      val lowRank = MlDataset.makeLowRankMatrix {
        nSamples = 20, nFeatures = 10, effectiveRank = 3, tailStrength = 0.1, seed = 0w21
      }
      val {s = lowS, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} lowRank
      (* Exact Friedman1 check on row 0 *)
      val fx0 = Tensor.get (#x f1, [0, 0])
      val fx1 = Tensor.get (#x f1, [0, 1])
      val fx2 = Tensor.get (#x f1, [0, 2])
      val fx3 = Tensor.get (#x f1, [0, 3])
      val fx4 = Tensor.get (#x f1, [0, 4])
      val expectedF1_0 =
        10.0 * Math.sin (Math.pi * fx0 * fx1) + 20.0 * (fx2 - 0.5) * (fx2 - 0.5) +
        10.0 * fx3 + 5.0 * fx4
      (* Circle radius check when noise=0, shuffle=false *)
      val rOut0 = Math.sqrt (
        Tensor.get (#x circles, [0, 0]) * Tensor.get (#x circles, [0, 0]) +
        Tensor.get (#x circles, [0, 1]) * Tensor.get (#x circles, [0, 1]))
      val rIn0 = Math.sqrt (
        Tensor.get (#x circles, [20, 0]) * Tensor.get (#x circles, [20, 0]) +
        Tensor.get (#x circles, [20, 1]) * Tensor.get (#x circles, [20, 1]))
    in
      check ("makeBlobs deterministic and shapes",
        Tensor.shape (#x blobs1) = [60, 4]
        andalso Tensor.shape (#y blobs1) = [60]
        andalso Tensor.shape (#centers blobs1) = [3, 4]
        andalso Tensor.allClose {rtol = 0.0, atol = 0.0, equalNan = false} (#x blobs1, #x blobs2));
      check ("makeMoons and makeCircles shapes and radii",
        Tensor.shape (#x moons) = [40, 2]
        andalso Tensor.shape (#x circles) = [40, 2]
        andalso approx (1.0e~12, rOut0, 1.0)
        andalso approx (1.0e~12, rIn0, 0.4));
      check ("makeClassification shapes",
        Tensor.shape (#x clf) = [80, 10]
        andalso Tensor.shape (#y clf) = [80]);
      check ("makeRegression noiseless exact linear relation and multi-target shape",
        Tensor.shape (#y reg) = [50]
        andalso Tensor.shape (#coef reg) = [6]
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (#y reg, yRegFromFormula)
        andalso Tensor.shape (#y regMulti) = [30, 2]
        andalso Tensor.shape (#coef regMulti) = [5, 2]);
      check ("Friedman1..3 exact formula and shapes",
        Tensor.shape (#x f1) = [25, 6]
        andalso approx (1.0e~11, Tensor.get (#y f1, [0]), expectedF1_0)
        andalso Tensor.shape (#x f2) = [25, 4]
        andalso Tensor.shape (#x f3) = [25, 4]);
      check ("SwissRoll, SCurve, SparseUncorrelated",
        Tensor.shape (#x swiss) = [30, 3]
        andalso Tensor.shape (#t swiss) = [30]
        andalso approx (1.0e~12, Tensor.get (#x swiss, [0, 0]),
          Tensor.get (#t swiss, [0]) * Math.cos (Tensor.get (#t swiss, [0])))
        andalso Tensor.shape (#x scurve) = [30, 3]
        andalso Tensor.shape (#x sparseU) = [30, 6]);
      check ("makeLowRankMatrix singular value decay",
        Tensor.shape lowRank = [20, 10]
        andalso approx (1.0e~10, Tensor.get (lowS, [0]), 1.0)
        andalso Tensor.get (lowS, [0]) > Tensor.get (lowS, [4])
        andalso Tensor.get (lowS, [4]) > Tensor.get (lowS, [9]));
      Expect.raises ("makeFriedman1 nFeatures < 5 raises",
        isMlErr MlError.InvalidConfig,
        fn () => MlDataset.makeFriedman1 {nSamples = 10, nFeatures = 4, noise = 0.0, seed = 0w1});
      Expect.raises ("makeBlobs dense byte bomb rejected pre-allocation",
        isMlErr MlError.LimitExceeded,
        fn () => MlDataset.makeBlobs {nSamples = 1000000, nFeatures = 1000, centers = 2, clusterStd = 1.0, seed = 0w1});
      let
        val clf64 = MlDataset.makeClassification {
          nSamples = 12, nFeatures = 66, nInformative = 64, nRedundant = 0,
          nClasses = 3, classSep = 1.0, flipY = 0.0, seed = 0w99
        }
      in
        check ("makeClassification nInformative=64 succeeds cleanly",
          Tensor.shape (#x clf64) = [12, 66] andalso Tensor.shape (#y clf64) = [12])
      end
    end

  fun testSplitEdgeCases () =
    let
      (* Imbalanced minority class with count < nSplits must still produce non-empty balanced folds *)
      val yImb = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 0, 1])
      val skf4 = MlSelect.stratifiedKFold {y = yImb, nSplits = 4, shuffle = false, seed = 0w1}
      val allNonEmpty = Vector.all (fn {train, test} =>
        Tensor.size test = 1 andalso Tensor.size train = 3) skf4
      val seen = Array.array (4, 0)
      val () = Vector.app (fn {test, ...} =>
        List.app (fn idx =>
          let val i = Int64.toInt idx
          in Array.update (seen, i, Array.sub (seen, i) + 1) end) (Tensor.toList test)) skf4
      val exactPartition =
        Array.sub (seen, 0) = 1 andalso Array.sub (seen, 1) = 1
        andalso Array.sub (seen, 2) = 1 andalso Array.sub (seen, 3) = 1

      val yImb3 = Tensor.fromList TensorDtype.i64 ([15],
        List.map Int64.fromInt [0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2])
      val skf3 = MlSelect.stratifiedKFold {y = yImb3, nSplits = 4, shuffle = true, seed = 0w7}
      val sizesOk = Vector.all (fn {test, ...} =>
        let val sz = Tensor.size test in sz = 3 orelse sz = 4 end) skf3

      val ts = MlSelect.timeSeriesSplit {
        nSamples = 12, nSplits = 3, maxTrainSize = SOME 4, gap = 2, testSize = SOME 2
      }
      val causalOk = Vector.all (fn {train, test} =>
        let
          val trL = List.map Int64.toInt (Tensor.toList train)
          val teL = List.map Int64.toInt (Tensor.toList test)
          val maxTr = List.foldl Int.max ~1 trL
          val minTe = List.foldl Int.min 1000 teL
        in
          List.length trL >= 1 andalso List.length trL <= 4
          andalso List.length teL = 2
          andalso maxTr + 2 < minTe
        end) ts
    in
      check ("stratifiedKFold minority count < nSplits yields non-empty exact partition",
        Vector.length skf4 = 4 andalso allNonEmpty andalso exactPartition);
      check ("stratifiedKFold imbalanced 3-class keeps balanced fold sizes",
        Vector.length skf3 = 4 andalso sizesOk);
      check ("timeSeriesSplit strictly causal with gap and maxTrainSize",
        Vector.length ts = 3 andalso causalOk);
      Expect.raises ("timeSeriesSplit huge testSize raises InvalidConfig not Overflow",
        isMlErr MlError.InvalidConfig,
        fn () => MlSelect.timeSeriesSplit {
          nSamples = 100, nSplits = 50, maxTrainSize = NONE, gap = 0, testSize = SOME 1000000000
        });
      Expect.raises ("leaveOneOut oversized sample count rejected pre-allocation",
        isMlErr MlError.LimitExceeded,
        fn () => MlSelect.leaveOneOut 20000)
    end

  val tests =
    Test.describe "ml/core"
      [Test.it "ml-error" testMlError,
       Test.it "ml-matrix" testMlMatrix,
       Test.it "benchmarks-iris-wine" testBenchmarks,
       Test.it "synthetic-generators" testSyntheticGenerators,
       Test.it "split-edge-cases" testSplitEdgeCases]
end

structure MlCoreTestsMain =
  Main (struct val name = "ml/core" val tests = MlCoreTests.tests end)
val () = MlCoreTestsMain.main ()
