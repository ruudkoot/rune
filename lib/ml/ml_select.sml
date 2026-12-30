(* Cross-validation splitters, out-of-fold evaluation and prediction, and
   learning and validation curve diagnostics over `MlPipe` estimator specs.

   Implements: ML_SELECT *)
structure MlSelect :> ML_SELECT =
struct
  type split_indices = MlSplit.split_indices

  (* ---- Splitters ---- *)

  val trainTestSplit = MlSplit.trainTestIndices
  val kFold = MlSplit.kFold
  val stratifiedKFold = MlSplit.stratifiedKFold
  val groupKFold = MlSplit.groupKFold
  val stratifiedGroupKFold = MlSplit.stratifiedGroupKFold
  val repeatedKFold = MlSplit.repeatedKFold
  val repeatedStratifiedKFold = MlSplit.repeatedStratifiedKFold
  val leaveOneOut = MlSplit.leaveOneOut
  val leaveOneGroupOut = MlSplit.leaveOneGroupOut
  val shuffleSplit = MlSplit.shuffleSplit
  val stratifiedShuffleSplit = MlSplit.stratifiedShuffleSplit
  val timeSeriesSplit = MlSplit.timeSeriesSplit

  (* ---- Internal Validation & Scoring Helpers ---- *)

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int option =
    let
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let val mid = lo + (hi - lo) div 2
          in
            case Int64.compare (x, Vector.sub (v, mid)) of
              EQUAL => SOME mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length v - 1)
    end

  fun validateIndexTensor (what : string, n : int, idx : Tensor.i64) : int vector =
    let
      val len =
        case Tensor.shape idx of
          [k] => k
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              what ^ " fold indices must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if len <= 0 then
          MlError.fail (MlError.EmptyData, what ^ " fold indices must be non-empty")
        else
          ()
      val v = Tensor.toVector idx
    in
      Vector.tabulate (len, fn i =>
        let
          val iv = Int64.toInt (Vector.sub (v, i))
            handle Overflow => MlError.fail (MlError.InvalidInput, what ^ " index overflows int")
        in
          if iv < 0 orelse iv >= n then
            MlError.fail (MlError.InvalidInput,
              what ^ " fold index " ^ Int.toString iv ^
              " out of [0, " ^ Int.toString n ^ ")")
          else
            iv
        end)
    end

  fun validateCvFolds (n : int, cv : split_indices vector)
      : (split_indices * int vector * int vector) vector =
    let
      val nFolds = Vector.length cv
      val () =
        if nFolds <= 0 then
          MlError.fail (MlError.InvalidConfig, "cv must contain at least 1 fold")
        else
          ()
    in
      Vector.map (fn sp =>
        let
          val tr = validateIndexTensor ("train", n, #train sp)
          val te = validateIndexTensor ("test", n, #test sp)
        in
          (sp, tr, te)
        end) cv
    end

  fun alignProba (fitted : MlPipe.fitted_classifier, xIn : Tensor.f64,
                  globalClasses : Int64.int vector) : Tensor.f64 =
    case #predictProba fitted of
      NONE =>
        MlError.fail (MlError.UnsupportedOperation,
          "estimator '" ^ #name fitted ^ "' does not provide predictProba")
    | SOME pp =>
        let
          val raw = Tensor.contiguous (pp xIn)
          val (m, fcK) =
            case Tensor.shape raw of
              [r, c] => (r, c)
            | s =>
                MlError.fail (MlError.ShapeMismatch,
                  "predictProba must return 2-D [n, K], got rank " ^
                  Int.toString (List.length s))
          val expectedRows = Tensor.dim (xIn, 0)
          val () =
            if m <> expectedRows then
              MlError.fail (MlError.ShapeMismatch,
                "predictProba returned " ^ Int.toString m ^
                " rows, expected " ^ Int.toString expectedRows)
            else
              ()
          val k = Vector.length globalClasses
          val fcCv = Tensor.toVector (#classes fitted)
          val () =
            if Vector.length fcCv <> fcK then
              MlError.fail (MlError.ShapeMismatch,
                "predictProba column count does not match fitted classes")
            else
              ()
          val sameOrder =
            k = fcK andalso
            let
              fun lp c =
                if c >= k then true
                else if Vector.sub (globalClasses, c) = Vector.sub (fcCv, c) then lp (c + 1)
                else false
            in
              lp 0
            end
        in
          if sameOrder then raw
          else
            let
              val pv = Tensor.toRealVector raw
              val out = RealArray.array (m * k, 0.0)
              val colMap = Vector.tabulate (fcK, fn ec =>
                case bsearchI64 (globalClasses, Vector.sub (fcCv, ec)) of
                  SOME gc => gc
                | NONE =>
                    MlError.fail (MlError.InvalidLabel,
                      "fitted class label missing from global classes"))
              fun lpR i =
                if i >= m then ()
                else
                  let
                    val pBase = i * fcK
                    val oBase = i * k
                    fun lpC ec =
                      if ec >= fcK then ()
                      else
                        (RealArray.update (out, oBase + Vector.sub (colMap, ec),
                           RealVector.sub (pv, pBase + ec));
                         lpC (ec + 1))
                  in
                    lpC 0;
                    lpR (i + 1)
                  end
            in
              lpR 0;
              Tensor.fromRealVector ([m, k], RealArray.vector out)
            end
        end

  fun scoreClassModel (fitted : MlPipe.fitted_classifier, xEval : Tensor.f64,
                       yEval : Tensor.i64, globalClasses : Int64.int vector,
                       scorer : MlMetrics.class_scorer) : real =
    let
      val yPred = #predict fitted xEval
      val yProbaOpt =
        if #needsProba scorer then
          SOME (alignProba (fitted, xEval, globalClasses))
        else
          NONE
    in
      #score scorer {yTrue = yEval, yPred = yPred, yProba = yProbaOpt}
    end

  fun meanStd (rv : RealVector.vector) : real * real =
    let
      val n = RealVector.length rv
      val dn = Real.fromInt n
      fun sumLp (i, acc) =
        if i >= n then acc
        else sumLp (i + 1, acc + RealVector.sub (rv, i))
      val mu = sumLp (0, 0.0) / dn
      fun varLp (i, acc) =
        if i >= n then acc
        else
          let val d = RealVector.sub (rv, i) - mu
          in varLp (i + 1, acc + d * d) end
      val sd = Math.sqrt (Real.max (0.0, varLp (0, 0.0) / dn))
    in
      (mu, sd)
    end

  (* ---- crossValidate & crossValScore ---- *)

  fun crossValidateClass {estimator, x, y, sampleWeight, cv, scorer,
                          returnTrainScore, returnEstimators} =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val globalClasses = Tensor.toVector classes
      val wOpt = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val nFolds = Vector.length folds
      val testArr = RealArray.array (nFolds, 0.0)
      val trainArr = RealArray.array (if returnTrainScore then nFolds else 0, 0.0)
      val estListRev = ref ([] : MlPipe.fitted_classifier list)
      fun lp f =
        if f >= nFolds then ()
        else
          let
            val ({train, test}, _, _) = Vector.sub (folds, f)
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeLabels (y, train)
            val wTr = Option.map (fn w => MlMatrix.takeTargets (w, train)) wOpt
            val xTe = MlMatrix.takeRows (x, test)
            val yTe = MlMatrix.takeLabels (y, test)
            val fitted = #fit estimator (xTr, yTr, wTr)
            val scTe = scoreClassModel (fitted, xTe, yTe, globalClasses, scorer)
          in
            RealArray.update (testArr, f, scTe);
            if returnTrainScore then
              RealArray.update (trainArr, f,
                scoreClassModel (fitted, xTr, yTr, globalClasses, scorer))
            else ();
            if returnEstimators then
              estListRev := fitted :: !estListRev
            else ();
            lp (f + 1)
          end
      val () = lp 0
      val testVec = RealArray.vector testArr
      val (mu, sd) = meanStd testVec
    in
      {
        testScores = Tensor.fromRealVector ([nFolds], testVec),
        trainScores =
          if returnTrainScore then
            SOME (Tensor.fromRealVector ([nFolds], RealArray.vector trainArr))
          else NONE,
        estimators =
          if returnEstimators then
            SOME (Vector.fromList (List.rev (!estListRev)))
          else NONE,
        meanTestScore = mu,
        stdTestScore = sd
      }
    end

  fun crossValScoreClass {estimator, x, y, sampleWeight, cv, scorer} : Tensor.f64 =
    #testScores (crossValidateClass {
      estimator = estimator,
      x = x,
      y = y,
      sampleWeight = sampleWeight,
      cv = cv,
      scorer = scorer,
      returnTrainScore = false,
      returnEstimators = false
    })

  fun crossValidateReg {estimator, x, y, sampleWeight, cv, scorer,
                        returnTrainScore, returnEstimators} =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val wOpt = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val nFolds = Vector.length folds
      val testArr = RealArray.array (nFolds, 0.0)
      val trainArr = RealArray.array (if returnTrainScore then nFolds else 0, 0.0)
      val estListRev = ref ([] : MlPipe.fitted_regressor list)
      fun lp f =
        if f >= nFolds then ()
        else
          let
            val ({train, test}, _, _) = Vector.sub (folds, f)
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeTargets (y, train)
            val wTr = Option.map (fn w => MlMatrix.takeTargets (w, train)) wOpt
            val xTe = MlMatrix.takeRows (x, test)
            val yTe = MlMatrix.takeTargets (y, test)
            val fitted = #fit estimator (xTr, yTr, wTr)
            val yPredTe = #predict fitted xTe
            val scTe = #score scorer {yTrue = yTe, yPred = yPredTe}
          in
            RealArray.update (testArr, f, scTe);
            if returnTrainScore then
              let val yPredTr = #predict fitted xTr
              in
                RealArray.update (trainArr, f,
                  #score scorer {yTrue = yTr, yPred = yPredTr})
              end
            else ();
            if returnEstimators then
              estListRev := fitted :: !estListRev
            else ();
            lp (f + 1)
          end
      val () = lp 0
      val testVec = RealArray.vector testArr
      val (mu, sd) = meanStd testVec
    in
      {
        testScores = Tensor.fromRealVector ([nFolds], testVec),
        trainScores =
          if returnTrainScore then
            SOME (Tensor.fromRealVector ([nFolds], RealArray.vector trainArr))
          else NONE,
        estimators =
          if returnEstimators then
            SOME (Vector.fromList (List.rev (!estListRev)))
          else NONE,
        meanTestScore = mu,
        stdTestScore = sd
      }
    end

  fun crossValScoreReg {estimator, x, y, sampleWeight, cv, scorer} : Tensor.f64 =
    #testScores (crossValidateReg {
      estimator = estimator,
      x = x,
      y = y,
      sampleWeight = sampleWeight,
      cv = cv,
      scorer = scorer,
      returnTrainScore = false,
      returnEstimators = false
    })

  (* ---- crossValPredict ---- *)

  fun verifyPartition (n : int, folds : (split_indices * int vector * int vector) vector) : unit =
    let
      val counts = Array.array (n, 0)
      val () =
        Vector.app (fn (_, _, te) =>
          Vector.app (fn idx =>
            Array.update (counts, idx, Array.sub (counts, idx) + 1)) te) folds
      fun lp i =
        if i >= n then ()
        else
          let val c = Array.sub (counts, i)
          in
            if c <> 1 then
              MlError.fail (MlError.InvalidInput,
                "crossValPredict requires test folds to partition all samples; sample " ^
                Int.toString i ^ " appeared " ^ Int.toString c ^ " times")
            else
              lp (i + 1)
          end
    in
      lp 0
    end

  fun crossValPredictClass {estimator, x, y, sampleWeight, cv} : Tensor.i64 =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val _ = MlMatrix.validateLabels (n, y)
      val wOpt = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val () = verifyPartition (n, folds)
      val out = Array.array (n, Int64.fromInt 0)
      val () =
        Vector.app (fn ({train, test}, _, teIdx) =>
          let
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeLabels (y, train)
            val wTr = Option.map (fn w => MlMatrix.takeTargets (w, train)) wOpt
            val xTe = MlMatrix.takeRows (x, test)
            val fitted = #fit estimator (xTr, yTr, wTr)
            val preds = #predict fitted xTe
            val pv =
              case Tensor.shape preds of
                [m] =>
                  if m <> Vector.length teIdx then
                    MlError.fail (MlError.ShapeMismatch, "predict output length mismatch")
                  else Tensor.toVector preds
              | s =>
                  MlError.fail (MlError.ShapeMismatch,
                    "predict must return 1-D tensor, got rank " ^ Int.toString (List.length s))
            val m = Vector.length teIdx
            fun write i =
              if i >= m then ()
              else
                (Array.update (out, Vector.sub (teIdx, i), Vector.sub (pv, i));
                 write (i + 1))
          in
            write 0
          end) folds
    in
      Tensor.fromVector TensorDtype.i64 ([n], Array.vector out)
    end

  fun crossValPredictProba {estimator, x, y, sampleWeight, cv} : Tensor.f64 =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val globalClasses = Tensor.toVector classes
      val k = Vector.length globalClasses
      val wOpt = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val () = verifyPartition (n, folds)
      val out = RealArray.array (n * k, 0.0)
      val () =
        Vector.app (fn ({train, test}, _, teIdx) =>
          let
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeLabels (y, train)
            val wTr = Option.map (fn w => MlMatrix.takeTargets (w, train)) wOpt
            val xTe = MlMatrix.takeRows (x, test)
            val fitted = #fit estimator (xTr, yTr, wTr)
            val proba = alignProba (fitted, xTe, globalClasses)
            val pv = Tensor.toRealVector proba
            val m = Vector.length teIdx
            fun writeR i =
              if i >= m then ()
              else
                let
                  val dstRow = Vector.sub (teIdx, i)
                  val srcBase = i * k
                  val dstBase = dstRow * k
                  fun writeC c =
                    if c >= k then ()
                    else
                      (RealArray.update (out, dstBase + c, RealVector.sub (pv, srcBase + c));
                       writeC (c + 1))
                in
                  writeC 0;
                  writeR (i + 1)
                end
          in
            writeR 0
          end) folds
    in
      Tensor.fromRealVector ([n, k], RealArray.vector out)
    end

  fun crossValPredictReg {estimator, x, y, sampleWeight, cv} : Tensor.f64 =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val wOpt = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val () = verifyPartition (n, folds)
      val out = RealArray.array (n, 0.0)
      val () =
        Vector.app (fn ({train, test}, _, teIdx) =>
          let
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeTargets (y, train)
            val wTr = Option.map (fn w => MlMatrix.takeTargets (w, train)) wOpt
            val xTe = MlMatrix.takeRows (x, test)
            val fitted = #fit estimator (xTr, yTr, wTr)
            val preds = Tensor.contiguous (#predict fitted xTe)
            val pv =
              case Tensor.shape preds of
                [m] =>
                  if m <> Vector.length teIdx then
                    MlError.fail (MlError.ShapeMismatch, "predict output length mismatch")
                  else Tensor.toRealVector preds
              | s =>
                  MlError.fail (MlError.ShapeMismatch,
                    "predict must return 1-D tensor, got rank " ^ Int.toString (List.length s))
            val m = Vector.length teIdx
            fun write i =
              if i >= m then ()
              else
                (RealArray.update (out, Vector.sub (teIdx, i), RealVector.sub (pv, i));
                 write (i + 1))
          in
            write 0
          end) folds
    in
      Tensor.fromRealVector ([n], RealArray.vector out)
    end

  (* ---- Learning & Validation Curves ---- *)

  fun shuffleI64Tensor (t : Tensor.i64, g : Random.gen) : Tensor.i64 * Random.gen =
    let
      val v = Tensor.toVector t
      val n = Vector.length v
      val arr = Array.tabulate (n, fn i => Vector.sub (v, i))
      fun lp (i, gCur) =
        if i <= 0 then gCur
        else
          let
            val (w, gNext) = Random.below (Word64.fromInt (i + 1)) gCur
            val j = Word64.toInt w
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i - 1, gNext)
          end
      val gOut = lp (n - 1, g)
    in
      (Tensor.fromVector TensorDtype.i64 ([n], Array.vector arr), gOut)
    end

  fun resolveTrainSizes (trainSizes : real list,
                         folds : (split_indices * int vector * int vector) vector)
      : int vector =
    let
      val () =
        if List.null trainSizes then
          MlError.fail (MlError.InvalidConfig, "trainSizes must be non-empty")
        else
          ()
      val () =
        List.app (fn f =>
          if not (Real.isFinite f) orelse f <= 0.0 orelse f > 1.0 then
            MlError.fail (MlError.InvalidConfig,
              "each trainSize fraction must be finite in (0.0, 1.0]")
          else
            ()) trainSizes
      val nFolds = Vector.length folds
      val minTrainLen =
        let
          fun lp (f, mn) =
            if f >= nFolds then mn
            else lp (f + 1, Int.min (mn, Vector.length (#2 (Vector.sub (folds, f)))))
        in
          lp (1, Vector.length (#2 (Vector.sub (folds, 0))))
        end
    in
      Vector.fromList (List.map (fn frac =>
        Int.max (1, Int.min (minTrainLen, Real.round (frac * Real.fromInt minTrainLen))))
        trainSizes)
    end

  fun learningCurveClass {estimator, x, y, sampleWeight, cv, trainSizes,
                          scorer, shuffle, seed} =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val globalClasses = Tensor.toVector classes
      val wOpt = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val nFolds = Vector.length folds
      val absSizes = resolveTrainSizes (trainSizes, folds)
      val nSizes = Vector.length absSizes
      val trainOut = RealArray.array (nSizes * nFolds, 0.0)
      val testOut = RealArray.array (nSizes * nFolds, 0.0)
      val g0 = Random.fromSeed seed
      fun foldLp (f, g) =
        if f >= nFolds then ()
        else
          let
            val ({train, test}, _, _) = Vector.sub (folds, f)
            val (trainOrd, g') =
              if shuffle then shuffleI64Tensor (train, g) else (train, g)
            val xTe = MlMatrix.takeRows (x, test)
            val yTe = MlMatrix.takeLabels (y, test)
            fun sizeLp s =
              if s >= nSizes then ()
              else
                let
                  val m = Vector.sub (absSizes, s)
                  val trSub = Tensor.slice (trainOrd, [Tensor.Range {start = SOME 0, stop = SOME m, step = SOME 1}])
                  val xTr = MlMatrix.takeRows (x, trSub)
                  val yTr = MlMatrix.takeLabels (y, trSub)
                  val wTr = Option.map (fn w => MlMatrix.takeTargets (w, trSub)) wOpt
                  val fitted = #fit estimator (xTr, yTr, wTr)
                  val scTr = scoreClassModel (fitted, xTr, yTr, globalClasses, scorer)
                  val scTe = scoreClassModel (fitted, xTe, yTe, globalClasses, scorer)
                  val pos = s * nFolds + f
                in
                  RealArray.update (trainOut, pos, scTr);
                  RealArray.update (testOut, pos, scTe);
                  sizeLp (s + 1)
                end
          in
            sizeLp 0;
            foldLp (f + 1, g')
          end
      val () = foldLp (0, g0)
    in
      {
        trainSizesAbs = Tensor.fromVector TensorDtype.i64 ([nSizes], Vector.map Int64.fromInt absSizes),
        trainScores = Tensor.fromRealVector ([nSizes, nFolds], RealArray.vector trainOut),
        testScores = Tensor.fromRealVector ([nSizes, nFolds], RealArray.vector testOut)
      }
    end

  fun learningCurveReg {estimator, x, y, sampleWeight, cv, trainSizes,
                        scorer, shuffle, seed} =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val wOpt = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val nFolds = Vector.length folds
      val absSizes = resolveTrainSizes (trainSizes, folds)
      val nSizes = Vector.length absSizes
      val trainOut = RealArray.array (nSizes * nFolds, 0.0)
      val testOut = RealArray.array (nSizes * nFolds, 0.0)
      val g0 = Random.fromSeed seed
      fun foldLp (f, g) =
        if f >= nFolds then ()
        else
          let
            val ({train, test}, _, _) = Vector.sub (folds, f)
            val (trainOrd, g') =
              if shuffle then shuffleI64Tensor (train, g) else (train, g)
            val xTe = MlMatrix.takeRows (x, test)
            val yTe = MlMatrix.takeTargets (y, test)
            fun sizeLp s =
              if s >= nSizes then ()
              else
                let
                  val m = Vector.sub (absSizes, s)
                  val trSub = Tensor.slice (trainOrd, [Tensor.Range {start = SOME 0, stop = SOME m, step = SOME 1}])
                  val xTr = MlMatrix.takeRows (x, trSub)
                  val yTr = MlMatrix.takeTargets (y, trSub)
                  val wTr = Option.map (fn w => MlMatrix.takeTargets (w, trSub)) wOpt
                  val fitted = #fit estimator (xTr, yTr, wTr)
                  val scTr = #score scorer {yTrue = yTr, yPred = #predict fitted xTr}
                  val scTe = #score scorer {yTrue = yTe, yPred = #predict fitted xTe}
                  val pos = s * nFolds + f
                in
                  RealArray.update (trainOut, pos, scTr);
                  RealArray.update (testOut, pos, scTe);
                  sizeLp (s + 1)
                end
          in
            sizeLp 0;
            foldLp (f + 1, g')
          end
      val () = foldLp (0, g0)
    in
      {
        trainSizesAbs = Tensor.fromVector TensorDtype.i64 ([nSizes], Vector.map Int64.fromInt absSizes),
        trainScores = Tensor.fromRealVector ([nSizes, nFolds], RealArray.vector trainOut),
        testScores = Tensor.fromRealVector ([nSizes, nFolds], RealArray.vector testOut)
      }
    end

  fun validationCurveClass {buildEstimator, paramValues, x, y, sampleWeight, cv, scorer} =
    let
      val () =
        if List.null paramValues then
          MlError.fail (MlError.InvalidConfig, "paramValues must be non-empty")
        else
          ()
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val _ = MlMatrix.validateLabels (n, y)
      val _ = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val nFolds = Vector.length folds
      val nParams = List.length paramValues
      val trainOut = RealArray.array (nParams * nFolds, 0.0)
      val testOut = RealArray.array (nParams * nFolds, 0.0)
      fun paramLp (pIdx, []) = ignore pIdx
        | paramLp (pIdx, pVal :: rest) =
            let
              val est = buildEstimator pVal
              val res = crossValidateClass {
                estimator = est,
                x = x,
                y = y,
                sampleWeight = sampleWeight,
                cv = cv,
                scorer = scorer,
                returnTrainScore = true,
                returnEstimators = false
              }
              val trV = Tensor.toRealVector (valOf (#trainScores res))
              val teV = Tensor.toRealVector (#testScores res)
              val base = pIdx * nFolds
              fun copyF f =
                if f >= nFolds then ()
                else
                  (RealArray.update (trainOut, base + f, RealVector.sub (trV, f));
                   RealArray.update (testOut, base + f, RealVector.sub (teV, f));
                   copyF (f + 1))
            in
              copyF 0;
              paramLp (pIdx + 1, rest)
            end
      val () = paramLp (0, paramValues)
    in
      {
        trainScores = Tensor.fromRealVector ([nParams, nFolds], RealArray.vector trainOut),
        testScores = Tensor.fromRealVector ([nParams, nFolds], RealArray.vector testOut)
      }
    end

  fun validationCurveReg {buildEstimator, paramValues, x, y, sampleWeight, cv, scorer} =
    let
      val () =
        if List.null paramValues then
          MlError.fail (MlError.InvalidConfig, "paramValues must be non-empty")
        else
          ()
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val _ = Option.map (fn w => MlMatrix.validateWeights (n, SOME w)) sampleWeight
      val folds = validateCvFolds (n, cv)
      val nFolds = Vector.length folds
      val nParams = List.length paramValues
      val trainOut = RealArray.array (nParams * nFolds, 0.0)
      val testOut = RealArray.array (nParams * nFolds, 0.0)
      fun paramLp (pIdx, []) = ignore pIdx
        | paramLp (pIdx, pVal :: rest) =
            let
              val est = buildEstimator pVal
              val res = crossValidateReg {
                estimator = est,
                x = x,
                y = y,
                sampleWeight = sampleWeight,
                cv = cv,
                scorer = scorer,
                returnTrainScore = true,
                returnEstimators = false
              }
              val trV = Tensor.toRealVector (valOf (#trainScores res))
              val teV = Tensor.toRealVector (#testScores res)
              val base = pIdx * nFolds
              fun copyF f =
                if f >= nFolds then ()
                else
                  (RealArray.update (trainOut, base + f, RealVector.sub (trV, f));
                   RealArray.update (testOut, base + f, RealVector.sub (teV, f));
                   copyF (f + 1))
            in
              copyF 0;
              paramLp (pIdx + 1, rest)
            end
      val () = paramLp (0, paramValues)
    in
      {
        trainScores = Tensor.fromRealVector ([nParams, nFolds], RealArray.vector trainOut),
        testScores = Tensor.fromRealVector ([nParams, nFolds], RealArray.vector testOut)
      }
    end
end
