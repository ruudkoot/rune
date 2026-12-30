(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlPipe (pipelines, unions, column transformers, target
   transforms, multiclass/multioutput wrappers, voting, stacking, bagging). *)
structure MlPipeTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  (* Simple standardizer transformer spec with exact inverseTransform *)
  val meanCenterScaler : MlPipe.transformer_spec = {
    name = "MeanCenter",
    fit = fn (x, _, _) =>
      let
        val mu = Tensor.mean {axes = SOME [0], keepdims = true} x
      in
        {
          name = "MeanCenter",
          transform = fn xIn => Tensor.sub (xIn, mu),
          inverseTransform = SOME (fn xIn => Tensor.add (xIn, mu))
        }
      end
  }

  (* Simple scale-by-factor transformer spec with exact inverseTransform *)
  fun scaleBy (c : real) : MlPipe.transformer_spec = {
    name = "Scale",
    fit = fn (_, _, _) => {
      name = "Scale",
      transform = fn xIn => Tensor.mul (xIn, Tensor.scalar TensorDtype.f64 c),
      inverseTransform = SOME (fn xIn => Tensor.div (xIn, Tensor.scalar TensorDtype.f64 c))
    }
  }

  (* Simple nearest-centroid classifier spec supporting binary and multiclass *)
  val centroidClf : MlPipe.classifier_spec = {
    name = "CentroidClf",
    fit = fn (x, y, _) =>
      let
        val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
        val {classes, ...} = MlMatrix.validateLabels (n, y)
        val k = Tensor.size classes
        val cv = Tensor.toVector classes
        val yv = Tensor.toVector y
        val xv = Tensor.toRealVector (Tensor.contiguous x)
        val cents = RealArray.array (k * p, 0.0)
        val cnts = Array.array (k, 0)
        fun findClass v =
          let
            fun lp c = if Vector.sub (cv, c) = v then c else lp (c + 1)
          in lp 0 end
        val () =
          let
            fun lp i =
              if i >= n then ()
              else
                let
                  val c = findClass (Vector.sub (yv, i))
                  val xb = i * p
                  val cb = c * p
                  fun col j =
                    if j >= p then ()
                    else
                      (RealArray.update (cents, cb + j,
                         RealArray.sub (cents, cb + j) + RealVector.sub (xv, xb + j));
                       col (j + 1))
                in
                  Array.update (cnts, c, Array.sub (cnts, c) + 1);
                  col 0;
                  lp (i + 1)
                end
            fun divC c =
              if c >= k then ()
              else
                let
                  val dc = Real.fromInt (Array.sub (cnts, c))
                  val cb = c * p
                  fun col j =
                    if j >= p then ()
                    else (RealArray.update (cents, cb + j, RealArray.sub (cents, cb + j) / dc); col (j + 1))
                in
                  col 0;
                  divC (c + 1)
                end
          in
            lp 0;
            divC 0
          end
        val centT = Tensor.fromRealVector ([k, p], RealArray.vector cents)
        fun scoresFn xIn =
          let
            val _ = MlMatrix.validateDense2d {allowNaN = false} xIn
            val d = Tensor.cdist Tensor.DistSqEuclidean (xIn, centT)
          in
            Tensor.neg d
          end
        fun probaFn xIn =
          Tensor.softmax {axis = 1} (scoresFn xIn)
        fun predFn xIn =
          let
            val idx = Tensor.argmax {axis = SOME 1, keepdims = false} (scoresFn xIn)
            val iv = Tensor.toVector idx
          in
            Tensor.fromVector TensorDtype.i64 ([Vector.length iv],
              Vector.map (fn i => Vector.sub (cv, Int64.toInt i)) iv)
          end
      in
        {
          name = "CentroidClf",
          classes = classes,
          predict = predFn,
          predictProba = SOME probaFn,
          decisionFunction = SOME scoresFn
        }
      end
  }

  (* Simple linear least-squares regressor with intercept *)
  val olsReg : MlPipe.regressor_spec = {
    name = "OlsReg",
    fit = fn (x, y, _) =>
      let
        val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
        val () = MlMatrix.validateTarget1d (n, y)
        val onesCol = Tensor.ones TensorDtype.f64 [n, 1]
        val xAug = Tensor.concat {axis = 1} [x, onesCol]
        val yCol = Tensor.reshape (y, [n, 1])
        val {solution, ...} = Lapack.lstsq {rcond = NONE} (xAug, yCol)
      in
        {
          name = "OlsReg",
          predict = fn xIn =>
            let
              val (m, _) = MlMatrix.validateDense2d {allowNaN = false} xIn
              val xInAug = Tensor.concat {axis = 1} [xIn, Tensor.ones TensorDtype.f64 [m, 1]]
            in
              Tensor.reshape (Blas.matmul (xInAug, solution), [m])
            end
        }
      end
  }

  (* Simple fixed-2-cluster clusterer spec *)
  val twoMeansClusterer : MlPipe.clusterer_spec = {
    name = "TwoSignClusterer",
    fit = fn x =>
      let
        val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
        fun assign xMat =
          let
            val (m, _) = MlMatrix.validateDense2d {allowNaN = false} xMat
            val s = Tensor.sum {axes = SOME [1], keepdims = false} xMat
            val sv = Tensor.toRealVector s
          in
            Tensor.fromVector TensorDtype.i64 ([m], Vector.tabulate (m, fn i =>
              if RealVector.sub (sv, i) >= 0.0 then Int64.fromInt 1 else Int64.fromInt 0))
          end
      in
        {
          name = "TwoSignClusterer",
          labels = assign x,
          predict = SOME assign
        }
      end
  }

  fun testPipelinesUnionAndColumns () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([4, 3], [
        1.0, 2.0, 10.0,
        3.0, 4.0, 20.0,
        5.0, 6.0, 30.0,
        7.0, 8.0, 40.0
      ])
      val pt = MlPipe.pipelineTransformer [meanCenterScaler, scaleBy 2.0]
      val fpt = #fit pt (x, NONE, NONE)
      val xTrans = #transform fpt x
      val xRound = (valOf (#inverseTransform fpt)) xTrans

      val fu = MlPipe.featureUnion [meanCenterScaler, scaleBy 0.5]
      val ffu = #fit fu (x, NONE, NONE)
      val xUnion = #transform ffu x

      val ctDrop = MlPipe.columnTransformer {
        transformers = [("s", [0, 2], scaleBy 2.0)],
        remainder = "drop"
      }
      val ctPass = MlPipe.columnTransformer {
        transformers = [("s", [0], scaleBy 10.0)],
        remainder = "passthrough"
      }
      val xDrop = #transform (#fit ctDrop (x, NONE, NONE)) x
      val xPass = #transform (#fit ctPass (x, NONE, NONE)) x

      (* TransformedTargetRegressor: y = exp(x0) *)
      val xReg = Tensor.fromList TensorDtype.f64 ([4, 1], [1.0, 2.0, 3.0, 4.0])
      val yExp = Tensor.exp (Tensor.reshape (xReg, [4]))
      val ttr = MlPipe.transformedTargetRegressor {
        regressor = olsReg,
        func = Tensor.ln,
        inverseFunc = Tensor.exp
      }
      val fTtr = #fit ttr (xReg, yExp, NONE)
      val yPredExp = #predict fTtr xReg

      (* PipelineClassifier and PipelineClusterer *)
      val iris = MlDataset.loadIris ()
      val pClf = MlPipe.pipelineClassifier ([meanCenterScaler], centroidClf)
      val fpClf = #fit pClf (#x iris, #y iris, NONE)
      val irisPred = #predict fpClf (#x iris)
      val irisAcc = MlMetrics.accuracy {yTrue = #y iris, yPred = irisPred, sampleWeight = NONE}
      val pClu = MlPipe.pipelineClusterer ([meanCenterScaler], twoMeansClusterer)
      val fpClu = #fit pClu x
    in
      check ("pipelineTransformer roundtrip inverseTransform",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (x, xRound));
      check ("featureUnion concatenates horizontally",
        Tensor.shape xUnion = [4, 6]
        andalso approx (1.0e~12, Tensor.get (xUnion, [0, 3]), 0.5));
      check ("columnTransformer drop and passthrough",
        Tensor.shape xDrop = [4, 2]
        andalso approx (1.0e~12, Tensor.get (xDrop, [0, 1]), 20.0)
        andalso Tensor.shape xPass = [4, 3]
        andalso approx (1.0e~12, Tensor.get (xPass, [0, 0]), 10.0)
        andalso approx (1.0e~12, Tensor.get (xPass, [0, 1]), 2.0));
      check ("transformedTargetRegressor recovers exp(x)",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (yExp, yPredExp));
      check ("pipelineClassifier on Iris achieves > 0.90 accuracy",
        irisAcc > 0.90
        andalso isSome (#predictProba fpClf)
        andalso isSome (#decisionFunction fpClf));
      check ("pipelineClusterer produces labels and out-of-sample predict",
        Tensor.shape (#labels fpClu) = [4]
        andalso isSome (#predict fpClu))
    end

  fun testMulticlassAndMultioutput () =
    let
      val {x, y, ...} = MlDataset.makeBlobs {
        nSamples = 90, nFeatures = 4, centers = 3, clusterStd = 0.4, seed = 0w123
      }
      val nn1Clf : MlPipe.classifier_spec = {
        name = "Nearest1Clf",
        fit = fn (xTr, yTr, _) =>
          let
            val (nTr, _) = MlMatrix.validateDense2d {allowNaN = false} xTr
            val {classes, ...} = MlMatrix.validateLabels (nTr, yTr)
            val yTrVec = Tensor.toVector yTr
            val cv = Tensor.toVector classes
          in
            {
              name = "Nearest1Clf",
              classes = classes,
              predict = fn xIn =>
                let
                  val _ = MlMatrix.validateDense2d {allowNaN = false} xIn
                  val d = Tensor.cdist Tensor.DistSqEuclidean (xIn, xTr)
                  val nnIdx = Tensor.toVector (Tensor.argmin {axis = SOME 1, keepdims = false} d)
                in
                  Tensor.fromVector TensorDtype.i64 ([Vector.length nnIdx],
                    Vector.map (fn idx => Vector.sub (yTrVec, Int64.toInt idx)) nnIdx)
                end,
              predictProba = NONE,
              decisionFunction = SOME (fn xIn =>
                let
                  val (m, _) = MlMatrix.validateDense2d {allowNaN = false} xIn
                  val d = Tensor.cdist Tensor.DistSqEuclidean (xIn, xTr)
                  val nnIdx = Tensor.toVector (Tensor.argmin {axis = SOME 1, keepdims = false} d)
                  val k = Vector.length cv
                  val out = RealArray.array (m * k, ~1.0)
                  fun lp i =
                    if i >= m then ()
                    else
                      let
                        val lbl = Vector.sub (yTrVec, Int64.toInt (Vector.sub (nnIdx, i)))
                        fun findC c = if Vector.sub (cv, c) = lbl then c else findC (c + 1)
                      in
                        RealArray.update (out, i * k + findC 0, 1.0);
                        lp (i + 1)
                      end
                in
                  lp 0;
                  Tensor.fromRealVector ([m, k], RealArray.vector out)
                end)
            }
          end
      }
      val ovr = MlPipe.oneVsRestClassifier centroidClf
      val ovo = MlPipe.oneVsOneClassifier centroidClf
      val ecoc = MlPipe.outputCodeClassifier {estimator = nn1Clf, codeSize = 2.0, seed = 0w99}

      val fOvr = #fit ovr (x, y, NONE)
      val fOvo = #fit ovo (x, y, NONE)
      val fEcoc = #fit ecoc (x, y, NONE)

      val accOvr = MlMetrics.accuracy {yTrue = y, yPred = #predict fOvr x, sampleWeight = NONE}
      val accOvo = MlMetrics.accuracy {yTrue = y, yPred = #predict fOvo x, sampleWeight = NONE}
      val accEcoc = MlMetrics.accuracy {yTrue = y, yPred = #predict fEcoc x, sampleWeight = NONE}

      (* MultiOutputRegressor *)
      val reg2 = MlDataset.makeRegression {
        nSamples = 40, nFeatures = 3, nInformative = 3, nTargets = 2,
        bias = 1.0, noise = 0.0, seed = 0w77
      }
      val moReg = MlPipe.multiOutputRegressor olsReg
      val fMoReg = #fit moReg (#x reg2, #y reg2)
      val yHatMo = #predict fMoReg (#x reg2)

      (* MultiOutputClassifier & ClassifierChain *)
      val xBin = Tensor.fromList TensorDtype.f64 ([6, 2], [
        ~2.0, ~2.0,
        ~1.5, ~1.0,
        ~1.0, ~2.0,
         2.0,  2.0,
         1.5,  1.0,
         1.0,  2.0
      ])
      val yMultiOut = Tensor.fromList TensorDtype.i64 ([6, 2], List.map Int64.fromInt [
        0, 0,
        0, 0,
        0, 0,
        1, 1,
        1, 1,
        1, 1
      ])
      val moClf = MlPipe.multiOutputClassifier centroidClf
      val fMoClf = #fit moClf (xBin, yMultiOut)
      val predMoClf = #predict fMoClf xBin

      val chain = MlPipe.classifierChain {estimator = centroidClf, order = SOME [1, 0], seed = 0w5}
      val fChain = #fit chain (xBin, yMultiOut)
      val predChain = #predict fChain xBin
    in
      check ("OvR, OvO, ECOC achieve high accuracy on separated blobs",
        accOvr > 0.95 andalso accOvo > 0.95 andalso accEcoc > 0.90
        andalso isSome (#predictProba fOvr)
        andalso isSome (#decisionFunction fOvo)
        andalso isSome (#decisionFunction fEcoc));
      check ("multiOutputRegressor recovers exact 2-D linear target",
        Tensor.shape yHatMo = [40, 2]
        andalso Tensor.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (#y reg2, yHatMo));
      check ("multiOutputClassifier and classifierChain shapes and exact predictions",
        Tensor.shape predMoClf = [6, 2]
        andalso Tensor.toList predMoClf = Tensor.toList yMultiOut
        andalso Tensor.shape predChain = [6, 2]
        andalso Tensor.toList predChain = Tensor.toList yMultiOut)
    end

  fun testEnsemblesVotingStackingBagging () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val p1 = MlPipe.pipelineClassifier ([meanCenterScaler], centroidClf)
      val p2 = MlPipe.pipelineClassifier ([scaleBy 2.0], centroidClf)

      val vHard = MlPipe.votingClassifier {
        estimators = [p1, p2], voting = MlPipe.HardVote, weights = SOME [1.0, 2.0]
      }
      val vSoft = MlPipe.votingClassifier {
        estimators = [p1, p2], voting = MlPipe.SoftVote, weights = NONE
      }
      val fvHard = #fit vHard (x, y, NONE)
      val fvSoft = #fit vSoft (x, y, NONE)

      val stackClf = MlPipe.stackingClassifier {
        estimators = [p1, p2],
        finalEstimator = centroidClf,
        cvFolds = 3,
        passthrough = true,
        seed = 0w42
      }
      val fStackClf = #fit stackClf (x, y, NONE)
      val accStack = MlMetrics.accuracy {yTrue = y, yPred = #predict fStackClf x, sampleWeight = NONE}

      val bagClf = MlPipe.baggingClassifier {
        estimator = centroidClf,
        nEstimators = 7,
        maxSamples = 0.8,
        maxFeatures = 0.75,
        bootstrap = true,
        seed = 0w55
      }
      val fBagClf = #fit bagClf (x, y, NONE)
      val accBag = MlMetrics.accuracy {yTrue = y, yPred = #predict fBagClf x, sampleWeight = NONE}

      (* Regression ensembles *)
      val reg = MlDataset.makeRegression {
        nSamples = 50, nFeatures = 4, nInformative = 4, nTargets = 1,
        bias = 0.5, noise = 0.0, seed = 0w101
      }
      val pReg1 = MlPipe.pipelineRegressor ([meanCenterScaler], olsReg)
      val pReg2 = MlPipe.pipelineRegressor ([scaleBy 0.5], olsReg)
      val vReg = MlPipe.votingRegressor {estimators = [pReg1, pReg2], weights = SOME [1.0, 3.0]}
      val fvReg = #fit vReg (#x reg, #y reg, NONE)
      val r2Vote = MlMetrics.r2 {yTrue = #y reg, yPred = #predict fvReg (#x reg), sampleWeight = NONE}

      val stackReg = MlPipe.stackingRegressor {
        estimators = [pReg1, pReg2],
        finalEstimator = olsReg,
        cvFolds = 5,
        passthrough = false,
        seed = 0w33
      }
      val fStackReg = #fit stackReg (#x reg, #y reg, NONE)
      val r2Stack = MlMetrics.r2 {yTrue = #y reg, yPred = #predict fStackReg (#x reg), sampleWeight = NONE}

      val bagReg = MlPipe.baggingRegressor {
        estimator = olsReg,
        nEstimators = 5,
        maxSamples = 0.9,
        maxFeatures = 1.0,
        bootstrap = true,
        seed = 0w88
      }
      val fBagReg = #fit bagReg (#x reg, #y reg, NONE)
      val r2Bag = MlMetrics.r2 {yTrue = #y reg, yPred = #predict fBagReg (#x reg), sampleWeight = NONE}
    in
      check ("votingClassifier HardVote and SoftVote on Iris",
        MlMetrics.accuracy {yTrue = y, yPred = #predict fvHard x, sampleWeight = NONE} > 0.90
        andalso MlMetrics.accuracy {yTrue = y, yPred = #predict fvSoft x, sampleWeight = NONE} > 0.90
        andalso isSome (#predictProba fvSoft));
      check ("stackingClassifier on Iris achieves > 0.90",
        accStack > 0.90 andalso isSome (#predictProba fStackClf));
      check ("baggingClassifier on Iris achieves > 0.85",
        accBag > 0.85 andalso isSome (#predictProba fBagClf));
      check ("votingRegressor, stackingRegressor, baggingRegressor achieve R2 > 0.99",
        r2Vote > 0.9999 andalso r2Stack > 0.9999 andalso r2Bag > 0.99);
      Expect.raises ("votingClassifier empty estimators raises",
        isMlErr MlError.InvalidConfig,
        fn () => MlPipe.votingClassifier {estimators = [], voting = MlPipe.HardVote, weights = NONE});
      Expect.raises ("stackingClassifier cvFolds < 2 raises",
        isMlErr MlError.InvalidConfig,
        fn () => MlPipe.stackingClassifier {
          estimators = [p1], finalEstimator = centroidClf, cvFolds = 1, passthrough = false, seed = 0w1
        })
    end

  fun testPipeEdgeCasesAndFixes () =
    let
      (* 1. pipelineRegressor passes SOME y (not wOpt) as 3rd arg;
            pipelineClassifier passes (SOME y, NONE) even when wOpt = SOME w *)
      val regSawCls = ref true
      val regSawY = ref false
      val spyRegTrans : MlPipe.transformer_spec = {
        name = "SpyReg",
        fit = fn (_, yClsOpt, yRegOpt) =>
          (regSawCls := Option.isSome yClsOpt;
           (case yRegOpt of
              NONE => regSawY := false
            | SOME yr =>
                regSawY :=
                  (approx (1.0e~12, Tensor.get (yr, [0]), 10.0)
                   andalso approx (1.0e~12, Tensor.get (yr, [3]), 40.0)));
           {name = "SpyReg", transform = fn xIn => xIn, inverseTransform = NONE})
      }
      val xReg = Tensor.fromList TensorDtype.f64 ([4, 1], [1.0, 2.0, 3.0, 4.0])
      val yReg = Tensor.fromList TensorDtype.f64 ([4], [10.0, 20.0, 30.0, 40.0])
      val wReg = Tensor.fromList TensorDtype.f64 ([4], [1.0, 1.0, 1.0, 1.0])
      val pRegSpy = MlPipe.pipelineRegressor ([spyRegTrans], olsReg)
      val _ = #fit pRegSpy (xReg, yReg, SOME wReg)

      val clsSawCls = ref false
      val clsSawReg = ref true
      val spyClsTrans : MlPipe.transformer_spec = {
        name = "SpyCls",
        fit = fn (_, yClsOpt, yRegOpt) =>
          (clsSawCls := Option.isSome yClsOpt;
           clsSawReg := Option.isSome yRegOpt;
           {name = "SpyCls", transform = fn xIn => xIn, inverseTransform = NONE})
      }
      val xCls = Tensor.fromList TensorDtype.f64 ([4, 2], [
        ~2.0, ~1.0,
        ~1.0, ~2.0,
         2.0,  1.0,
         1.0,  2.0
      ])
      val yCls = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 1, 1])
      val pClsSpy = MlPipe.pipelineClassifier ([spyClsTrans], centroidClf)
      val _ = #fit pClsSpy (xCls, yCls, SOME wReg)

      (* 2. columnTransformer & featureUnion validation *)
      val badRowsTrans : MlPipe.transformer_spec = {
        name = "BadRows",
        fit = fn (_, _, _) => {
          name = "BadRows",
          transform = fn _ => Tensor.ones TensorDtype.f64 [2, 1],
          inverseTransform = NONE
        }
      }
      val x3 = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, 2.0,
        3.0, 4.0,
        5.0, 6.0,
        7.0, 8.0
      ])

      (* 3. votingRegressor / votingClassifier huge weights [1e308, 1e308] *)
      val vRegHuge = MlPipe.votingRegressor {
        estimators = [olsReg, olsReg],
        weights = SOME [1.0e308, 1.0e308]
      }
      val fvRegHuge = #fit vRegHuge (xReg, yReg, NONE)
      val predRegHuge = #predict fvRegHuge xReg

      val vClsHuge = MlPipe.votingClassifier {
        estimators = [centroidClf, centroidClf],
        voting = MlPipe.SoftVote,
        weights = SOME [1.0e308, 1.0e308]
      }
      val fvClsHuge = #fit vClsHuge (xCls, yCls, NONE)
      val probaClsHuge = (valOf (#predictProba fvClsHuge)) xCls

      (* 4. baggingClassifier without predictProba averages valid one-hot votes in [0, 1] *)
      val marginOnlyClf : MlPipe.classifier_spec = {
        name = "MarginOnlyClf",
        fit = fn (xTr, yTr, _) =>
          let
            val fc = #fit centroidClf (xTr, yTr, NONE)
          in
            {
              name = "MarginOnlyClf",
              classes = #classes fc,
              predict = #predict fc,
              predictProba = NONE,
              decisionFunction = SOME (fn xIn =>
                Tensor.mul (Tensor.scalar TensorDtype.f64 100.0, (valOf (#decisionFunction fc)) xIn))
            }
          end
      }
      val bagMargin = MlPipe.baggingClassifier {
        estimator = marginOnlyClf,
        nEstimators = 5,
        maxSamples = 1.0,
        maxFeatures = 1.0,
        bootstrap = false,
        seed = 0w19
      }
      val fBagMargin = #fit bagMargin (xCls, yCls, NONE)
      val bagProba = (valOf (#predictProba fBagMargin)) xCls
      val bagRowSums = Tensor.sum {axes = SOME [1], keepdims = false} bagProba
      val bagMin = Tensor.get (Tensor.min {axes = NONE, keepdims = false} bagProba, [])
      val bagMax = Tensor.get (Tensor.max {axes = NONE, keepdims = false} bagProba, [])

      (* 5. SoftVote with 1-D binary predictProba *)
      val proba1dClf : MlPipe.classifier_spec = {
        name = "Proba1dClf",
        fit = fn (xTr, yTr, _) =>
          let
            val fc = #fit centroidClf (xTr, yTr, NONE)
            val pf = valOf (#predictProba fc)
          in
            {
              name = "Proba1dClf",
              classes = #classes fc,
              predict = #predict fc,
              predictProba = SOME (fn xIn =>
                let
                  val p2 = pf xIn
                  val m = Tensor.dim (p2, 0)
                  val v = Tensor.toRealVector (Tensor.contiguous p2)
                in
                  Tensor.fromRealVector ([m], RealVector.tabulate (m, fn i => RealVector.sub (v, i * 2 + 1)))
                end),
              decisionFunction = NONE
            }
          end
      }
      val vSoft1d = MlPipe.votingClassifier {
        estimators = [proba1dClf, centroidClf],
        voting = MlPipe.SoftVote,
        weights = NONE
      }
      val fvSoft1d = #fit vSoft1d (xCls, yCls, NONE)
      val predSoft1d = #predict fvSoft1d xCls
    in
      check ("pipelineRegressor passes SOME y (not wOpt) and NONE for yCls",
        (not (!regSawCls)) andalso (!regSawY));
      check ("pipelineClassifier passes (SOME y, NONE) even with sample weights",
        (!clsSawCls) andalso (not (!clsSawReg)));
      Expect.raises ("columnTransformer rejects duplicate transformer names",
        isMlErr MlError.InvalidConfig,
        fn () => MlPipe.columnTransformer {
          transformers = [("dup", [0], scaleBy 2.0), ("dup", [1], scaleBy 3.0)],
          remainder = "drop"
        });
      Expect.raises ("columnTransformer rejects mismatched output row count",
        isMlErr MlError.ShapeMismatch,
        fn () =>
          let
            val ct = MlPipe.columnTransformer {
              transformers = [("a", [0], scaleBy 2.0), ("b", [1], badRowsTrans)],
              remainder = "drop"
            }
          in
            #transform (#fit ct (x3, NONE, NONE)) x3
          end);
      Expect.raises ("featureUnion rejects mismatched output row count",
        isMlErr MlError.ShapeMismatch,
        fn () =>
          let
            val fu = MlPipe.featureUnion [scaleBy 2.0, badRowsTrans]
          in
            #transform (#fit fu (x3, NONE, NONE)) x3
          end);
      Expect.raises ("outputCodeClassifier rejects huge codeSize without Overflow",
        isMlErr MlError.LimitExceeded,
        fn () =>
          let
            val ec = MlPipe.outputCodeClassifier {estimator = centroidClf, codeSize = 1.0e20, seed = 0w1}
          in
            #fit ec (xCls, yCls, NONE)
          end);
      check ("votingRegressor and votingClassifier handle [1e308, 1e308] weights cleanly",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (yReg, predRegHuge)
        andalso approx (1.0e~12, Tensor.get (Tensor.sum {axes = SOME [1], keepdims = false} probaClsHuge, [0]), 1.0));
      check ("baggingClassifier without predictProba emits valid [0,1] probabilities",
        bagMin >= 0.0 andalso bagMax <= 1.0
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                  (bagRowSums, Tensor.ones TensorDtype.f64 [4]));
      check ("votingClassifier SoftVote handles 1-D binary predictProba",
        Tensor.toList predSoft1d = Tensor.toList yCls)
    end

  val tests =
    Test.describe "ml/pipe"
      [Test.it "pipelines-union-columns" testPipelinesUnionAndColumns,
       Test.it "multiclass-and-multioutput" testMulticlassAndMultioutput,
       Test.it "voting-stacking-bagging" testEnsemblesVotingStackingBagging,
       Test.it "edge-cases-and-regressions" testPipeEdgeCasesAndFixes]
end

structure MlPipeTestsMain =
  Main (struct val name = "ml/pipe" val tests = MlPipeTests.tests end)
val () = MlPipeTestsMain.main ()
