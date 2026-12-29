(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlExplain (permutationImportance, partialDependence1d/2d,
   exact TreeSHAP for DecisionTreeRegressor, RandomForest, HistGbdt with NaN
   and categorical splits, TreeSHAP interactions, LinearSHAP, KernelSHAP,
   exact O(2^p) brute-force Shapley verification, symmetry & dummy axioms). *)
structure MlExplainTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.abs b)

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun factorial (n : int) : real =
    let
      fun lp (k, acc) = if k <= 1 then acc else lp (k - 1, acc * Real.fromInt k)
    in
      lp (n, 1.0)
    end

  fun shapleyWeight (p : int, s : int) : real =
    factorial s * factorial (p - s - 1) / factorial p

  fun interactionWeight (p : int, s : int) : real =
    factorial s * factorial (p - s - 2) / (2.0 * factorial (p - 1))

  (* Brute-force O(2^p) path-dependent conditional expectation over an MlGbdt tree. *)
  fun bruteForceGbdtTreeCond (t : MlGbdt.gbdt_tree, xRow : real vector, mask : int) : real =
    let
      val nodes = #nodes t
      fun evalNode u =
        let val nd = Vector.sub (nodes, u)
            val f = #feature nd
        in
          if f = ~1 then #value nd
          else
            let
              val lc = #leftChild nd
              val rc = #rightChild nd
              val cL = Real.max (0.0, #cover (Vector.sub (nodes, lc)))
              val cR = Real.max (0.0, #cover (Vector.sub (nodes, rc)))
              val cSum = cL + cR
              val (rL, rR) = if cSum > 0.0 then (cL / cSum, cR / cSum) else (0.5, 0.5)
              val inS = Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt f)) <> 0w0
            in
              if inS then
                let
                  val v = Vector.sub (xRow, f)
                  val goL =
                    if Real.isNan v then #defaultLeft nd
                    else
                      case #catLeft nd of
                        NONE => v <= #threshold nd
                      | SOME cats => List.exists (fn c => Real.abs (v - Real.fromInt c) <= 1.0e~6) cats
                in
                  evalNode (if goL then lc else rc)
                end
              else
                rL * evalNode lc + rR * evalNode rc
            end
        end
    in
      evalNode 0
    end

  fun bruteForceGbdtRegPathShap (model : MlGbdt.regressor_model, xRow : real vector) : real * real vector =
    let
      val info = MlGbdt.regressorTrees model
      val p = #nFeatures info
      val lr = #learningRate info
      val trees = #trees info
      val nTrees = Vector.length trees
      val totalMasks = Word.toInt (Word.<< (0w1, Word.fromInt p))
      fun evalSubset mask =
        let
          fun sumT (tIdx, acc) =
            if tIdx >= nTrees then #baseScore info + lr * acc
            else sumT (tIdx + 1, acc + bruteForceGbdtTreeCond (Vector.sub (trees, tIdx), xRow, mask))
        in
          sumT (0, 0.0)
        end
      val vals = Vector.tabulate (totalMasks, evalSubset)
      val baseVal = Vector.sub (vals, 0)
      val phis = Vector.tabulate (p, fn j =>
        let
          val bitJ = Word.<< (0w1, Word.fromInt j)
          fun sumMask (mask, acc) =
            if mask >= totalMasks then acc
            else if Word.andb (Word.fromInt mask, bitJ) <> 0w0 then
              sumMask (mask + 1, acc)
            else
              let
                fun popCount (m, k, cnt) =
                  if k >= p then cnt
                  else if Word.andb (Word.fromInt m, Word.<< (0w1, Word.fromInt k)) <> 0w0 then
                    popCount (m, k + 1, cnt + 1)
                  else popCount (m, k + 1, cnt)
                val s = popCount (mask, 0, 0)
                val w = shapleyWeight (p, s)
                val maskWithJ = Word.toInt (Word.orb (Word.fromInt mask, bitJ))
                val marginal = Vector.sub (vals, maskWithJ) - Vector.sub (vals, mask)
              in
                sumMask (mask + 1, acc + w * marginal)
              end
        in
          sumMask (0, 0.0)
        end)
    in
      (baseVal, phis)
    end

  fun bruteForceGbdtRegPathInteractions (model : MlGbdt.regressor_model, xRow : real vector) : real vector =
    let
      val info = MlGbdt.regressorTrees model
      val p = #nFeatures info
      val lr = #learningRate info
      val trees = #trees info
      val nTrees = Vector.length trees
      val totalMasks = Word.toInt (Word.<< (0w1, Word.fromInt p))
      fun evalSubset mask =
        let
          fun sumT (tIdx, acc) =
            if tIdx >= nTrees then #baseScore info + lr * acc
            else sumT (tIdx + 1, acc + bruteForceGbdtTreeCond (Vector.sub (trees, tIdx), xRow, mask))
        in sumT (0, 0.0) end
      val vals = Vector.tabulate (totalMasks, evalSubset)
      val (_, phis) = bruteForceGbdtRegPathShap (model, xRow)
      val inter = Array.array (p * p, 0.0)
      fun popCount mask =
        let
          fun lp (k, cnt) =
            if k >= p then cnt
            else if Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt k)) <> 0w0 then lp (k + 1, cnt + 1)
            else lp (k + 1, cnt)
        in lp (0, 0) end
      val () =
        let
          fun loopJ j =
            if j >= p then ()
            else
              let
                val bitJ = Word.<< (0w1, Word.fromInt j)
                fun loopK k =
                  if k >= p then ()
                  else
                    (if k <> j then
                       let
                         val bitK = Word.<< (0w1, Word.fromInt k)
                         val both = Word.orb (bitJ, bitK)
                         fun sumS (mask, acc) =
                           if mask >= totalMasks then acc
                           else if Word.andb (Word.fromInt mask, both) <> 0w0 then sumS (mask + 1, acc)
                           else
                             let
                               val s = popCount mask
                               val w = interactionWeight (p, s)
                               val mJ = Word.toInt (Word.orb (Word.fromInt mask, bitJ))
                               val mK = Word.toInt (Word.orb (Word.fromInt mask, bitK))
                               val mJK = Word.toInt (Word.orb (Word.fromInt mask, both))
                               val d = Vector.sub (vals, mJK) - Vector.sub (vals, mJ)
                                       - Vector.sub (vals, mK) + Vector.sub (vals, mask)
                             in
                               sumS (mask + 1, acc + w * d)
                             end
                       in
                         Array.update (inter, j * p + k, sumS (0, 0.0))
                       end
                     else ();
                     loopK (k + 1))
              in
                loopK 0;
                loopJ (j + 1)
              end
        in loopJ 0 end
      val () =
        let
          fun setDiag j =
            if j >= p then ()
            else
              let
                fun sumOff (k, acc) =
                  if k >= p then acc
                  else if k = j then sumOff (k + 1, acc)
                  else sumOff (k + 1, acc + Array.sub (inter, j * p + k))
              in
                Array.update (inter, j * p + j, Vector.sub (phis, j) - sumOff (0, 0.0));
                setDiag (j + 1)
              end
        in setDiag 0 end
    in
      Array.vector inter
    end

  (* Brute-force O(2^p) interventional Shapley values for any scalar predictFn and background matrix. *)
  fun bruteForceInterventionalShap (predictScalar : Tensor.f64 -> Tensor.f64,
                                    bg : Tensor.f64, xRow : real vector) : real * real vector =
    let
      val nBg = List.hd (Tensor.shape bg)
      val p = Vector.length xRow
      val bv = Tensor.toRealVector (Tensor.contiguous bg)
      val totalMasks = Word.toInt (Word.<< (0w1, Word.fromInt p))
      val invBg = 1.0 / Real.fromInt nBg
      fun evalSubset mask =
        let
          val mw = Word.fromInt mask
          val synth = RealVector.tabulate (nBg * p, fn idx =>
            let
              val b = idx div p
              val j = idx mod p
            in
              if Word.andb (mw, Word.<< (0w1, Word.fromInt j)) <> 0w0 then Vector.sub (xRow, j)
              else RealVector.sub (bv, b * p + j)
            end)
          val preds = Tensor.toRealVector (predictScalar (Tensor.fromRealVector ([nBg, p], synth)))
          fun sumB (b, acc) = if b >= nBg then acc * invBg else sumB (b + 1, acc + RealVector.sub (preds, b))
        in
          sumB (0, 0.0)
        end
      val vals = Vector.tabulate (totalMasks, evalSubset)
      val baseVal = Vector.sub (vals, 0)
      val phis = Vector.tabulate (p, fn j =>
        let
          val bitJ = Word.<< (0w1, Word.fromInt j)
          fun sumMask (mask, acc) =
            if mask >= totalMasks then acc
            else if Word.andb (Word.fromInt mask, bitJ) <> 0w0 then sumMask (mask + 1, acc)
            else
              let
                fun popCount (m, k, cnt) =
                  if k >= p then cnt
                  else if Word.andb (Word.fromInt m, Word.<< (0w1, Word.fromInt k)) <> 0w0 then popCount (m, k + 1, cnt + 1)
                  else popCount (m, k + 1, cnt)
                val s = popCount (mask, 0, 0)
                val w = shapleyWeight (p, s)
                val maskWithJ = Word.toInt (Word.orb (Word.fromInt mask, bitJ))
              in
                sumMask (mask + 1, acc + w * (Vector.sub (vals, maskWithJ) - Vector.sub (vals, mask)))
              end
        in
          sumMask (0, 0.0)
        end)
    in
      (baseVal, phis)
    end

  fun checkScalarConservation (label : string, expl : MlExplain.shap_explanation, preds : Tensor.f64) : unit =
    let
      val baseV = Tensor.item (#baseValues expl)
      val vals = #values expl
      val (n, p) = case Tensor.shape vals of [r, c] => (r, c) | _ => (0, 0)
      val vv = Tensor.toRealVector (Tensor.contiguous vals)
      val pv = Tensor.toRealVector (Tensor.contiguous preds)
      fun lp i =
        if i >= n then true
        else
          let
            fun sumJ (j, acc) = if j >= p then acc else sumJ (j + 1, acc + RealVector.sub (vv, i * p + j))
            val recon = baseV + sumJ (0, 0.0)
            val pred = RealVector.sub (pv, i)
          in
            relApprox (1.0e~11, recon, pred) andalso lp (i + 1)
          end
    in
      check (label, n > 0 andalso Tensor.shape (#baseValues expl) = [] andalso lp 0)
    end

  fun checkClassConservation (label : string, expl : MlExplain.shap_explanation, preds : Tensor.f64) : unit =
    let
      val bv = Tensor.toRealVector (Tensor.contiguous (#baseValues expl))
      val vals = #values expl
      val (n, p, k) = case Tensor.shape vals of [r, c, cls] => (r, c, cls) | _ => (0, 0, 0)
      val vv = Tensor.toRealVector (Tensor.contiguous vals)
      val pv = Tensor.toRealVector (Tensor.contiguous preds)
      fun lp i =
        if i >= n then true
        else
          let
            fun lpC c =
              if c >= k then true
              else
                let
                  fun sumJ (j, acc) =
                    if j >= p then acc
                    else sumJ (j + 1, acc + RealVector.sub (vv, (i * p + j) * k + c))
                  val recon = RealVector.sub (bv, c) + sumJ (0, 0.0)
                  val pred = RealVector.sub (pv, i * k + c)
                in
                  relApprox (1.0e~11, recon, pred) andalso lpC (c + 1)
                end
          in
            lpC 0 andalso lp (i + 1)
          end
    in
      check (label, n > 0 andalso Tensor.shape (#baseValues expl) = [k] andalso Tensor.shape preds = [n, k] andalso lp 0)
    end

  fun testTreeShapConservationAllModels () =
    let
      val reg = MlDataset.makeFriedman1 {nSamples = 60, nFeatures = 6, noise = 0.05, seed = 0w17}
      val xR = #x reg
      val yR = #y reg
      val xExplain = Tensor.slice (xR, [Tensor.Range {start = SOME 0, stop = SOME 10, step = NONE}, Tensor.All])
      val bg = Tensor.slice (xR, [Tensor.Range {start = SOME 10, stop = SOME 22, step = NONE}, Tensor.All])

      val dtReg = MlTree.fitDtRegressor
        {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig}
        {x = xR, y = yR, sampleWeight = NONE}
      val rfReg = MlTree.fitRfRegressor
        {criterion = MlTree.SquaredError, config = {
          nEstimators = 12,
          tree = {
            maxDepth = SOME 5, minSamplesSplit = 2, minSamplesLeaf = 1,
            minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
            minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w21
          },
          bootstrap = true, oobScore = false, maxSamples = NONE
        }} (xR, yR)

      val d0 = MlGbdt.defaultConfig
      val gbdtRegCfg : MlGbdt.config = {
        nEstimators = 12, learningRate = 0.15, maxDepth = 4,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Hist {maxBins = 64},
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w31
      }
      val gbdtReg = MlGbdt.fitRegressor {config = gbdtRegCfg, loss = MlGbdt.SquaredError} (xR, yR)

      (* Binary GBDT Classifier *)
      val moons = MlDataset.makeMoons {nSamples = 50, noise = 0.1, shuffle = true, seed = 0w41}
      val xM = #x moons
      val yM = #y moons
      val xMExplain = Tensor.slice (xM, [Tensor.Range {start = SOME 0, stop = SOME 8, step = NONE}, Tensor.All])
      val bgM = Tensor.slice (xM, [Tensor.Range {start = SOME 8, stop = SOME 18, step = NONE}, Tensor.All])
      val gbdtBin = MlGbdt.fitClassifier gbdtRegCfg (xM, yM)

      (* Multiclass GBDT Classifier & RF Classifier *)
      val iris = MlDataset.loadIris ()
      val xI = #x iris
      val yI = #y iris
      val xIExplain = Tensor.slice (xI, [Tensor.Range {start = SOME 0, stop = SOME 9, step = NONE}, Tensor.All])
      val bgI = Tensor.slice (xI, [Tensor.Range {start = SOME 10, stop = SOME 25, step = NONE}, Tensor.All])
      val gbdtMulti = MlGbdt.fitClassifier gbdtRegCfg (xI, yI)
      val rfClf = MlTree.fitRfClassifier
        {criterion = MlTree.Gini, config = {
          nEstimators = 10,
          tree = {
            maxDepth = SOME 4, minSamplesSplit = 2, minSamplesLeaf = 1,
            minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
            minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w51
          },
          bootstrap = true, oobScore = false, maxSamples = NONE
        }} (xI, yI)
    in
      checkScalarConservation ("TreePathDependent DT Regressor conservation < 1e-11",
        MlExplain.treeShapTreeRegressor MlExplain.TreePathDependent dtReg xExplain,
        MlTree.predictDtRegressor dtReg xExplain);
      checkScalarConservation ("Interventional DT Regressor conservation < 1e-11",
        MlExplain.treeShapTreeRegressor (MlExplain.Interventional bg) dtReg xExplain,
        MlTree.predictDtRegressor dtReg xExplain);

      checkScalarConservation ("TreePathDependent RF Regressor conservation < 1e-11",
        MlExplain.treeShapForestRegressor MlExplain.TreePathDependent rfReg xExplain,
        MlTree.predictRfRegressor rfReg xExplain);
      checkScalarConservation ("Interventional RF Regressor conservation < 1e-11",
        MlExplain.treeShapForestRegressor (MlExplain.Interventional bg) rfReg xExplain,
        MlTree.predictRfRegressor rfReg xExplain);

      checkScalarConservation ("TreePathDependent GBDT Regressor conservation < 1e-11",
        MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent gbdtReg xExplain,
        MlGbdt.predictRegressor gbdtReg xExplain);
      checkScalarConservation ("Interventional GBDT Regressor conservation < 1e-11",
        MlExplain.treeShapGbdtRegressor (MlExplain.Interventional bg) gbdtReg xExplain,
        MlGbdt.predictRegressor gbdtReg xExplain);

      checkScalarConservation ("TreePathDependent binary GBDT Classifier conservation < 1e-11",
        MlExplain.treeShapGbdtClassifier MlExplain.TreePathDependent gbdtBin xMExplain,
        MlGbdt.predictRawClassifier gbdtBin xMExplain);
      checkScalarConservation ("Interventional binary GBDT Classifier conservation < 1e-11",
        MlExplain.treeShapGbdtClassifier (MlExplain.Interventional bgM) gbdtBin xMExplain,
        MlGbdt.predictRawClassifier gbdtBin xMExplain);

      checkClassConservation ("TreePathDependent multiclass GBDT Classifier conservation < 1e-11",
        MlExplain.treeShapGbdtClassifier MlExplain.TreePathDependent gbdtMulti xIExplain,
        MlGbdt.predictRawClassifier gbdtMulti xIExplain);
      checkClassConservation ("Interventional multiclass GBDT Classifier conservation < 1e-11",
        MlExplain.treeShapGbdtClassifier (MlExplain.Interventional bgI) gbdtMulti xIExplain,
        MlGbdt.predictRawClassifier gbdtMulti xIExplain);

      checkClassConservation ("TreePathDependent RF Classifier conservation < 1e-11",
        MlExplain.treeShapForestClassifier MlExplain.TreePathDependent rfClf xIExplain,
        MlTree.predictProbaRf rfClf xIExplain);
      checkClassConservation ("Interventional RF Classifier conservation < 1e-11",
        MlExplain.treeShapForestClassifier (MlExplain.Interventional bgI) rfClf xIExplain,
        MlTree.predictProbaRf rfClf xIExplain)
    end

  fun testTreeShapNanAndCategoricalAndBruteForce () =
    let
      val nan = 0.0 / 0.0
      (* 5-feature dataset with categorical feature 0, NaNs in feature 1, numeric 2, 3, and dummy 4 *)
      val xTrain = Tensor.fromList TensorDtype.f64 ([16, 5], [
        0.0, 1.0, 0.2, 1.0, 7.0,
        0.0, nan, 0.4, 2.0, 7.0,
        1.0, 2.0, 0.8, 1.0, 7.0,
        1.0, 3.0, 0.1, 3.0, 7.0,
        2.0, nan, 0.9, 2.0, 7.0,
        2.0, 1.5, 0.6, 4.0, 7.0,
        3.0, 4.0, 0.3, 1.0, 7.0,
        3.0, nan, 0.7, 3.0, 7.0,
        0.0, 2.5, 0.5, 2.0, 7.0,
        1.0, nan, 0.2, 4.0, 7.0,
        2.0, 3.5, 0.8, 1.0, 7.0,
        3.0, 1.2, 0.4, 2.0, 7.0,
        0.0, nan, 0.9, 3.0, 7.0,
        1.0, 0.5, 0.6, 2.0, 7.0,
        2.0, 2.2, 0.1, 4.0, 7.0,
        3.0, nan, 0.5, 1.0, 7.0
      ])
      val yTrain = Tensor.fromList TensorDtype.f64 ([16], [
        3.0, 8.0, ~2.0, ~1.0, 9.0, 4.0, ~3.0, 6.0,
        3.5, 5.0, 4.5, ~2.5, 9.5, ~1.5, 3.0, 5.5
      ])
      val yCls = Tensor.fromList TensorDtype.i64 ([16], List.map Int64.fromInt [
        0, 1, 2, 0, 1, 2, 0, 1,
        0, 1, 2, 0, 1, 2, 0, 1
      ])
      val cfg : MlGbdt.config = {
        nEstimators = 6, learningRate = 0.25, maxDepth = 4,
        growth = MlGbdt.LeafWise {maxLeaves = 7}, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [0], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w77
      }
      val mReg = MlGbdt.fitRegressor {config = cfg, loss = MlGbdt.SquaredError} (xTrain, yTrain)
      val mCls = MlGbdt.fitClassifier cfg (xTrain, yCls)

      val xQuery = Tensor.fromList TensorDtype.f64 ([4, 5], [
        0.0, nan, 0.3, 2.0, 7.0,
        2.0, 2.0, 0.7, 3.0, 7.0,
        3.0, nan, 0.2, 1.0, 7.0,
        1.0, 1.0, 0.8, 4.0, 7.0
      ])
      val bg = Tensor.fromList TensorDtype.f64 ([5, 5], [
        0.0, 1.0, 0.5, 2.0, 7.0,
        1.0, nan, 0.3, 1.0, 7.0,
        2.0, 2.5, 0.8, 3.0, 7.0,
        3.0, 4.0, 0.1, 4.0, 7.0,
        2.0, nan, 0.6, 2.0, 7.0
      ])

      val pathExpl = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mReg xQuery
      val intExpl = MlExplain.treeShapGbdtRegressor (MlExplain.Interventional bg) mReg xQuery
      val clsPathExpl = MlExplain.treeShapGbdtClassifier MlExplain.TreePathDependent mCls xQuery
      val clsIntExpl = MlExplain.treeShapGbdtClassifier (MlExplain.Interventional bg) mCls xQuery

      (* Compare every sample against O(2^p) brute-force Shapley enumeration *)
      val qv = Tensor.toRealVector (Tensor.contiguous xQuery)
      val pathVals = Tensor.toRealVector (Tensor.contiguous (#values pathExpl))
      val intVals = Tensor.toRealVector (Tensor.contiguous (#values intExpl))
      val pathBase = Tensor.item (#baseValues pathExpl)
      val intBase = Tensor.item (#baseValues intExpl)

      fun checkRowBrute i =
        if i >= 4 then true
        else
          let
            val row = Vector.tabulate (5, fn j => RealVector.sub (qv, i * 5 + j))
            val (bfPathBase, bfPathPhi) = bruteForceGbdtRegPathShap (mReg, row)
            val (bfIntBase, bfIntPhi) = bruteForceInterventionalShap (MlGbdt.predictRegressor mReg, bg, row)
            fun cmpJ j =
              if j >= 5 then true
              else
                approx (1.0e~11, RealVector.sub (pathVals, i * 5 + j), Vector.sub (bfPathPhi, j))
                andalso approx (1.0e~11, RealVector.sub (intVals, i * 5 + j), Vector.sub (bfIntPhi, j))
                andalso cmpJ (j + 1)
          in
            approx (1.0e~11, pathBase, bfPathBase)
            andalso approx (1.0e~11, intBase, bfIntBase)
            andalso cmpJ 0
            andalso checkRowBrute (i + 1)
          end

      (* Dummy feature 4 (constant 7.0) must get exact 0.0 SHAP *)
      val dummyZero =
        let
          fun lp i =
            if i >= 4 then true
            else
              approx (1.0e~13, RealVector.sub (pathVals, i * 5 + 4), 0.0)
              andalso approx (1.0e~13, RealVector.sub (intVals, i * 5 + 4), 0.0)
              andalso lp (i + 1)
        in lp 0 end

      (* Also verify brute-force O(2^p) on a synthetic GBDT tree with repeated features along a path *)
      val repTree : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 0, threshold = 5.0, catLeft = NONE, defaultLeft = false,
         leftChild = 1, rightChild = 4, gain = 1.0, cover = 10.0, value = 0.0},
        {feature = 1, threshold = 2.0, catLeft = NONE, defaultLeft = true,
         leftChild = 2, rightChild = 5, gain = 1.0, cover = 6.0, value = 0.0},
        {feature = 0, threshold = 2.0, catLeft = NONE, defaultLeft = false,
         leftChild = 3, rightChild = 6, gain = 1.0, cover = 4.0, value = 0.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = 10.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 4.0, value = ~2.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 2.0, value = 3.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 3.0, value = 1.0}
      ]}
      val mRep = MlGbdt.fromRegressorSpec {
        baseScore = 0.5, trees = Vector.fromList [repTree],
        nFeatures = 3, learningRate = 1.0, loss = MlGbdt.SquaredError
      }
      val xRep = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 1.0, 9.0,
        3.0, nan, 9.0,
        7.0, 3.0, 9.0
      ])
      val repExpl = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mRep xRep
      val repVals = Tensor.toRealVector (Tensor.contiguous (#values repExpl))
      val xRepV = Tensor.toRealVector (Tensor.contiguous xRep)
      fun checkRep i =
        if i >= 3 then true
        else
          let
            val row = Vector.tabulate (3, fn j => RealVector.sub (xRepV, i * 3 + j))
            val (bfBase, bfPhi) = bruteForceGbdtRegPathShap (mRep, row)
          in
            approx (1.0e~11, Tensor.item (#baseValues repExpl), bfBase)
            andalso approx (1.0e~11, RealVector.sub (repVals, i * 3 + 0), Vector.sub (bfPhi, 0))
            andalso approx (1.0e~11, RealVector.sub (repVals, i * 3 + 1), Vector.sub (bfPhi, 1))
            andalso approx (1.0e~11, RealVector.sub (repVals, i * 3 + 2), Vector.sub (bfPhi, 2))
            andalso checkRep (i + 1)
          end
    in
      checkScalarConservation ("NaN + categorical GBDT Regressor TreePathDependent conservation",
        pathExpl, MlGbdt.predictRegressor mReg xQuery);
      checkScalarConservation ("NaN + categorical GBDT Regressor Interventional conservation",
        intExpl, MlGbdt.predictRegressor mReg xQuery);
      checkClassConservation ("NaN + categorical GBDT Classifier TreePathDependent conservation",
        clsPathExpl, MlGbdt.predictRawClassifier mCls xQuery);
      checkClassConservation ("NaN + categorical GBDT Classifier Interventional conservation",
        clsIntExpl, MlGbdt.predictRawClassifier mCls xQuery);
      check ("Exact O(2^p) brute-force Shapley parity on NaN + categorical GBDT (< 1e-11)",
        checkRowBrute 0);
      check ("Dummy constant feature receives exact 0.0 SHAP attribution",
        dummyZero);
      check ("Exact O(2^p) brute-force Shapley parity on repeated-feature tree path with NaN (< 1e-11)",
        checkRep 0)
    end

  fun testSymmetryDummyAndInteractions () =
    let
      (* Pure symmetric XOR tree: f(x) = 4 if (x0>0.5) == (x1>0.5) else -4, feature 2 is dummy *)
      val xorTree : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 0, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 1, rightChild = 2, gain = 1.0, cover = 4.0, value = 0.0},
        {feature = 1, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 3, rightChild = 4, gain = 1.0, cover = 2.0, value = 0.0},
        {feature = 1, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 5, rightChild = 6, gain = 1.0, cover = 2.0, value = 0.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = 4.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = ~4.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = ~4.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = 4.0}
      ]}
      val mXor = MlGbdt.fromRegressorSpec {
        baseScore = 1.0, trees = Vector.fromList [xorTree],
        nFeatures = 3, learningRate = 1.0, loss = MlGbdt.SquaredError
      }
      val xSym = Tensor.fromList TensorDtype.f64 ([2, 3], [
        1.0, 1.0, 99.0,
        0.0, 0.0, ~5.0
      ])
      val explXor = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mXor xSym
      val interXor = MlExplain.treeShapInteractionsGbdt mXor xSym
      val xv = Tensor.toRealVector (Tensor.contiguous xSym)
      val phiV = Tensor.toRealVector (Tensor.contiguous (#values explXor))
      val intV = Tensor.toRealVector (Tensor.contiguous (#interactions interXor))

      (* Purely additive stump ensemble: zero off-diagonal interactions *)
      val stump0 : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 0, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 1, rightChild = 2, gain = 1.0, cover = 4.0, value = 0.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 2.0, value = ~1.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 2.0, value = 1.0}
      ]}
      val stump1 : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 1, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 1, rightChild = 2, gain = 1.0, cover = 4.0, value = 0.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 2.0, value = ~2.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 2.0, value = 2.0}
      ]}
      val mAdd = MlGbdt.fromRegressorSpec {
        baseScore = 0.0, trees = Vector.fromList [stump0, stump1],
        nFeatures = 3, learningRate = 1.0, loss = MlGbdt.SquaredError
      }
      val interAdd = MlExplain.treeShapInteractionsGbdt mAdd xSym
      val addV = Tensor.toRealVector (Tensor.contiguous (#interactions interAdd))

      (* Real trained GBDT with depth > 1 on Friedman1 *)
      val reg = MlDataset.makeFriedman1 {nSamples = 40, nFeatures = 5, noise = 0.1, seed = 0w9}
      val cfgF : MlGbdt.config = {
        nEstimators = 5, learningRate = 0.2, maxDepth = 4,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w9
      }
      val mF = MlGbdt.fitRegressor {config = cfgF, loss = MlGbdt.SquaredError} (#x reg, #y reg)
      val xF4 = Tensor.slice (#x reg, [Tensor.Range {start = SOME 0, stop = SOME 4, step = NONE}, Tensor.All])
      val shapF = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mF xF4
      val interF = MlExplain.treeShapInteractionsGbdt mF xF4
      val shapFv = Tensor.toRealVector (Tensor.contiguous (#values shapF))
      val interFv = Tensor.toRealVector (Tensor.contiguous (#interactions interF))
      val xF4v = Tensor.toRealVector (Tensor.contiguous xF4)

      fun checkInterMatrix (n : int, p : int, phi : RealVector.vector, mat : RealVector.vector) : bool =
        let
          fun lpI i =
            if i >= n then true
            else
              let
                fun lpJ j =
                  if j >= p then true
                  else
                    let
                      fun sumK (k, s, symOk) =
                        if k >= p then symOk andalso approx (1.0e~11, s, RealVector.sub (phi, i * p + j))
                        else
                          let
                            val vJK = RealVector.sub (mat, (i * p + j) * p + k)
                            val vKJ = RealVector.sub (mat, (i * p + k) * p + j)
                          in
                            sumK (k + 1, s + vJK, symOk andalso approx (1.0e~11, vJK, vKJ))
                          end
                    in
                      sumK (0, 0.0, true) andalso lpJ (j + 1)
                    end
              in
                lpJ 0 andalso lpI (i + 1)
              end
        in
          lpI 0
        end

      fun checkBruteInter i =
        if i >= 4 then true
        else
          let
            val row = Vector.tabulate (5, fn j => RealVector.sub (xF4v, i * 5 + j))
            val bf = bruteForceGbdtRegPathInteractions (mF, row)
            fun lp (idx) =
              if idx >= 25 then true
              else approx (1.0e~11, RealVector.sub (interFv, i * 25 + idx), Vector.sub (bf, idx)) andalso lp (idx + 1)
          in
            lp 0 andalso checkBruteInter (i + 1)
          end
    in
      check ("Symmetry axiom: symmetric features 0 and 1 receive identical SHAP values, dummy 2 gets 0",
        approx (1.0e~12, RealVector.sub (phiV, 0), 2.0)
        andalso approx (1.0e~12, RealVector.sub (phiV, 1), 2.0)
        andalso approx (1.0e~12, RealVector.sub (phiV, 2), 0.0)
        andalso approx (1.0e~12, RealVector.sub (phiV, 3), 2.0)
        andalso approx (1.0e~12, RealVector.sub (phiV, 4), 2.0)
        andalso approx (1.0e~12, RealVector.sub (phiV, 5), 0.0));
      check ("XOR tree has non-zero off-diagonal SHAP interaction (Phi[0,1] = 2.0) and row-sum conservation",
        approx (1.0e~11, RealVector.sub (intV, 0 * 9 + 0 * 3 + 1), 2.0)
        andalso approx (1.0e~11, RealVector.sub (intV, 0 * 9 + 0 * 3 + 0), 0.0)
        andalso checkInterMatrix (2, 3, phiV, intV));
      check ("Purely additive tree ensemble has zero off-diagonal SHAP interactions",
        approx (1.0e~12, RealVector.sub (addV, 1), 0.0)
        andalso approx (1.0e~12, RealVector.sub (addV, 3), 0.0));
      check ("Trained GBDT TreeSHAP interactions satisfy symmetry, row-sum conservation, and O(2^p) parity",
        approx (1.0e~12, #baseValue interF, Tensor.item (#baseValues shapF))
        andalso Tensor.shape (#interactions interF) = [4, 5, 5]
        andalso checkInterMatrix (4, 5, shapFv, interFv)
        andalso checkBruteInter 0)
    end

  fun testLinearAndKernelShap () =
    let
      (* Independent LinearSHAP *)
      val coef = Tensor.fromList TensorDtype.f64 ([4], [2.0, ~3.0, 0.0, 1.5])
      val intercept = 1.25
      val bg = Tensor.fromList TensorDtype.f64 ([5, 4], [
        1.0, 0.0, 2.0, ~1.0,
        2.0, 1.0, 2.0, 0.0,
        3.0, 2.0, 2.0, 1.0,
        4.0, 3.0, 2.0, 2.0,
        5.0, 4.0, 2.0, 3.0
      ])
      val xTest = Tensor.fromList TensorDtype.f64 ([3, 4], [
        4.0, 1.0, 9.0, 2.0,
        1.0, 5.0, ~3.0, 0.0,
        3.0, 2.0, 2.0, 1.0
      ])
      fun linPred mat =
        let
          val m = List.hd (Tensor.shape mat)
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
          val wv = Tensor.toRealVector coef
        in
          Tensor.fromRealVector ([m], RealVector.tabulate (m, fn i =>
            intercept
            + RealVector.sub (wv, 0) * RealVector.sub (mv, i * 4 + 0)
            + RealVector.sub (wv, 1) * RealVector.sub (mv, i * 4 + 1)
            + RealVector.sub (wv, 2) * RealVector.sub (mv, i * 4 + 2)
            + RealVector.sub (wv, 3) * RealVector.sub (mv, i * 4 + 3)))
        end

      val linInd = MlExplain.linearShap {coef = coef, intercept = intercept, background = bg, correlated = false} xTest
      val linIndV = Tensor.toRealVector (Tensor.contiguous (#values linInd))

      (* Correlated Gaussian LinearSHAP: feature 0 and feature 1 strongly correlated, coef = [2.0, 0.0, 0.5] *)
      val gen0 = Random.fromSeed 0w101
      val (bgCorrList, _) =
        let
          fun lp (b, g, accRev) =
            if b >= 80 then (List.rev accRev, g)
            else
              let
                val (u0, g1) = Random.real g
                val (u1, g2) = Random.real g1
                val (u2, g3) = Random.real g2
                val x0 = u0 * 4.0 - 2.0
                val x1 = 0.9 * x0 + 0.1 * (u1 - 0.5)
                val x2 = u2 * 2.0
              in
                lp (b + 1, g3, x2 :: x1 :: x0 :: accRev)
              end
        in lp (0, gen0, []) end
      val bgCorr = Tensor.fromList TensorDtype.f64 ([80, 3], bgCorrList)
      val coefCorr = Tensor.fromList TensorDtype.f64 ([3], [2.0, 0.0, ~1.0])
      val xCorr = Tensor.fromList TensorDtype.f64 ([2, 3], [2.0, 1.8, 0.5, ~1.0, ~0.9, 1.2])
      fun linCorrPred mat =
        let
          val m = List.hd (Tensor.shape mat)
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
        in
          Tensor.fromRealVector ([m], RealVector.tabulate (m, fn i =>
            0.5 + 2.0 * RealVector.sub (mv, i * 3) - 1.0 * RealVector.sub (mv, i * 3 + 2)))
        end
      val linCorr = MlExplain.linearShap {coef = coefCorr, intercept = 0.5, background = bgCorr, correlated = true} xCorr
      val linCorrV = Tensor.toRealVector (Tensor.contiguous (#values linCorr))

      (* High-dim p = 14 correlated LinearSHAP conservation check *)
      val pBig = 14
      val (bgBigL, _) =
        let
          fun lp (r, g, acc) =
            if r >= 30 then (List.rev acc, g)
            else
              let
                fun cols (j, gj, rowRev) =
                  if j >= pBig then (List.rev rowRev, gj)
                  else
                    let val (u, gj') = Random.real gj
                    in cols (j + 1, gj', u :: rowRev) end
                val (row, g') = cols (0, g, [])
              in lp (r + 1, g', List.revAppend (row, acc)) end
        in lp (0, Random.fromSeed 0w202, []) end
      val bgBig = Tensor.fromList TensorDtype.f64 ([30, pBig], bgBigL)
      val coefBig = Tensor.tabulate TensorDtype.f64 ([pBig], fn [j] => Real.fromInt (j + 1) * 0.1 | _ => 0.0)
      val xBig = Tensor.tabulate TensorDtype.f64 ([2, pBig], fn [i, j] => Real.fromInt (i + j) * 0.05 | _ => 0.0)
      val linBig = MlExplain.linearShap {coef = coefBig, intercept = ~0.3, background = bgBig, correlated = true} xBig
      val predBig = Tensor.add (Tensor.scalar TensorDtype.f64 ~0.3, Blas.mv (xBig, coefBig))

      (* KernelSHAP exact enumeration on nonlinear 4-feature function (compare to O(2^p) brute force) *)
      fun nonlinFn mat =
        let
          val m = List.hd (Tensor.shape mat)
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
        in
          Tensor.fromRealVector ([m], RealVector.tabulate (m, fn i =>
            let
              val x0 = RealVector.sub (mv, i * 4 + 0)
              val x1 = RealVector.sub (mv, i * 4 + 1)
              val x2 = RealVector.sub (mv, i * 4 + 2)
            in
              x0 * x1 + 2.0 * x2 * x2
            end))
        end
      val kShapExact = MlExplain.kernelShap {predictFn = nonlinFn, background = bg, nSamples = 64, seed = 0w7} xTest
      val kVals = Tensor.toRealVector (Tensor.contiguous (#values kShapExact))
      val xTv = Tensor.toRealVector (Tensor.contiguous xTest)
      val (bfBase, bfPhi0) = bruteForceInterventionalShap (nonlinFn, bg,
        Vector.tabulate (4, fn j => RealVector.sub (xTv, j)))

      (* KernelSHAP sampling mode (p=5, nSamples=20 < 2^5-2) + multi-output 2D predictFn *)
      val bg5 = Tensor.tabulate TensorDtype.f64 ([4, 5], fn [r, c] => Real.fromInt (r + c) * 0.25 | _ => 0.0)
      val x5 = Tensor.tabulate TensorDtype.f64 ([2, 5], fn [r, c] => Real.fromInt (r * 2 + c) * 0.5 | _ => 0.0)
      fun multiFn mat =
        let
          val m = List.hd (Tensor.shape mat)
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
        in
          Tensor.fromRealVector ([m, 2], RealVector.tabulate (m * 2, fn idx =>
            let
              val r = idx div 2
              val c = idx mod 2
              val x0 = RealVector.sub (mv, r * 5)
              val x1 = RealVector.sub (mv, r * 5 + 1)
            in
              if c = 0 then x0 * x1 + 1.0 else x0 - 2.0 * x1
            end))
        end
      val kMulti = MlExplain.kernelShap {predictFn = multiFn, background = bg5, nSamples = 16, seed = 0w9} x5
    in
      checkScalarConservation ("Independent LinearSHAP conservation < 1e-11", linInd, linPred xTest);
      check ("Independent LinearSHAP assigns 0 to zero-coef feature 2 and matches analytical formula",
        approx (1.0e~12, RealVector.sub (linIndV, 2), 0.0)
        andalso approx (1.0e~12, RealVector.sub (linIndV, 0), 2.0 * (4.0 - 3.0))
        andalso approx (1.0e~12, RealVector.sub (linIndV, 1), ~3.0 * (1.0 - 2.0)));
      checkScalarConservation ("Correlated LinearSHAP conservation < 1e-11", linCorr, linCorrPred xCorr);
      check ("Correlated LinearSHAP allocates nonzero attribution to correlated proxy feature 1",
        Real.abs (RealVector.sub (linCorrV, 1)) > 0.5);
      checkScalarConservation ("High-dim p=14 correlated LinearSHAP conservation < 1e-11", linBig, predBig);
      checkScalarConservation ("KernelSHAP scalar conservation < 1e-11", kShapExact, nonlinFn xTest);
      check ("KernelSHAP matches O(2^p) brute-force Shapley values on nonlinear model (< 1e-11)",
        approx (1.0e~11, Tensor.item (#baseValues kShapExact), bfBase)
        andalso approx (1.0e~11, RealVector.sub (kVals, 0), Vector.sub (bfPhi0, 0))
        andalso approx (1.0e~11, RealVector.sub (kVals, 1), Vector.sub (bfPhi0, 1))
        andalso approx (1.0e~11, RealVector.sub (kVals, 2), Vector.sub (bfPhi0, 2))
        andalso approx (1.0e~11, RealVector.sub (kVals, 3), Vector.sub (bfPhi0, 3)));
      checkClassConservation ("KernelSHAP sampling mode multi-output conservation < 1e-11",
        kMulti, multiFn x5)
    end

  fun testPermutationAndPartialDependence () =
    let
      (* y = 5 * x0 - 2 * x1 + 0 * x2 *)
      val gen0 = Random.fromSeed 0w33
      val n = 40
      val (xL, yL) =
        let
          fun lp (i, g, xs, ys) =
            if i >= n then (List.rev xs, List.rev ys)
            else
              let
                val (u0, g1) = Random.real g
                val (u1, g2) = Random.real g1
                val (u2, g3) = Random.real g2
                val x0 = u0 * 4.0
                val x1 = u1 * 4.0
                val x2 = u2 * 4.0
                val y = 5.0 * x0 - 2.0 * x1
              in
                lp (i + 1, g3, x2 :: x1 :: x0 :: xs, y :: ys)
              end
        in lp (0, gen0, [], []) end
      val x = Tensor.fromList TensorDtype.f64 ([n, 3], xL)
      val y = Tensor.fromList TensorDtype.f64 ([n], yL)

      fun predLin mat =
        let
          val m = List.hd (Tensor.shape mat)
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
        in
          Tensor.fromRealVector ([m], RealVector.tabulate (m, fn i =>
            5.0 * RealVector.sub (mv, i * 3) - 2.0 * RealVector.sub (mv, i * 3 + 1)))
        end
      fun scoreFn mat = MlMetrics.r2 {yTrue = y, yPred = predLin mat, sampleWeight = NONE}

      val permRes1 = MlExplain.permutationImportance {predictScore = scoreFn, x = x, nRepeats = 5, seed = 0w11}
      val permRes2 = MlExplain.permutationImportance {predictScore = scoreFn, x = x, nRepeats = 5, seed = 0w11}
      val impMean = #importancesMean permRes1
      val impStd = #importancesStd permRes1

      val pdp1 = MlExplain.partialDependence1d {
        predictFn = predLin, x = x, feature = 0,
        gridResolution = 6, percentiles = (0.0, 1.0)
      }
      val g1 = Tensor.toRealVector (#grid pdp1)
      val a1 = Tensor.toRealVector (#average pdp1)
      val ind1 = Tensor.toRealVector (Tensor.contiguous (#individual pdp1))

      (* 2D PDP on f(x) = x0 * x1 + 2 * x2 *)
      fun predInter mat =
        let
          val m = List.hd (Tensor.shape mat)
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
        in
          Tensor.fromRealVector ([m], RealVector.tabulate (m, fn i =>
            RealVector.sub (mv, i * 3) * RealVector.sub (mv, i * 3 + 1)
            + 2.0 * RealVector.sub (mv, i * 3 + 2)))
        end
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val meanX2 =
        let
          fun lp (i, s) = if i >= n then s / Real.fromInt n else lp (i + 1, s + RealVector.sub (xv, i * 3 + 2))
        in lp (0, 0.0) end
      val pdp2 = MlExplain.partialDependence2d {
        predictFn = predInter, x = x, features = (0, 1),
        gridResolution = (4, 5), percentiles = (0.05, 0.95)
      }
      val gx2 = Tensor.toRealVector (#gridX pdp2)
      val gy2 = Tensor.toRealVector (#gridY pdp2)
      val avg2 = Tensor.toRealVector (Tensor.contiguous (#average pdp2))

      (* Multi-output PDP check *)
      fun pred2Out mat =
        let val m = List.hd (Tensor.shape mat)
        in Tensor.zeros TensorDtype.f64 [m, 3] end
      val pdp1Multi = MlExplain.partialDependence1d {
        predictFn = pred2Out, x = x, feature = 1, gridResolution = 4, percentiles = (0.0, 1.0)
      }
      val pdp2Multi = MlExplain.partialDependence2d {
        predictFn = pred2Out, x = x, features = (0, 2), gridResolution = (3, 4), percentiles = (0.0, 1.0)
      }
    in
      check ("permutationImportance identifies feature 0 > feature 1 > unused feature 2 (= 0) and is deterministic",
        Tensor.shape impMean = [3]
        andalso Tensor.shape impStd = [3]
        andalso Tensor.shape (#importances permRes1) = [3, 5]
        andalso Tensor.get (impMean, [0]) > Tensor.get (impMean, [1])
        andalso Tensor.get (impMean, [1]) > 0.1
        andalso approx (1.0e~12, Tensor.get (impMean, [2]), 0.0)
        andalso approx (1.0e~12, Tensor.get (impStd, [2]), 0.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (impMean, #importancesMean permRes2));
      check ("partialDependence1d slope matches 5.0 and average equals mean(ICE)",
        Tensor.shape (#grid pdp1) = [6]
        andalso Tensor.shape (#average pdp1) = [6]
        andalso Tensor.shape (#individual pdp1) = [n, 6]
        andalso approx (1.0e~11,
          (RealVector.sub (a1, 5) - RealVector.sub (a1, 0))
          / (RealVector.sub (g1, 5) - RealVector.sub (g1, 0)),
          5.0)
        andalso approx (1.0e~11,
          RealVector.sub (ind1, 0 * 6 + 5) - RealVector.sub (ind1, 0 * 6 + 0),
          5.0 * (RealVector.sub (g1, 5) - RealVector.sub (g1, 0))));
      check ("partialDependence2d matches exact x0*x1 + 2*mean(x2) across grid",
        Tensor.shape (#gridX pdp2) = [4]
        andalso Tensor.shape (#gridY pdp2) = [5]
        andalso Tensor.shape (#average pdp2) = [4, 5]
        andalso approx (1.0e~11,
          RealVector.sub (avg2, 2 * 5 + 3),
          RealVector.sub (gx2, 2) * RealVector.sub (gy2, 3) + 2.0 * meanX2));
      check ("Multi-output PDP shapes match [G, K], [n, G, K], and [Gx, Gy, K]",
        Tensor.shape (#average pdp1Multi) = [4, 3]
        andalso Tensor.shape (#individual pdp1Multi) = [n, 4, 3]
        andalso Tensor.shape (#average pdp2Multi) = [3, 4, 3])
    end

  fun testValidationAndErrors () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([4, 2], [0.0, 1.0, 1.0, 2.0, 2.0, 3.0, 3.0, 4.0])
      val y = Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0])
      val dt = MlTree.fitDtRegressor {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}
      val coef2 = Tensor.fromList TensorDtype.f64 ([2], [1.0, 2.0])
      val xBadCols = Tensor.zeros TensorDtype.f64 [2, 3]
      val inf = 1.0 / 0.0
      val xInf = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, inf, 2.0, 3.0])
      fun idFn t = Tensor.sum {axes = SOME [1], keepdims = false} t
    in
      Expect.raises ("permutationImportance nRepeats <= 0 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlExplain.permutationImportance {predictScore = fn _ => 1.0, x = x, nRepeats = 0, seed = 0w1});
      Expect.raises ("partialDependence1d out-of-range feature raises InvalidInput",
        isMlErr MlError.InvalidInput,
        fn () => MlExplain.partialDependence1d {
          predictFn = idFn, x = x, feature = 2, gridResolution = 5, percentiles = (0.0, 1.0)
        });
      Expect.raises ("partialDependence2d duplicate features raises InvalidInput",
        isMlErr MlError.InvalidInput,
        fn () => MlExplain.partialDependence2d {
          predictFn = idFn, x = x, features = (1, 1), gridResolution = (4, 4), percentiles = (0.0, 1.0)
        });
      Expect.raises ("partialDependence1d bad percentiles raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlExplain.partialDependence1d {
          predictFn = idFn, x = x, feature = 0, gridResolution = 5, percentiles = (0.8, 0.2)
        });
      Expect.raises ("treeShapTreeRegressor rejects wrong feature count",
        isMlErr MlError.ShapeMismatch,
        fn () => MlExplain.treeShapTreeRegressor MlExplain.TreePathDependent dt xBadCols);
      Expect.raises ("treeShapTreeRegressor rejects NaN/Inf in x",
        isMlErr MlError.NonFiniteInput,
        fn () => MlExplain.treeShapTreeRegressor MlExplain.TreePathDependent dt xInf);
      Expect.raises ("linearShap rejects mismatched background columns",
        isMlErr MlError.ShapeMismatch,
        fn () => MlExplain.linearShap {coef = coef2, intercept = 0.0, background = xBadCols, correlated = false} x);
      Expect.raises ("kernelShap rejects nSamples <= 0",
        isMlErr MlError.InvalidConfig,
        fn () => MlExplain.kernelShap {predictFn = idFn, background = x, nSamples = 0, seed = 0w1} x)
    end

  fun testAuditRegressions () =
    let
      (* 1. Deep TreeSHAP (depth 55, rLeft = 0.99) verifies meet-in-the-middle unwinding stability *)
      val deepD = 55
      val deepNodes = Vector.tabulate (2 * deepD + 1, fn u =>
        if u < deepD then
          {feature = u, threshold = 0.5, catLeft = NONE, defaultLeft = false,
           leftChild = u + 1, rightChild = deepD + 1 + u,
           gain = 0.1, cover = Math.pow (0.99, Real.fromInt u), value = 0.0}
        else if u = deepD then
          {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
           leftChild = ~1, rightChild = ~1,
           gain = 0.0, cover = Math.pow (0.99, Real.fromInt deepD), value = 10.0}
        else
          let val parent = u - (deepD + 1)
          in
            {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
             leftChild = ~1, rightChild = ~1,
             gain = 0.0, cover = Math.pow (0.99, Real.fromInt parent) * 0.01, value = 0.0}
          end)
      val mDeep = MlGbdt.fromRegressorSpec {
        baseScore = 0.0, trees = Vector.fromList [{nodes = deepNodes}],
        nFeatures = deepD, learningRate = 1.0, loss = MlGbdt.SquaredError
      }
      val xDeep = Tensor.zeros TensorDtype.f64 [1, deepD]
      val explDeep = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mDeep xDeep
      val baseDeep = Tensor.item (#baseValues explDeep)
      val expectedBase = 10.0 * Math.pow (0.99, Real.fromInt deepD)
      val expectedPhi = (10.0 - expectedBase) / Real.fromInt deepD
      val deepPhiV = Tensor.toRealVector (Tensor.contiguous (#values explDeep))
      val deepSymOk =
        let
          fun lp j =
            if j >= deepD then true
            else approx (1.0e~11, RealVector.sub (deepPhiV, j), expectedPhi) andalso lp (j + 1)
        in lp 0 end

      (* 2. Zero-cover child + repeated feature TreeSHAP & Interactions parity *)
      val zcTree : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 0, threshold = 5.0, catLeft = NONE, defaultLeft = false,
         leftChild = 1, rightChild = 2, gain = 1.0, cover = 10.0, value = 0.0},
        {feature = 1, threshold = 3.0, catLeft = NONE, defaultLeft = false,
         leftChild = 3, rightChild = 4, gain = 1.0, cover = 6.0, value = 0.0},
        {feature = 0, threshold = 8.0, catLeft = NONE, defaultLeft = false,
         leftChild = 5, rightChild = 6, gain = 1.0, cover = 4.0, value = 0.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 4.0, value = 10.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 2.0, value = 2.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 0.0, value = 100.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 4.0, value = ~5.0}
      ]}
      val mZc = MlGbdt.fromRegressorSpec {
        baseScore = 0.0, trees = Vector.fromList [zcTree],
        nFeatures = 2, learningRate = 1.0, loss = MlGbdt.SquaredError
      }
      val xZc = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 1.0, 6.0, 4.0, 9.0, 2.0])
      val explZc = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mZc xZc
      val interZc = MlExplain.treeShapInteractionsGbdt mZc xZc
      val zcPhiV = Tensor.toRealVector (Tensor.contiguous (#values explZc))
      val zcIntV = Tensor.toRealVector (Tensor.contiguous (#interactions interZc))
      val xZcV = Tensor.toRealVector (Tensor.contiguous xZc)
      fun chkZcBrute i =
        if i >= 3 then true
        else
          let
            val row = Vector.tabulate (2, fn j => RealVector.sub (xZcV, i * 2 + j))
            val (_, bfPhi) = bruteForceGbdtRegPathShap (mZc, row)
            val bfInt = bruteForceGbdtRegPathInteractions (mZc, row)
          in
            approx (1.0e~11, RealVector.sub (zcPhiV, i * 2), Vector.sub (bfPhi, 0))
            andalso approx (1.0e~11, RealVector.sub (zcPhiV, i * 2 + 1), Vector.sub (bfPhi, 1))
            andalso approx (1.0e~11, RealVector.sub (zcIntV, i * 4 + 1), Vector.sub (bfInt, 1))
            andalso chkZcBrute (i + 1)
          end

      (* 3. KernelSHAP sampling mode (M=14, canEnum=false): unbiased importance weighting & single bg eval *)
      val mK = 14
      val bgK = Tensor.zeros TensorDtype.f64 [1, mK]
      val xK = Tensor.ones TensorDtype.f64 [1, mK]
      val bgCallCount = ref 0
      fun interact14 mat =
        let
          val nRows = List.hd (Tensor.shape mat)
          val () = if nRows = 1 then bgCallCount := !bgCallCount + 1 else ()
          val mv = Tensor.toRealVector (Tensor.contiguous mat)
        in
          Tensor.fromRealVector ([nRows], RealVector.tabulate (nRows, fn r =>
            let
              val off = r * mK
              fun lin (j, acc) =
                if j >= mK then acc
                else lin (j + 1, acc + Real.fromInt (j + 1) * 0.1 * RealVector.sub (mv, off + j))
              val x0 = RealVector.sub (mv, off + 0)
              val x1 = RealVector.sub (mv, off + 1)
              val x2 = RealVector.sub (mv, off + 2)
              val x3 = RealVector.sub (mv, off + 3)
              val x4 = RealVector.sub (mv, off + 4)
            in
              lin (0, 0.0) + x0 * x1 + 2.0 * x2 * x3 + 3.0 * x0 * x2 * x4
            end))
        end
      val kSamp = MlExplain.kernelShap {predictFn = interact14, background = bgK, nSamples = 600, seed = 0w42} xK
      val callsInsideKernelShap = !bgCallCount
      val kSampV = Tensor.toRealVector (Tensor.contiguous (#values kSamp))
      val truePhi14 = Vector.tabulate (mK, fn j =>
        let val base = Real.fromInt (j + 1) * 0.1
        in
          if j = 0 then base + 0.5 + 1.0
          else if j = 1 then base + 0.5
          else if j = 2 then base + 1.0 + 1.0
          else if j = 3 then base + 1.0
          else if j = 4 then base + 1.0
          else base
        end)
      val maxKErr =
        let
          fun lp (j, mx) =
            if j >= mK then mx
            else lp (j + 1, Real.max (mx, Real.abs (RealVector.sub (kSampV, j) - Vector.sub (truePhi14, j))))
        in lp (0, 0.0) end

      (* 4. Small-scale correlated LinearSHAP preserves correlation structure *)
      val (bgSmallL, _) =
        let
          fun lp (b, g, accRev) =
            if b >= 40 then (List.rev accRev, g)
            else
              let
                val (u0, g1) = Random.real g
                val (u1, g2) = Random.real g1
                val x0 = (u0 * 2.0 - 1.0) * 1.0e~7
                val x1 = 0.95 * x0 + 0.05 * (u1 - 0.5) * 1.0e~7
              in
                lp (b + 1, g2, x1 :: x0 :: accRev)
              end
        in lp (0, Random.fromSeed 0w303, []) end
      val bgSmall = Tensor.fromList TensorDtype.f64 ([40, 2], bgSmallL)
      val xSmall = Tensor.fromList TensorDtype.f64 ([1, 2], [2.0e~7, 1.9e~7])
      val coefSmall = Tensor.fromList TensorDtype.f64 ([2], [2.0, 0.0])
      val linSmall = MlExplain.linearShap {
        coef = coefSmall, intercept = 0.0, background = bgSmall, correlated = true
      } xSmall
      val linSmallV = Tensor.toRealVector (Tensor.contiguous (#values linSmall))

      (* 5. Allocation limit guard on partialDependence2d *)
      val xTiny2 = Tensor.fromList TensorDtype.f64 ([4, 2], [0.0, 1.0, 1.0, 2.0, 2.0, 3.0, 3.0, 4.0])
      fun idFn t = Tensor.sum {axes = SOME [1], keepdims = false} t
    in
      checkScalarConservation ("Deep depth-55 TreeSHAP conservation < 1e-11",
        explDeep, MlGbdt.predictRegressor mDeep xDeep);
      check ("Deep depth-55 TreeSHAP matches exact analytical symmetry without cancellation",
        approx (1.0e~11, baseDeep, expectedBase) andalso deepSymOk);
      checkScalarConservation ("Zero-cover branch TreeSHAP conservation < 1e-11",
        explZc, MlGbdt.predictRegressor mZc xZc);
      check ("Zero-cover branch + repeated feature TreeSHAP & Interactions match O(2^p) brute force",
        chkZcBrute 0);
      checkScalarConservation ("KernelSHAP sampling-mode (M=14) conservation < 1e-11",
        kSamp, interact14 xK);
      check ("KernelSHAP sampling-mode (M=14) is unbiased (< 0.25) and calls predictFn once for bg and once for x",
        maxKErr < 0.25 andalso callsInsideKernelShap = 2);
      check ("Small-scale (1e-7) correlated LinearSHAP preserves proxy attribution",
        Real.abs (RealVector.sub (linSmallV, 1)) > 1.0e~7);
      Expect.raises ("partialDependence2d huge grid raises LimitExceeded before allocating",
        isMlErr MlError.LimitExceeded,
        fn () => MlExplain.partialDependence2d {
          predictFn = idFn, x = xTiny2, features = (0, 1),
          gridResolution = (100000, 100000), percentiles = (0.0, 1.0)
        })
    end

  val tests =
    Test.describe "ml/explain"
      [Test.it "treeshap-conservation-all-models" testTreeShapConservationAllModels,
       Test.it "treeshap-nan-categorical-bruteforce" testTreeShapNanAndCategoricalAndBruteForce,
       Test.it "symmetry-dummy-and-interactions" testSymmetryDummyAndInteractions,
       Test.it "linear-and-kernel-shap" testLinearAndKernelShap,
       Test.it "permutation-and-partial-dependence" testPermutationAndPartialDependence,
       Test.it "validation-and-errors" testValidationAndErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlExplainTestsMain =
  Main (struct val name = "ml/explain" val tests = MlExplainTests.tests end)
val () = MlExplainTestsMain.main ()
