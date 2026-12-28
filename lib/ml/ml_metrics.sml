(* Classification, regression, clustering, ranking, and probability calibration
   evaluation metrics plus composable scorer objects for cross-validation and
   hyperparameter optimization.

   Implements: ML_METRICS *)
structure MlMetrics :> ML_METRICS =
struct
  datatype average = AvgBinary | AvgMicro | AvgMacro | AvgWeighted
  datatype multi_class_roc = RocOvr | RocOvo

  type class_report_row = {
    label : Int64.int,
    precision : real,
    recall : real,
    f1 : real,
    support : int
  }

  type class_report = {
    rows : class_report_row vector,
    accuracy : real,
    macroAvg : {precision : real, recall : real, f1 : real},
    weightedAvg : {precision : real, recall : real, f1 : real},
    totalSupport : int
  }

  type class_scorer = {
    name : string,
    needsProba : bool,
    score : {yTrue : Tensor.i64, yPred : Tensor.i64, yProba : Tensor.f64 option} -> real
  }

  type reg_scorer = {
    name : string,
    score : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  }

  (* ---- Internal Validation Helpers ---- *)

  fun check1dI64 (name : string, t : Tensor.i64) : Int64.int vector =
    case Tensor.shape t of
      [n] =>
        if n <= 0 then
          MlError.fail (MlError.EmptyData, name ^ " is empty")
        else
          Tensor.toVector t
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          name ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun checkPairI64 (yTrue : Tensor.i64, yPred : Tensor.i64)
      : int * Int64.int vector * Int64.int vector =
    let
      val yt = check1dI64 ("yTrue", yTrue)
      val yp = check1dI64 ("yPred", yPred)
      val n = Vector.length yt
    in
      if Vector.length yp <> n then
        MlError.fail (MlError.ShapeMismatch,
          "yTrue length " ^ Int.toString n ^ " does not match yPred length " ^
          Int.toString (Vector.length yp))
      else
        (n, yt, yp)
    end

  fun check1dF64 (name : string, t : Tensor.f64) : RealVector.vector =
    case Tensor.shape t of
      [n] =>
        if n <= 0 then
          MlError.fail (MlError.EmptyData, name ^ " is empty")
        else
          let
            val rv = Tensor.toRealVector (Tensor.contiguous t)
            fun lp i =
              if i >= n then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
              else MlError.fail (MlError.NonFiniteInput, name ^ " contains non-finite value")
            val () = lp 0
          in
            rv
          end
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          name ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun check2dF64 (name : string, t : Tensor.f64) : int * int * RealVector.vector =
    case Tensor.shape t of
      [n, k] =>
        if n <= 0 orelse k <= 0 then
          MlError.fail (MlError.EmptyData, name ^ " is empty")
        else
          let
            val rv = Tensor.toRealVector (Tensor.contiguous t)
            val total = n * k
            fun lp i =
              if i >= total then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
              else MlError.fail (MlError.NonFiniteInput, name ^ " contains non-finite value")
            val () = lp 0
          in
            (n, k, rv)
          end
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          name ^ " must be 2-D, got rank " ^ Int.toString (List.length s))

  fun checkPairF64 (yTrue : Tensor.f64, yPred : Tensor.f64)
      : int * RealVector.vector * RealVector.vector =
    let
      val yt = check1dF64 ("yTrue", yTrue)
      val yp = check1dF64 ("yPred", yPred)
      val n = RealVector.length yt
    in
      if RealVector.length yp <> n then
        MlError.fail (MlError.ShapeMismatch,
          "yTrue length " ^ Int.toString n ^ " does not match yPred length " ^
          Int.toString (RealVector.length yp))
      else
        (n, yt, yp)
    end

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int option =
    let
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val mv = Vector.sub (v, mid)
          in
            case Int64.compare (x, mv) of
              EQUAL => SOME mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length v - 1)
    end

  fun linearSearchI64 (v : Int64.int vector, x : Int64.int) : int option =
    let
      val len = Vector.length v
      fun lp i =
        if i >= len then NONE
        else if Vector.sub (v, i) = x then SOME i
        else lp (i + 1)
    in
      lp 0
    end

  fun binaryPosLabel (yt : Int64.int vector) : Int64.int * Int64.int =
    let
      val u = VectorSort.sortUnique Int64.compare yt
      val k = Vector.length u
    in
      if k = 0 then
        MlError.fail (MlError.EmptyData, "yTrue is empty")
      else if k = 1 then
        let
          val v = Vector.sub (u, 0)
        in
          if v = Int64.fromInt 1 then (Int64.fromInt 0, v)
          else (v, Int64.fromInt 1)
        end
      else if k = 2 then
        (Vector.sub (u, 0), Vector.sub (u, 1))
      else
        MlError.fail (MlError.InvalidLabel,
          "expected binary labels, got " ^ Int.toString k ^ " distinct classes")
    end

  fun binaryIndicators (yt : Int64.int vector) : int * int * int vector =
    let
      val (_, posLbl) = binaryPosLabel yt
      val n = Vector.length yt
      val nPos = ref 0
      val ind = Vector.tabulate (n, fn i =>
        if Vector.sub (yt, i) = posLbl then (nPos := !nPos + 1; 1) else 0)
      val np = !nPos
    in
      (np, n - np, ind)
    end

  (* ---- Classification Metrics ---- *)

  fun accuracy {yTrue, yPred, sampleWeight} : real =
    let
      val (n, yt, yp) = checkPairI64 (yTrue, yPred)
      val w = MlMatrix.validateWeights (n, sampleWeight)
      val wv = Tensor.toRealVector w
      fun lp (i, hitW, totW) =
        if i >= n then
          if totW <= 0.0 then 0.0 else hitW / totW
        else
          let
            val wi = RealVector.sub (wv, i)
            val hit = if Vector.sub (yt, i) = Vector.sub (yp, i) then wi else 0.0
          in
            lp (i + 1, hitW + hit, totW + wi)
          end
    in
      lp (0, 0.0, 0.0)
    end

  fun confusionMatrix {yTrue, yPred, labels} =
    let
      val (n, yt, yp) = checkPairI64 (yTrue, yPred)
      val (lblVec, sortedMode) =
        case labels of
          NONE =>
            let
              val combined = Vector.tabulate (2 * n, fn i =>
                if i < n then Vector.sub (yt, i) else Vector.sub (yp, i - n))
            in
              (VectorSort.sortUnique Int64.compare combined, true)
            end
        | SOME ls =>
            let
              val lv = check1dI64 ("labels", ls)
              val u = VectorSort.sortUnique Int64.compare lv
            in
              if Vector.length u <> Vector.length lv then
                MlError.fail (MlError.InvalidInput, "labels must not contain duplicates")
              else
                (lv, VectorSort.isSorted Int64.compare lv)
            end
      val k = Vector.length lblVec
      val () =
        if k > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "label count exceeds maxClasses")
        else if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt k, IntInf.fromInt k), IntInf.fromInt 8),
                          #maxBytes MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded, "confusionMatrix size exceeds maxBytes")
        else
          ()
      val findLbl =
        if sortedMode then (fn x => bsearchI64 (lblVec, x))
        else (fn x => linearSearchI64 (lblVec, x))
      val mat = Array.array (k * k, Int64.fromInt 0)
      fun lp i =
        if i >= n then ()
        else
          (case (findLbl (Vector.sub (yt, i)), findLbl (Vector.sub (yp, i))) of
             (SOME r, SOME c) =>
               let
                 val idx = r * k + c
               in
                 Array.update (mat, idx, Int64.+ (Array.sub (mat, idx), Int64.fromInt 1))
               end
           | _ => ();
           lp (i + 1))
      val () = lp 0
    in
      {
        labels = Tensor.fromVector TensorDtype.i64 ([k], lblVec),
        matrix = Tensor.fromVector TensorDtype.i64 ([k, k], Array.vector mat)
      }
    end

  fun balancedAccuracy {yTrue, yPred, sampleWeight} : real =
    let
      val (n, yt, yp) = checkPairI64 (yTrue, yPred)
      val w = MlMatrix.validateWeights (n, sampleWeight)
      val wv = Tensor.toRealVector w
      val classes = VectorSort.sortUnique Int64.compare yt
      val k = Vector.length classes
      val sup = RealArray.array (k, 0.0)
      val tp = RealArray.array (k, 0.0)
      fun lp i =
        if i >= n then ()
        else
          let
            val yti = Vector.sub (yt, i)
            val wi = RealVector.sub (wv, i)
          in
            case bsearchI64 (classes, yti) of
              SOME c =>
                (RealArray.update (sup, c, RealArray.sub (sup, c) + wi);
                 if yti = Vector.sub (yp, i) then
                   RealArray.update (tp, c, RealArray.sub (tp, c) + wi)
                 else ())
            | NONE => ();
            lp (i + 1)
          end
      val () = lp 0
      fun sumRec (c, acc, cnt) =
        if c >= k then
          if cnt = 0 then 0.0 else acc / Real.fromInt cnt
        else
          let
            val s = RealArray.sub (sup, c)
          in
            if s > 0.0 then
              sumRec (c + 1, acc + RealArray.sub (tp, c) / s, cnt + 1)
            else
              sumRec (c + 1, acc, cnt)
          end
    in
      sumRec (0, 0.0, 0)
    end

  fun classStats (yt : Int64.int vector, yp : Int64.int vector) =
    let
      val n = Vector.length yt
      val combined = Vector.tabulate (2 * n, fn i =>
        if i < n then Vector.sub (yt, i) else Vector.sub (yp, i - n))
      val classes = VectorSort.sortUnique Int64.compare combined
      val k = Vector.length classes
      val tp = Array.array (k, 0)
      val fp = Array.array (k, 0)
      val fnArr = Array.array (k, 0)
      val sup = Array.array (k, 0)
      fun lp i =
        if i >= n then ()
        else
          let
            val ytIdx = valOf (bsearchI64 (classes, Vector.sub (yt, i)))
            val ypIdx = valOf (bsearchI64 (classes, Vector.sub (yp, i)))
          in
            Array.update (sup, ytIdx, Array.sub (sup, ytIdx) + 1);
            if ytIdx = ypIdx then
              Array.update (tp, ytIdx, Array.sub (tp, ytIdx) + 1)
            else
              (Array.update (fnArr, ytIdx, Array.sub (fnArr, ytIdx) + 1);
               Array.update (fp, ypIdx, Array.sub (fp, ypIdx) + 1));
            lp (i + 1)
          end
      val () = lp 0
    in
      {classes = classes, k = k, tp = tp, fp = fp, fnArr = fnArr, sup = sup}
    end

  fun safeDiv (num : real, den : real) : real =
    if den <= 0.0 then 0.0 else num / den

  fun aggregateScores (avg : average, classes : Int64.int vector, k : int,
                       tp : int array, fp : int array, fnArr : int array,
                       sup : int array, perClass : int -> real,
                       microFn : int * int * int -> real) : real =
    case avg of
      AvgBinary =>
        if k > 2 then
          MlError.fail (MlError.InvalidLabel,
            "AvgBinary requires at most 2 classes, got " ^ Int.toString k)
        else if k = 1 then
          if Vector.sub (classes, 0) = Int64.fromInt 0 then 0.0
          else perClass 0
        else
          let
            val posIdx =
              case bsearchI64 (classes, Int64.fromInt 1) of
                SOME idx => idx
              | NONE => k - 1
          in
            perClass posIdx
          end
    | AvgMicro =>
        let
          fun sumArr (arr, i, acc) =
            if i >= k then acc else sumArr (arr, i + 1, acc + Array.sub (arr, i))
        in
          microFn (sumArr (tp, 0, 0), sumArr (fp, 0, 0), sumArr (fnArr, 0, 0))
        end
    | AvgMacro =>
        let
          fun lp (i, acc) =
            if i >= k then acc / Real.fromInt k
            else lp (i + 1, acc + perClass i)
        in
          lp (0, 0.0)
        end
    | AvgWeighted =>
        let
          fun lp (i, wSum, sSum) =
            if i >= k then
              if sSum <= 0.0 then 0.0 else wSum / sSum
            else
              let
                val s = Real.fromInt (Array.sub (sup, i))
              in
                lp (i + 1, wSum + s * perClass i, sSum + s)
              end
        in
          lp (0, 0.0, 0.0)
        end

  fun precision {average, yTrue, yPred} : real =
    let
      val (_, yt, yp) = checkPairI64 (yTrue, yPred)
      val {classes, k, tp, fp, fnArr, sup} = classStats (yt, yp)
      fun perC c =
        let
          val tpc = Real.fromInt (Array.sub (tp, c))
          val fpc = Real.fromInt (Array.sub (fp, c))
        in
          safeDiv (tpc, tpc + fpc)
        end
      fun micro (t, f, _) = safeDiv (Real.fromInt t, Real.fromInt (t + f))
    in
      aggregateScores (average, classes, k, tp, fp, fnArr, sup, perC, micro)
    end

  fun recall {average, yTrue, yPred} : real =
    let
      val (_, yt, yp) = checkPairI64 (yTrue, yPred)
      val {classes, k, tp, fp, fnArr, sup} = classStats (yt, yp)
      fun perC c =
        let
          val tpc = Real.fromInt (Array.sub (tp, c))
          val fnc = Real.fromInt (Array.sub (fnArr, c))
        in
          safeDiv (tpc, tpc + fnc)
        end
      fun micro (t, _, fnn) = safeDiv (Real.fromInt t, Real.fromInt (t + fnn))
    in
      aggregateScores (average, classes, k, tp, fp, fnArr, sup, perC, micro)
    end

  fun fbeta {beta, average, yTrue, yPred} : real =
    let
      val () =
        if not (Real.isFinite beta) orelse beta <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "beta must be finite and positive")
        else
          ()
      val (_, yt, yp) = checkPairI64 (yTrue, yPred)
      val {classes, k, tp, fp, fnArr, sup} = classStats (yt, yp)
      val b2 = beta * beta
      fun scoreFrom (t, f, fnn) =
        let
          val rt = Real.fromInt t
          val rf = Real.fromInt f
          val rn = Real.fromInt fnn
          val num = (1.0 + b2) * rt
          val den = (1.0 + b2) * rt + b2 * rn + rf
        in
          safeDiv (num, den)
        end
      fun perC c = scoreFrom (Array.sub (tp, c), Array.sub (fp, c), Array.sub (fnArr, c))
    in
      aggregateScores (average, classes, k, tp, fp, fnArr, sup, perC, scoreFrom)
    end

  fun f1 {average, yTrue, yPred} : real =
    fbeta {beta = 1.0, average = average, yTrue = yTrue, yPred = yPred}

  fun jaccardScore {average, yTrue, yPred} : real =
    let
      val (_, yt, yp) = checkPairI64 (yTrue, yPred)
      val {classes, k, tp, fp, fnArr, sup} = classStats (yt, yp)
      fun scoreFrom (t, f, fnn) =
        safeDiv (Real.fromInt t, Real.fromInt (t + f + fnn))
      fun perC c = scoreFrom (Array.sub (tp, c), Array.sub (fp, c), Array.sub (fnArr, c))
    in
      aggregateScores (average, classes, k, tp, fp, fnArr, sup, perC, scoreFrom)
    end

  fun classificationReport {yTrue, yPred} : class_report =
    let
      val (n, yt, yp) = checkPairI64 (yTrue, yPred)
      val {classes, k, tp, fp, fnArr, sup} = classStats (yt, yp)
      val rows = Vector.tabulate (k, fn c =>
        let
          val t = Real.fromInt (Array.sub (tp, c))
          val f = Real.fromInt (Array.sub (fp, c))
          val fnn = Real.fromInt (Array.sub (fnArr, c))
          val p = safeDiv (t, t + f)
          val r = safeDiv (t, t + fnn)
          val f1v = safeDiv (2.0 * t, 2.0 * t + f + fnn)
        in
          {
            label = Vector.sub (classes, c),
            precision = p,
            recall = r,
            f1 = f1v,
            support = Array.sub (sup, c)
          }
        end)
      val acc = accuracy {yTrue = yTrue, yPred = yPred, sampleWeight = NONE}
      fun sumMacro (i, ps, rs, fs) =
        if i >= k then
          let
            val dk = Real.fromInt k
          in
            {precision = ps / dk, recall = rs / dk, f1 = fs / dk}
          end
        else
          let
            val row = Vector.sub (rows, i)
          in
            sumMacro (i + 1, ps + #precision row, rs + #recall row, fs + #f1 row)
          end
      fun sumWeighted (i, ps, rs, fs, ss) =
        if i >= k then
          if ss <= 0.0 then {precision = 0.0, recall = 0.0, f1 = 0.0}
          else {precision = ps / ss, recall = rs / ss, f1 = fs / ss}
        else
          let
            val row = Vector.sub (rows, i)
            val w = Real.fromInt (#support row)
          in
            sumWeighted (i + 1, ps + w * #precision row, rs + w * #recall row, fs + w * #f1 row, ss + w)
          end
    in
      {
        rows = rows,
        accuracy = acc,
        macroAvg = sumMacro (0, 0.0, 0.0, 0.0),
        weightedAvg = sumWeighted (0, 0.0, 0.0, 0.0, 0.0),
        totalSupport = n
      }
    end

  fun binaryCurveStats (yt : Int64.int vector, ys : RealVector.vector) =
    let
      val n = Vector.length yt
      val () =
        if RealVector.length ys <> n then
          MlError.fail (MlError.ShapeMismatch, "yTrue and yScore lengths do not match")
        else
          ()
      val (nPos, nNeg, ind) = binaryIndicators yt
      val pairs = Array.tabulate (n, fn i => (RealVector.sub (ys, i), Vector.sub (ind, i)))
      val () = ArraySort.sort (fn ((s1, _), (s2, _)) => Real.compare (s2, s1)) pairs
      fun scan (i, tp, fp, tpsRev, fpsRev, thrRev) =
        if i >= n then
          (List.rev tpsRev, List.rev fpsRev, List.rev thrRev)
        else
          let
            val (s, _) = Array.sub (pairs, i)
            fun groupEnd (j, dt, df) =
              if j >= n then (j, dt, df)
              else
                let
                  val (sj, yj) = Array.sub (pairs, j)
                in
                  if Real.== (sj, s) then
                    groupEnd (j + 1, dt + yj, df + (1 - yj))
                  else
                    (j, dt, df)
                end
            val (nextI, dt, df) = groupEnd (i, 0, 0)
            val tp' = tp + dt
            val fp' = fp + df
          in
            scan (nextI, tp', fp', tp' :: tpsRev, fp' :: fpsRev, s :: thrRev)
          end
      val (tps, fps, thrs) = scan (0, 0, 0, [], [], [])
    in
      {nPos = nPos, nNeg = nNeg, tps = tps, fps = fps, thrs = thrs}
    end

  fun rocCurve {yTrue, yScore} =
    let
      val yt = check1dI64 ("yTrue", yTrue)
      val ys = check1dF64 ("yScore", yScore)
      val {nPos, nNeg, tps, fps, thrs} = binaryCurveStats (yt, ys)
      val (tps', fps', thrs') =
        case (tps, fps) of
          (t0 :: _, f0 :: _) =>
            if t0 <> 0 orelse f0 <> 0 then
              (0 :: tps, 0 :: fps, Real.posInf :: thrs)
            else
              (tps, fps, thrs)
        | _ => (0 :: tps, 0 :: fps, Real.posInf :: thrs)
      val denPos = if nPos <= 0 then 1.0 else Real.fromInt nPos
      val denNeg = if nNeg <= 0 then 1.0 else Real.fromInt nNeg
      val fprVec = RealVector.fromList (List.map (fn f => Real.fromInt f / denNeg) fps')
      val tprVec = RealVector.fromList (List.map (fn t => Real.fromInt t / denPos) tps')
      val thrVec = RealVector.fromList thrs'
      val len = RealVector.length fprVec
    in
      {
        fpr = Tensor.fromRealVector ([len], fprVec),
        tpr = Tensor.fromRealVector ([len], tprVec),
        thresholds = Tensor.fromRealVector ([len], thrVec)
      }
    end

  fun trapz (x : RealVector.vector, y : RealVector.vector) : real =
    let
      val n = RealVector.length x
      fun lp (i, acc) =
        if i >= n - 1 then acc
        else
          let
            val dx = RealVector.sub (x, i + 1) - RealVector.sub (x, i)
            val avgY = 0.5 * (RealVector.sub (y, i + 1) + RealVector.sub (y, i))
          in
            lp (i + 1, acc + dx * avgY)
          end
    in
      if n < 2 then 0.0 else lp (0, 0.0)
    end

  fun rocAuc {yTrue, yScore} : real =
    let
      val yt = check1dI64 ("yTrue", yTrue)
      val ys = check1dF64 ("yScore", yScore)
      val u = VectorSort.sortUnique Int64.compare yt
      val () =
        if Vector.length u <> 2 then
          MlError.fail (MlError.InvalidLabel,
            "rocAuc requires exactly 2 distinct classes in yTrue")
        else
          ()
      val {fpr, tpr, ...} = rocCurve {yTrue = yTrue, yScore = yScore}
    in
      trapz (Tensor.toRealVector fpr, Tensor.toRealVector tpr)
    end

  fun rocAucMulticlass {multiClass, average, yTrue, yProba} : real =
    let
      val yt = check1dI64 ("yTrue", yTrue)
      val (n, k, pv) = check2dF64 ("yProba", yProba)
      val () =
        if Vector.length yt <> n then
          MlError.fail (MlError.ShapeMismatch, "yTrue and yProba sample counts do not match")
        else if k < 2 then
          MlError.fail (MlError.ShapeMismatch, "yProba must have at least 2 columns")
        else
          ()
      val classes = VectorSort.sortUnique Int64.compare yt
      val () =
        if Vector.length classes <> k then
          MlError.fail (MlError.InvalidLabel,
            "unique class count in yTrue does not match yProba column count")
        else
          ()
      fun colScores (c : int) : Tensor.f64 =
        Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i => RealVector.sub (pv, i * k + c)))
      fun binTarget (cVal : Int64.int) : Tensor.i64 =
        Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
          if Vector.sub (yt, i) = cVal then Int64.fromInt 1 else Int64.fromInt 0))
      val counts = Array.array (k, 0)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let
                val c = valOf (bsearchI64 (classes, Vector.sub (yt, i)))
              in
                Array.update (counts, c, Array.sub (counts, c) + 1);
                lp (i + 1)
              end
        in
          lp 0
        end
    in
      case multiClass of
        RocOvr =>
          (case average of
             AvgBinary =>
               if k = 2 then
                 rocAuc {yTrue = binTarget (Vector.sub (classes, 1)), yScore = colScores 1}
               else
                 MlError.fail (MlError.InvalidConfig, "AvgBinary invalid for >2 classes")
           | AvgMicro =>
               let
                 val total = n * k
                 val yFlat = Array.array (total, Int64.fromInt 0)
                 val () =
                   let
                     fun lp i =
                       if i >= n then ()
                       else
                         let
                           val c = valOf (bsearchI64 (classes, Vector.sub (yt, i)))
                         in
                           Array.update (yFlat, i * k + c, Int64.fromInt 1);
                           lp (i + 1)
                         end
                   in
                     lp 0
                   end
               in
                 rocAuc {
                   yTrue = Tensor.fromVector TensorDtype.i64 ([total], Array.vector yFlat),
                   yScore = Tensor.fromRealVector ([total], pv)
                 }
               end
           | AvgMacro =>
               let
                 fun lp (c, acc) =
                   if c >= k then acc / Real.fromInt k
                   else
                     lp (c + 1, acc + rocAuc {
                       yTrue = binTarget (Vector.sub (classes, c)),
                       yScore = colScores c
                     })
               in
                 lp (0, 0.0)
               end
           | AvgWeighted =>
               let
                 fun lp (c, acc) =
                   if c >= k then acc / Real.fromInt n
                   else
                     let
                       val w = Real.fromInt (Array.sub (counts, c))
                       val auc = rocAuc {
                         yTrue = binTarget (Vector.sub (classes, c)),
                         yScore = colScores c
                       }
                     in
                       lp (c + 1, acc + w * auc)
                     end
               in
                 lp (0, 0.0)
               end)
      | RocOvo =>
          (case average of
             AvgMacro =>
               let
                 fun pairAuc (ci, cj) =
                   let
                     val lblI = Vector.sub (classes, ci)
                     val lblJ = Vector.sub (classes, cj)
                     val idxsRev = ref ([] : int list)
                     val () =
                       let
                         fun lp i =
                           if i >= n then ()
                           else
                             let
                               val v = Vector.sub (yt, i)
                             in
                               if v = lblI orelse v = lblJ then idxsRev := i :: !idxsRev else ();
                               lp (i + 1)
                             end
                       in
                         lp 0
                       end
                     val idxs = Vector.fromList (List.rev (!idxsRev))
                     val m = Vector.length idxs
                     val yIJ = Tensor.fromVector TensorDtype.i64 ([m], Vector.tabulate (m, fn r =>
                       if Vector.sub (yt, Vector.sub (idxs, r)) = lblI then Int64.fromInt 1 else Int64.fromInt 0))
                     val sI = Tensor.fromRealVector ([m], RealVector.tabulate (m, fn r =>
                       RealVector.sub (pv, Vector.sub (idxs, r) * k + ci)))
                     val sJ = Tensor.fromRealVector ([m], RealVector.tabulate (m, fn r =>
                       RealVector.sub (pv, Vector.sub (idxs, r) * k + cj)))
                     val yJI = Tensor.fromVector TensorDtype.i64 ([m], Vector.tabulate (m, fn r =>
                       if Vector.sub (yt, Vector.sub (idxs, r)) = lblJ then Int64.fromInt 1 else Int64.fromInt 0))
                   in
                     0.5 * (rocAuc {yTrue = yIJ, yScore = sI} + rocAuc {yTrue = yJI, yScore = sJ})
                   end
                 fun loopI (i, acc, cnt) =
                   if i >= k then acc / Real.fromInt cnt
                   else
                     let
                       fun loopJ (j, a, c) =
                         if j >= k then (a, c)
                         else loopJ (j + 1, a + pairAuc (i, j), c + 1)
                       val (a', c') = loopJ (i + 1, acc, cnt)
                     in
                       loopI (i + 1, a', c')
                     end
               in
                 loopI (0, 0.0, 0)
               end
           | AvgWeighted =>
               let
                 fun pairWeighted (ci, cj) =
                   let
                     val lblI = Vector.sub (classes, ci)
                     val lblJ = Vector.sub (classes, cj)
                     val idxsRev = ref ([] : int list)
                     val () =
                       let
                         fun lp i =
                           if i >= n then ()
                           else
                             let
                               val v = Vector.sub (yt, i)
                             in
                               if v = lblI orelse v = lblJ then idxsRev := i :: !idxsRev else ();
                               lp (i + 1)
                             end
                       in
                         lp 0
                       end
                     val idxs = Vector.fromList (List.rev (!idxsRev))
                     val m = Vector.length idxs
                     val yIJ = Tensor.fromVector TensorDtype.i64 ([m], Vector.tabulate (m, fn r =>
                       if Vector.sub (yt, Vector.sub (idxs, r)) = lblI then Int64.fromInt 1 else Int64.fromInt 0))
                     val yJI = Tensor.fromVector TensorDtype.i64 ([m], Vector.tabulate (m, fn r =>
                       if Vector.sub (yt, Vector.sub (idxs, r)) = lblJ then Int64.fromInt 1 else Int64.fromInt 0))
                     val sI = Tensor.fromRealVector ([m], RealVector.tabulate (m, fn r =>
                       RealVector.sub (pv, Vector.sub (idxs, r) * k + ci)))
                     val sJ = Tensor.fromRealVector ([m], RealVector.tabulate (m, fn r =>
                       RealVector.sub (pv, Vector.sub (idxs, r) * k + cj)))
                     val a = 0.5 * (rocAuc {yTrue = yIJ, yScore = sI} + rocAuc {yTrue = yJI, yScore = sJ})
                     val w = Real.fromInt (Array.sub (counts, ci) + Array.sub (counts, cj))
                   in
                     (w * a, w)
                   end
                 fun loopI (i, acc, wSum) =
                   if i >= k then if wSum <= 0.0 then 0.0 else acc / wSum
                   else
                     let
                       fun loopJ (j, a, ws) =
                         if j >= k then (a, ws)
                         else
                           let
                             val (wa, w) = pairWeighted (i, j)
                           in
                             loopJ (j + 1, a + wa, ws + w)
                           end
                       val (a', ws') = loopJ (i + 1, acc, wSum)
                     in
                       loopI (i + 1, a', ws')
                     end
               in
                 loopI (0, 0.0, 0.0)
               end
           | _ =>
               MlError.fail (MlError.InvalidConfig,
                 "RocOvo supports AvgMacro or AvgWeighted only"))
    end

  fun prCurve {yTrue, yScore} =
    let
      val yt = check1dI64 ("yTrue", yTrue)
      val ys = check1dF64 ("yScore", yScore)
      val {nPos, tps, fps, thrs, ...} = binaryCurveStats (yt, ys)
      val m = List.length thrs
      (* Reverse so thresholds are ascending (recall goes 1.0 -> 0.0), then append (1.0, 0.0) *)
      val tpsAsc = List.rev tps
      val fpsAsc = List.rev fps
      val thrsAsc = List.rev thrs
      val denPos = if nPos <= 0 then 1.0 else Real.fromInt nPos
      val precList =
        ListPair.map (fn (t, f) =>
          let val tot = t + f in if tot <= 0 then 1.0 else Real.fromInt t / Real.fromInt tot end)
          (tpsAsc, fpsAsc)
        @ [1.0]
      val recList =
        List.map (fn t => if nPos <= 0 then 0.0 else Real.fromInt t / denPos) tpsAsc
        @ [0.0]
    in
      {
        precision = Tensor.fromList TensorDtype.f64 ([m + 1], precList),
        recall = Tensor.fromList TensorDtype.f64 ([m + 1], recList),
        thresholds = Tensor.fromList TensorDtype.f64 ([m], thrsAsc)
      }
    end

  fun averagePrecision {yTrue, yScore} : real =
    let
      val yt = check1dI64 ("yTrue", yTrue)
      val _ = check1dF64 ("yScore", yScore)
      val u = VectorSort.sortUnique Int64.compare yt
      val () =
        if Vector.length u <> 2 then
          MlError.fail (MlError.InvalidLabel,
            "averagePrecision requires exactly 2 distinct classes in yTrue")
        else
          ()
      val {precision = pT, recall = rT, ...} = prCurve {yTrue = yTrue, yScore = yScore}
      val pv = Tensor.toRealVector pT
      val rv = Tensor.toRealVector rT
      val m = RealVector.length pv
      fun lp (i, acc) =
        if i >= m - 1 then acc
        else
          let
            val dr = RealVector.sub (rv, i) - RealVector.sub (rv, i + 1)
          in
            lp (i + 1, acc + dr * RealVector.sub (pv, i))
          end
    in
      lp (0, 0.0)
    end

  fun logLoss {eps, yTrue, yProba} : real =
    let
      val () =
        if not (Real.isFinite eps) orelse eps <= 0.0 orelse eps >= 0.5 then
          MlError.fail (MlError.InvalidConfig, "eps must be finite in (0, 0.5)")
        else
          ()
      val yt = check1dI64 ("yTrue", yTrue)
      val n = Vector.length yt
      fun clipP p = Real.max (eps, Real.min (1.0 - eps, p))
    in
      case Tensor.shape yProba of
        [m] =>
          let
            val () =
              if m <> n then MlError.fail (MlError.ShapeMismatch, "yTrue and yProba length mismatch")
              else ()
            val pv = check1dF64 ("yProba", yProba)
            fun lp (i, acc) =
              if i >= n then ~ (acc / Real.fromInt n)
              else
                let
                  val y = Vector.sub (yt, i)
                  val p = clipP (RealVector.sub (pv, i))
                in
                  if y = Int64.fromInt 1 then
                    lp (i + 1, acc + Math.ln p)
                  else if y = Int64.fromInt 0 then
                    lp (i + 1, acc + Math.ln (1.0 - p))
                  else
                    MlError.fail (MlError.InvalidLabel, "1-D logLoss requires labels in {0, 1}")
                end
          in
            lp (0, 0.0)
          end
      | [m, k] =>
          let
            val (nr, nc, pv) = check2dF64 ("yProba", yProba)
            val () =
              if nr <> n then MlError.fail (MlError.ShapeMismatch, "yTrue and yProba row mismatch")
              else if nc < 2 then MlError.fail (MlError.ShapeMismatch, "yProba must have >= 2 columns")
              else ()
            val _ = (m, k)
            fun lp (i, acc) =
              if i >= n then ~ (acc / Real.fromInt n)
              else
                let
                  val c = Int64.toInt (Vector.sub (yt, i))
                    handle Overflow => MlError.fail (MlError.InvalidLabel, "label overflows int")
                  val () =
                    if c < 0 orelse c >= nc then
                      MlError.fail (MlError.InvalidLabel,
                        "label " ^ Int.toString c ^ " out of [0, " ^ Int.toString nc ^ ")")
                    else ()
                  val base = i * nc
                  fun sumRaw (j, s) =
                    if j >= nc then s
                    else sumRaw (j + 1, s + Real.max (0.0, RealVector.sub (pv, base + j)))
                  val rawSum = sumRaw (0, 0.0)
                  fun normEntry j =
                    let val v = Real.max (0.0, RealVector.sub (pv, base + j))
                    in if rawSum > 0.0 then v / rawSum else v end
                  fun sumClip (j, s) =
                    if j >= nc then s
                    else sumClip (j + 1, s + clipP (normEntry j))
                  val rowSum = sumClip (0, 0.0)
                  val p = clipP (normEntry c) / rowSum
                in
                  lp (i + 1, acc + Math.ln p)
                end
          in
            lp (0, 0.0)
          end
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "yProba must be 1-D or 2-D, got rank " ^ Int.toString (List.length s))
    end

  fun brierScore {yTrue, yProb} : real =
    let
      val yt = check1dI64 ("yTrue", yTrue)
      val pv = check1dF64 ("yProb", yProb)
      val n = Vector.length yt
      val () =
        if RealVector.length pv <> n then
          MlError.fail (MlError.ShapeMismatch, "yTrue and yProb lengths do not match")
        else
          ()
      fun lp (i, acc) =
        if i >= n then acc / Real.fromInt n
        else
          let
            val yv = Vector.sub (yt, i)
            val y =
              if yv = Int64.fromInt 0 then 0.0
              else if yv = Int64.fromInt 1 then 1.0
              else MlError.fail (MlError.InvalidLabel, "brierScore requires labels in {0, 1}")
            val p = RealVector.sub (pv, i)
            val () =
              if p < 0.0 orelse p > 1.0 then
                MlError.fail (MlError.InvalidInput, "yProb must be in [0, 1]")
              else ()
            val d = y - p
          in
            lp (i + 1, acc + d * d)
          end
    in
      lp (0, 0.0)
    end

  fun labelMarginals (yTrue : Tensor.i64, yPred : Tensor.i64) =
    let
      val (n, yt, yp) = checkPairI64 (yTrue, yPred)
      val combined = Vector.tabulate (2 * n, fn i =>
        if i < n then Vector.sub (yt, i) else Vector.sub (yp, i - n))
      val classes = VectorSort.sortUnique Int64.compare combined
      val k = Vector.length classes
      val () =
        if k > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "label count exceeds maxClasses")
        else ()
      val zero = IntInf.fromInt 0
      val one = IntInf.fromInt 1
      val tSum = Array.array (k, zero)
      val pSum = Array.array (k, zero)
      val cDiag = ref zero
      fun lp i =
        if i >= n then ()
        else
          let
            val r = valOf (bsearchI64 (classes, Vector.sub (yt, i)))
            val c = valOf (bsearchI64 (classes, Vector.sub (yp, i)))
          in
            Array.update (tSum, r, IntInf.+ (Array.sub (tSum, r), one));
            Array.update (pSum, c, IntInf.+ (Array.sub (pSum, c), one));
            if r = c then cDiag := IntInf.+ (!cDiag, one) else ();
            lp (i + 1)
          end
      val () = lp 0
    in
      {k = k, tSum = tSum, pSum = pSum, cDiag = !cDiag, sTot = IntInf.fromInt n}
    end

  fun matthewsCorrcoef {yTrue, yPred} : real =
    let
      val {k, tSum, pSum, cDiag = c, sTot = s} = labelMarginals (yTrue, yPred)
      val zero = IntInf.fromInt 0
      fun sums (i, pt, pp, tt) =
        if i >= k then (pt, pp, tt)
        else
          let
            val pi = Array.sub (pSum, i)
            val ti = Array.sub (tSum, i)
          in
            sums (i + 1,
              IntInf.+ (pt, IntInf.* (pi, ti)),
              IntInf.+ (pp, IntInf.* (pi, pi)),
              IntInf.+ (tt, IntInf.* (ti, ti)))
          end
      val (pt, pp, tt) = sums (0, zero, zero, zero)
      val num = IntInf.- (IntInf.* (c, s), pt)
      val s2 = IntInf.* (s, s)
      val covYp = IntInf.- (s2, pp)
      val covYt = IntInf.- (s2, tt)
    in
      if IntInf.<= (covYp, zero) orelse IntInf.<= (covYt, zero) then 0.0
      else
        let
          val d1 = Math.sqrt (Real.fromLargeInt (IntInf.toLarge covYp))
          val d2 = Math.sqrt (Real.fromLargeInt (IntInf.toLarge covYt))
          val den = d1 * d2
        in
          if den <= 0.0 then 0.0
          else Real.fromLargeInt (IntInf.toLarge num) / den
        end
    end

  fun cohenKappa {yTrue, yPred} : real =
    let
      val {k, tSum, pSum, cDiag, sTot = s} = labelMarginals (yTrue, yPred)
      val zero = IntInf.fromInt 0
      val sumPt =
        let
          fun lp (i, acc) =
            if i >= k then acc
            else lp (i + 1, IntInf.+ (acc, IntInf.* (Array.sub (pSum, i), Array.sub (tSum, i))))
        in
          lp (0, zero)
        end
      val num = IntInf.- (IntInf.* (cDiag, s), sumPt)
      val den = IntInf.- (IntInf.* (s, s), sumPt)
    in
      if den = zero then
        if cDiag = s then 1.0 else 0.0
      else
        Real.fromLargeInt (IntInf.toLarge num) / Real.fromLargeInt (IntInf.toLarge den)
    end

  fun topKAccuracy {k, yTrue, yScore} : real =
    let
      val () =
        if k < 1 then MlError.fail (MlError.InvalidConfig, "k must be >= 1")
        else ()
      val yt = check1dI64 ("yTrue", yTrue)
      val n = Vector.length yt
    in
      case Tensor.shape yScore of
        [m] =>
          let
            val sv = check1dF64 ("yScore", yScore)
            val () =
              if m <> n then MlError.fail (MlError.ShapeMismatch, "length mismatch")
              else ()
            val (negLbl, posLbl) = binaryPosLabel yt
          in
            if k >= 2 then 1.0
            else
              let
                val thresh =
                  let
                    fun hasNegOrGt1 i =
                      if i >= n then false
                      else
                        let val v = RealVector.sub (sv, i)
                        in if v < 0.0 orelse v > 1.0 then true else hasNegOrGt1 (i + 1) end
                  in
                    if hasNegOrGt1 0 then 0.0 else 0.5
                  end
                fun lp (i, hits) =
                  if i >= n then Real.fromInt hits / Real.fromInt n
                  else
                    let
                      val pred = if RealVector.sub (sv, i) > thresh then posLbl else negLbl
                    in
                      lp (i + 1, hits + (if pred = Vector.sub (yt, i) then 1 else 0))
                    end
              in
                lp (0, 0)
              end
          end
      | [m, nc] =>
          let
            val (nr, _, sv) = check2dF64 ("yScore", yScore)
            val () =
              if nr <> n then MlError.fail (MlError.ShapeMismatch, "row count mismatch")
              else if nc < 2 then MlError.fail (MlError.ShapeMismatch, "yScore must have >= 2 columns")
              else ()
            val _ = m
            val kk = Int.min (k, nc)
            fun rowHit i =
              let
                val target = Int64.toInt (Vector.sub (yt, i))
                  handle Overflow => MlError.fail (MlError.InvalidLabel, "label overflows int")
                val () =
                  if target < 0 orelse target >= nc then
                    MlError.fail (MlError.InvalidLabel, "label out of column bounds")
                  else ()
                val base = i * nc
                val arr = Array.tabulate (nc, fn j => (RealVector.sub (sv, base + j), j))
                val () = ArraySort.sort (fn ((a, ja), (b, jb)) =>
                  case Real.compare (b, a) of
                    EQUAL => Int.compare (ja, jb)
                  | ord => ord) arr
                fun checkTop r =
                  if r >= kk then false
                  else if #2 (Array.sub (arr, r)) = target then true
                  else checkTop (r + 1)
              in
                if checkTop 0 then 1 else 0
              end
            fun lp (i, hits) =
              if i >= n then Real.fromInt hits / Real.fromInt n
              else lp (i + 1, hits + rowHit i)
          in
            lp (0, 0)
          end
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "yScore must be 1-D or 2-D, got rank " ^ Int.toString (List.length s))
    end

  fun hammingLoss {yTrue, yPred} : real =
    1.0 - accuracy {yTrue = yTrue, yPred = yPred, sampleWeight = NONE}

  (* ---- Regression Metrics ---- *)

  fun mse {yTrue, yPred, sampleWeight} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      val wv = Tensor.toRealVector (MlMatrix.validateWeights (n, sampleWeight))
      fun lp (i, acc, wSum) =
        if i >= n then acc / wSum
        else
          let
            val wi = RealVector.sub (wv, i)
            val d = RealVector.sub (yt, i) - RealVector.sub (yp, i)
          in
            lp (i + 1, acc + wi * d * d, wSum + wi)
          end
    in
      lp (0, 0.0, 0.0)
    end

  fun rmse {yTrue, yPred, sampleWeight} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      val wv = Tensor.toRealVector (MlMatrix.validateWeights (n, sampleWeight))
      fun maxRes (i, mx) =
        if i >= n then mx
        else
          let
            val wi = RealVector.sub (wv, i)
            val d = if wi > 0.0 then Real.abs (RealVector.sub (yt, i) - RealVector.sub (yp, i)) else 0.0
          in
            maxRes (i + 1, Real.max (mx, d))
          end
      val mx = maxRes (0, 0.0)
    in
      if mx <= 0.0 then 0.0
      else if not (Real.isFinite mx) then Math.sqrt (mse {yTrue = yTrue, yPred = yPred, sampleWeight = sampleWeight})
      else
        let
          fun lp (i, acc, wSum) =
            if i >= n then mx * Math.sqrt (acc / wSum)
            else
              let
                val wi = RealVector.sub (wv, i)
                val u = (RealVector.sub (yt, i) - RealVector.sub (yp, i)) / mx
              in
                lp (i + 1, acc + wi * u * u, wSum + wi)
              end
        in
          lp (0, 0.0, 0.0)
        end
    end

  fun mae {yTrue, yPred, sampleWeight} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      val wv = Tensor.toRealVector (MlMatrix.validateWeights (n, sampleWeight))
      fun lp (i, acc, wSum) =
        if i >= n then acc / wSum
        else
          let
            val wi = RealVector.sub (wv, i)
            val d = Real.abs (RealVector.sub (yt, i) - RealVector.sub (yp, i))
          in
            lp (i + 1, acc + wi * d, wSum + wi)
          end
    in
      lp (0, 0.0, 0.0)
    end

  fun mape {yTrue, yPred} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      val eps = 1.0e~15
      fun lp (i, acc) =
        if i >= n then acc / Real.fromInt n
        else
          let
            val y = RealVector.sub (yt, i)
            val yh = RealVector.sub (yp, i)
            val den = Real.max (Real.abs y, eps)
          in
            lp (i + 1, acc + Real.abs (y - yh) / den)
          end
    in
      lp (0, 0.0)
    end

  fun medianAbsoluteError {yTrue, yPred} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      val diffs = Vector.tabulate (n, fn i =>
        Real.abs (RealVector.sub (yt, i) - RealVector.sub (yp, i)))
    in
      Stats.quantile Stats.R7 (diffs, 0.5)
    end

  fun maxError {yTrue, yPred} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      fun lp (i, mx) =
        if i >= n then mx
        else
          let
            val d = Real.abs (RealVector.sub (yt, i) - RealVector.sub (yp, i))
          in
            lp (i + 1, Real.max (mx, d))
          end
    in
      lp (0, 0.0)
    end

  fun r2 {yTrue, yPred, sampleWeight} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      val wv = Tensor.toRealVector (MlMatrix.validateWeights (n, sampleWeight))
      fun bounds (i, firstPos, lo, hi, wSum) =
        if i >= n then (lo, hi, wSum)
        else
          let
            val wi = RealVector.sub (wv, i)
            val y = RealVector.sub (yt, i)
          in
            if wi <= 0.0 then bounds (i + 1, firstPos, lo, hi, wSum)
            else if firstPos then bounds (i + 1, false, y, y, wSum + wi)
            else bounds (i + 1, false, Real.min (lo, y), Real.max (hi, y), wSum + wi)
          end
      val (yLo, yHi, wSum) = bounds (0, true, 0.0, 0.0, 0.0)
      val isConstY = Real.== (yLo, yHi)
    in
      if isConstY then
        let
          fun hasRes i =
            if i >= n then false
            else if RealVector.sub (wv, i) > 0.0 andalso
                    not (Real.== (RealVector.sub (yt, i), RealVector.sub (yp, i))) then true
            else hasRes (i + 1)
        in
          if hasRes 0 then 0.0 else 1.0
        end
      else
        let
          val yMean =
            if Real.isFinite (yHi - yLo) then
              let
                fun lp (i, acc) =
                  if i >= n then yLo + acc / wSum
                  else
                    let val wi = RealVector.sub (wv, i)
                    in lp (i + 1, acc + wi * (RealVector.sub (yt, i) - yLo)) end
              in lp (0, 0.0) end
            else
              let
                val s = Real.max (Real.abs yLo, Real.abs yHi)
                fun lp (i, acc) =
                  if i >= n then s * (acc / wSum)
                  else
                    let val wi = RealVector.sub (wv, i)
                    in lp (i + 1, acc + wi * (RealVector.sub (yt, i) / s)) end
              in lp (0, 0.0) end
          fun maxScale (i, mx, mxAbs) =
            if i >= n then (mx, mxAbs)
            else if RealVector.sub (wv, i) <= 0.0 then maxScale (i + 1, mx, mxAbs)
            else
              let
                val y = RealVector.sub (yt, i)
                val yh = RealVector.sub (yp, i)
                val r = Real.abs (y - yh)
                val dy = Real.abs (y - yMean)
                val ma = Real.max (Real.abs y, Real.abs yh)
              in
                maxScale (i + 1, Real.max (mx, Real.max (r, dy)), Real.max (mxAbs, ma))
              end
          val (sc, mxAbs) = maxScale (0, 0.0, 0.0)
        in
          if sc <= 0.0 then 1.0
          else
            let
              val useDirect = Real.isFinite sc
              val divSc = if useDirect then sc else Real.max (1.0, mxAbs)
              val yMeanS = yMean / divSc
              fun ss (i, num, den) =
                if i >= n then (num, den)
                else
                  let
                    val wi = RealVector.sub (wv, i)
                  in
                    if wi <= 0.0 then ss (i + 1, num, den)
                    else
                      let
                        val y = RealVector.sub (yt, i)
                        val yh = RealVector.sub (yp, i)
                        val r = if useDirect then (y - yh) / divSc else (y / divSc) - (yh / divSc)
                        val dy = if useDirect then (y - yMean) / divSc else (y / divSc) - yMeanS
                      in
                        ss (i + 1, num + wi * r * r, den + wi * dy * dy)
                      end
                  end
              val (num, den) = ss (0, 0.0, 0.0)
            in
              if den <= 0.0 then (if num <= 0.0 then 1.0 else 0.0)
              else 1.0 - num / den
            end
        end
    end

  fun explainedVariance {yTrue, yPred} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      val dn = Real.fromInt n
      val y0 = RealVector.sub (yt, 0)
      val e0 = y0 - RealVector.sub (yp, 0)
      fun bounds (i, yLo, yHi, eLo, eHi, mxAbs) =
        if i >= n then (yLo, yHi, eLo, eHi, mxAbs)
        else
          let
            val y = RealVector.sub (yt, i)
            val yh = RealVector.sub (yp, i)
            val e = y - yh
            val ma = Real.max (Real.abs y, Real.abs yh)
          in
            bounds (i + 1, Real.min (yLo, y), Real.max (yHi, y),
              Real.min (eLo, e), Real.max (eHi, e), Real.max (mxAbs, ma))
          end
      val (yLo, yHi, eLo, eHi, mxAbs) =
        bounds (1, y0, y0, e0, e0, Real.max (Real.abs y0, Real.abs (RealVector.sub (yp, 0))))
      val constY = Real.== (yLo, yHi)
      val constE = Real.isFinite eLo andalso Real.isFinite eHi andalso Real.== (eLo, eHi)
    in
      if constE then 1.0
      else if constY then 0.0
      else
        let
          val useDirect = Real.isFinite (yHi - yLo) andalso Real.isFinite (eHi - eLo)
        in
          if useDirect then
            let
              fun shiftedMean (getV : int -> real, lo : real) : real =
                let
                  fun lp (i, acc) = if i >= n then lo + acc / dn else lp (i + 1, acc + (getV i - lo))
                in lp (0, 0.0) end
              val my = shiftedMean (fn i => RealVector.sub (yt, i), yLo)
              val me = shiftedMean (fn i => RealVector.sub (yt, i) - RealVector.sub (yp, i), eLo)
              val maxDy = Real.max (Real.abs (yHi - my), Real.abs (yLo - my))
              val maxDe = Real.max (Real.abs (eHi - me), Real.abs (eLo - me))
              val sc = Real.max (maxDy, maxDe)
            in
              if sc <= 0.0 then 1.0
              else
                let
                  fun vars (i, vy, ve) =
                    if i >= n then (vy, ve)
                    else
                      let
                        val y = RealVector.sub (yt, i)
                        val e = y - RealVector.sub (yp, i)
                        val dy = (y - my) / sc
                        val de = (e - me) / sc
                      in
                        vars (i + 1, vy + dy * dy, ve + de * de)
                      end
                  val (vy, ve) = vars (0, 0.0, 0.0)
                in
                  if vy <= 0.0 then (if ve <= 0.0 then 1.0 else 0.0)
                  else 1.0 - ve / vy
                end
            end
          else
            let
              val s = Real.max (1.0, mxAbs)
              fun meanS (i, sy, se) =
                if i >= n then (sy / dn, se / dn)
                else
                  let
                    val ys = RealVector.sub (yt, i) / s
                    val es = ys - RealVector.sub (yp, i) / s
                  in
                    meanS (i + 1, sy + ys, se + es)
                  end
              val (myS, meS) = meanS (0, 0.0, 0.0)
              fun vars (i, vy, ve) =
                if i >= n then (vy, ve)
                else
                  let
                    val ys = RealVector.sub (yt, i) / s
                    val es = ys - RealVector.sub (yp, i) / s
                    val dy = ys - myS
                    val de = es - meS
                  in
                    vars (i + 1, vy + dy * dy, ve + de * de)
                  end
              val (vy, ve) = vars (0, 0.0, 0.0)
            in
              if vy <= 0.0 then (if ve <= 0.0 then 1.0 else 0.0)
              else 1.0 - ve / vy
            end
        end
    end

  fun meanPinballLoss {alpha, yTrue, yPred} : real =
    let
      val () =
        if not (Real.isFinite alpha) orelse alpha < 0.0 orelse alpha > 1.0 then
          MlError.fail (MlError.InvalidConfig, "alpha must be finite in [0, 1]")
        else
          ()
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      fun lp (i, acc) =
        if i >= n then acc / Real.fromInt n
        else
          let
            val r = RealVector.sub (yt, i) - RealVector.sub (yp, i)
            val loss = if r >= 0.0 then alpha * r else (alpha - 1.0) * r
          in
            lp (i + 1, acc + loss)
          end
    in
      lp (0, 0.0)
    end

  fun huberLoss {delta, yTrue, yPred} : real =
    let
      val () =
        if not (Real.isFinite delta) orelse delta <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "delta must be finite and positive")
        else
          ()
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      fun lp (i, acc) =
        if i >= n then acc / Real.fromInt n
        else
          let
            val ar = Real.abs (RealVector.sub (yt, i) - RealVector.sub (yp, i))
            val loss =
              if ar <= delta then 0.5 * ar * ar
              else delta * (ar - 0.5 * delta)
          in
            lp (i + 1, acc + loss)
          end
    in
      lp (0, 0.0)
    end

  fun meanPoissonDeviance {yTrue, yPred} : real =
    let
      val (n, yt, yp) = checkPairF64 (yTrue, yPred)
      fun lp (i, acc) =
        if i >= n then acc / Real.fromInt n
        else
          let
            val y = RealVector.sub (yt, i)
            val yh = RealVector.sub (yp, i)
          in
            if y < 0.0 orelse yh <= 0.0 then
              MlError.fail (MlError.InvalidInput,
                "meanPoissonDeviance requires yTrue >= 0 and yPred > 0")
            else if Real.== (y, 0.0) then
              lp (i + 1, acc + 2.0 * yh)
            else
              lp (i + 1, acc + 2.0 * (y * Math.ln (y / yh) - (y - yh)))
          end
    in
      lp (0, 0.0)
    end

  (* ---- Clustering Metrics ---- *)

  fun clusterCheck (x : Tensor.f64, labels : Tensor.i64) =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, counts} = MlMatrix.validateLabels (n, labels)
      val k = Tensor.size classes
      val () =
        if k < 2 orelse k >= n then
          MlError.fail (MlError.InvalidLabel,
            "number of clusters must be in [2, nSamples - 1], got " ^ Int.toString k)
        else
          ()
      val lv = Tensor.toVector labels
      val cv = Tensor.toVector classes
      val cntVec = Tensor.toVector counts
      val cIdx = Vector.tabulate (n, fn i => valOf (bsearchI64 (cv, Vector.sub (lv, i))))
    in
      {n = n, p = p, k = k, cIdx = cIdx, counts = cntVec}
    end

  fun silhouetteSamples {metric, x, labels} : Tensor.f64 =
    let
      val {n, k, cIdx, counts, ...} = clusterCheck (x, labels)
      val () =
        if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt n), IntInf.fromInt 8),
                     #maxBytes MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded, "silhouette pairwise distance matrix exceeds maxBytes")
        else ()
      val dMat = Tensor.pdist metric x
        handle TensorError.TensorError {message, ...} =>
          MlError.fail (MlError.InvalidInput, message)
      val dv = Tensor.toRealVector dMat
      val sumPerCluster = RealArray.array (k, 0.0)
      val out = RealArray.array (n, 0.0)
      fun computeRow i =
        let
          val ci = Vector.sub (cIdx, i)
          val szI = Int64.toInt (Vector.sub (counts, ci))
        in
          if szI <= 1 then
            RealArray.update (out, i, 0.0)
          else
            let
              fun zeroC c =
                if c >= k then ()
                else (RealArray.update (sumPerCluster, c, 0.0); zeroC (c + 1))
              val () = zeroC 0
              val base = i * n
              fun accum j =
                if j >= n then ()
                else if j = i then accum (j + 1)
                else
                  let
                    val cj = Vector.sub (cIdx, j)
                  in
                    RealArray.update (sumPerCluster, cj,
                      RealArray.sub (sumPerCluster, cj) + RealVector.sub (dv, base + j));
                    accum (j + 1)
                  end
              val () = accum 0
              val a = RealArray.sub (sumPerCluster, ci) / Real.fromInt (szI - 1)
              fun minB (c, best) =
                if c >= k then best
                else if c = ci then minB (c + 1, best)
                else
                  let
                    val b = RealArray.sub (sumPerCluster, c) /
                            Real.fromInt (Int64.toInt (Vector.sub (counts, c)))
                  in
                    minB (c + 1, Real.min (best, b))
                  end
              val b = minB (0, Real.posInf)
              val m = Real.max (a, b)
              val s = if m <= 0.0 then 0.0 else (b - a) / m
            in
              RealArray.update (out, i, s)
            end
        end
      val () =
        let
          fun lp i = if i >= n then () else (computeRow i; lp (i + 1))
        in
          lp 0
        end
    in
      Tensor.fromRealVector ([n], RealArray.vector out)
    end

  fun silhouetteScore spec : real =
    let
      val s = silhouetteSamples spec
      val sv = Tensor.toRealVector s
      val n = RealVector.length sv
      fun lp (i, acc) =
        if i >= n then acc / Real.fromInt n
        else lp (i + 1, acc + RealVector.sub (sv, i))
    in
      lp (0, 0.0)
    end

  fun clusterCentroids (n : int, p : int, k : int, cIdx : int vector,
                        counts : Int64.int vector, xv : RealVector.vector) =
    let
      val gMean = RealArray.array (p, 0.0)
      val cMeans = RealArray.array (k * p, 0.0)
      val () =
        let
          fun lpRow i =
            if i >= n then ()
            else
              let
                val c = Vector.sub (cIdx, i)
                val xBase = i * p
                val cBase = c * p
                fun lpCol j =
                  if j >= p then ()
                  else
                    let
                      val v = RealVector.sub (xv, xBase + j)
                    in
                      RealArray.update (gMean, j, RealArray.sub (gMean, j) + v);
                      RealArray.update (cMeans, cBase + j, RealArray.sub (cMeans, cBase + j) + v);
                      lpCol (j + 1)
                    end
              in
                lpCol 0;
                lpRow (i + 1)
              end
        in
          lpRow 0
        end
      val dn = Real.fromInt n
      val () =
        let
          fun lpJ j =
            if j >= p then ()
            else (RealArray.update (gMean, j, RealArray.sub (gMean, j) / dn); lpJ (j + 1))
          fun lpC c =
            if c >= k then ()
            else
              let
                val dc = Real.fromInt (Int64.toInt (Vector.sub (counts, c)))
                val cBase = c * p
                fun lpJ' j =
                  if j >= p then ()
                  else (RealArray.update (cMeans, cBase + j, RealArray.sub (cMeans, cBase + j) / dc); lpJ' (j + 1))
              in
                lpJ' 0;
                lpC (c + 1)
              end
        in
          lpJ 0;
          lpC 0
        end
    in
      (gMean, cMeans)
    end

  fun calinskiHarabasz {x, labels} : real =
    let
      val {n, p, k, cIdx, counts} = clusterCheck (x, labels)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val (gMean, cMeans) = clusterCentroids (n, p, k, cIdx, counts, xv)
      fun computeBgss (c, acc) =
        if c >= k then acc
        else
          let
            val dc = Real.fromInt (Int64.toInt (Vector.sub (counts, c)))
            val cBase = c * p
            fun sq (j, s) =
              if j >= p then s
              else
                let val d = RealArray.sub (cMeans, cBase + j) - RealArray.sub (gMean, j)
                in sq (j + 1, s + d * d) end
          in
            computeBgss (c + 1, acc + dc * sq (0, 0.0))
          end
      fun computeWgss (i, acc) =
        if i >= n then acc
        else
          let
            val c = Vector.sub (cIdx, i)
            val xBase = i * p
            val cBase = c * p
            fun sq (j, s) =
              if j >= p then s
              else
                let val d = RealVector.sub (xv, xBase + j) - RealArray.sub (cMeans, cBase + j)
                in sq (j + 1, s + d * d) end
          in
            computeWgss (i + 1, acc + sq (0, 0.0))
          end
      val bgss = computeBgss (0, 0.0)
      val wgss = computeWgss (0, 0.0)
    in
      if wgss <= 0.0 then 1.0
      else (bgss / Real.fromInt (k - 1)) / (wgss / Real.fromInt (n - k))
    end

  fun daviesBouldin {x, labels} : real =
    let
      val {n, p, k, cIdx, counts} = clusterCheck (x, labels)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val (_, cMeans) = clusterCentroids (n, p, k, cIdx, counts, xv)
      val scatters = RealArray.array (k, 0.0)
      val () =
        let
          fun lpRow i =
            if i >= n then ()
            else
              let
                val c = Vector.sub (cIdx, i)
                val xBase = i * p
                val cBase = c * p
                fun sq (j, s) =
                  if j >= p then s
                  else
                    let val d = RealVector.sub (xv, xBase + j) - RealArray.sub (cMeans, cBase + j)
                    in sq (j + 1, s + d * d) end
              in
                RealArray.update (scatters, c, RealArray.sub (scatters, c) + Math.sqrt (sq (0, 0.0)));
                lpRow (i + 1)
              end
          fun divC c =
            if c >= k then ()
            else
              let val dc = Real.fromInt (Int64.toInt (Vector.sub (counts, c)))
              in RealArray.update (scatters, c, RealArray.sub (scatters, c) / dc); divC (c + 1) end
        in
          lpRow 0;
          divC 0
        end
      fun distC (c1, c2) =
        let
          val b1 = c1 * p
          val b2 = c2 * p
          fun sq (j, s) =
            if j >= p then Math.sqrt s
            else
              let val d = RealArray.sub (cMeans, b1 + j) - RealArray.sub (cMeans, b2 + j)
              in sq (j + 1, s + d * d) end
        in
          sq (0, 0.0)
        end
      fun sumDb (c, acc) =
        if c >= k then acc / Real.fromInt k
        else
          let
            val sc = RealArray.sub (scatters, c)
            fun maxR (l, mx) =
              if l >= k then mx
              else if l = c then maxR (l + 1, mx)
              else
                let
                  val mcl = distC (c, l)
                  val r = if mcl <= 0.0 then 0.0 else (sc + RealArray.sub (scatters, l)) / mcl
                in
                  maxR (l + 1, Real.max (mx, r))
                end
          in
            sumDb (c + 1, acc + maxR (0, 0.0))
          end
    in
      sumDb (0, 0.0)
    end

  fun contingency (labelsTrue : Tensor.i64, labelsPred : Tensor.i64) =
    let
      val (n, yt, yp) = checkPairI64 (labelsTrue, labelsPred)
      val cTrue = VectorSort.sortUnique Int64.compare yt
      val cPred = VectorSort.sortUnique Int64.compare yp
      val r = Vector.length cTrue
      val c = Vector.length cPred
      val aSum = Array.array (r, 0)
      val bSum = Array.array (c, 0)
      val pairs = Array.tabulate (n, fn i =>
        let
          val ri = valOf (bsearchI64 (cTrue, Vector.sub (yt, i)))
          val ci = valOf (bsearchI64 (cPred, Vector.sub (yp, i)))
        in
          Array.update (aSum, ri, Array.sub (aSum, ri) + 1);
          Array.update (bSum, ci, Array.sub (bSum, ci) + 1);
          (ri, ci)
        end)
      val () = ArraySort.sort (fn ((r1, c1), (r2, c2)) =>
        case Int.compare (r1, r2) of EQUAL => Int.compare (c1, c2) | ord => ord) pairs
      fun rle (i, curR, curC, curCnt, accRev) =
        if i >= n then Vector.fromList (List.rev ((curR, curC, curCnt) :: accRev))
        else
          let val (ri, ci) = Array.sub (pairs, i)
          in
            if ri = curR andalso ci = curC then
              rle (i + 1, curR, curC, curCnt + 1, accRev)
            else
              rle (i + 1, ri, ci, 1, (curR, curC, curCnt) :: accRev)
          end
      val (r0, c0) = Array.sub (pairs, 0)
      val entries = rle (1, r0, c0, 1, [])
    in
      {n = n, r = r, c = c, entries = entries, aSum = aSum, bSum = bSum}
    end

  fun comb2Inf (x : int) : IntInf.int =
    let
      val ix = IntInf.fromInt x
    in
      IntInf.div (IntInf.* (ix, IntInf.- (ix, IntInf.fromInt 1)), IntInf.fromInt 2)
    end

  fun adjustedRandScore {labelsTrue, labelsPred} : real =
    let
      val {n, r, c, entries, aSum, bSum} = contingency (labelsTrue, labelsPred)
    in
      if (r = 1 andalso c = 1) orelse (r = n andalso c = n) then 1.0
      else
        let
          val zero = IntInf.fromInt 0
          val two = IntInf.fromInt 2
          val nEnt = Vector.length entries
          fun sumEnt (i, acc) =
            if i >= nEnt then acc
            else sumEnt (i + 1, IntInf.+ (acc, comb2Inf (#3 (Vector.sub (entries, i)))))
          fun sumVec (arr, len, i, acc) =
            if i >= len then acc else sumVec (arr, len, i + 1, IntInf.+ (acc, comb2Inf (Array.sub (arr, i))))
          val sumNij = sumEnt (0, zero)
          val sumA = sumVec (aSum, r, 0, zero)
          val sumB = sumVec (bSum, c, 0, zero)
          val cn = comb2Inf n
          val prodAB2 = IntInf.* (two, IntInf.* (sumA, sumB))
          val num = IntInf.- (IntInf.* (two, IntInf.* (cn, sumNij)), prodAB2)
          val den = IntInf.- (IntInf.* (cn, IntInf.+ (sumA, sumB)), prodAB2)
        in
          if den = zero then 1.0
          else Real.fromLargeInt (IntInf.toLarge num) / Real.fromLargeInt (IntInf.toLarge den)
        end
    end

  fun entropyAndMi (n : int, r : int, c : int, entries : (int * int * int) vector,
                    aSum : int array, bSum : int array) =
    let
      val dn = Real.fromInt n
      fun ent (arr, len, i, acc) =
        if i >= len then acc
        else
          let val v = Array.sub (arr, i)
          in
            if v <= 0 then ent (arr, len, i + 1, acc)
            else
              let val p = Real.fromInt v / dn
              in ent (arr, len, i + 1, acc - p * Math.ln p) end
          end
      val hc = ent (aSum, r, 0, 0.0)
      val hk = ent (bSum, c, 0, 0.0)
      val nEnt = Vector.length entries
      fun miLoop (i, acc) =
        if i >= nEnt then acc
        else
          let
            val (ri, ci, nij) = Vector.sub (entries, i)
            val ai = Real.fromInt (Array.sub (aSum, ri))
            val bj = Real.fromInt (Array.sub (bSum, ci))
            val rnij = Real.fromInt nij
          in
            miLoop (i + 1, acc + (rnij / dn) * Math.ln ((dn * rnij) / (ai * bj)))
          end
      val mi = miLoop (0, 0.0)
    in
      {hc = hc, hk = hk, mi = mi}
    end

  fun groupIntMultiplicities (arr : int array, len : int) : (int * int) vector =
    if len <= 0 then Vector.fromList []
    else
      let
        val tmp = Array.tabulate (len, fn i => Array.sub (arr, i))
        val () = ArraySort.sort Int.compare tmp
        fun lp (i, curV, curCnt, accRev) =
          if i >= len then Vector.fromList (List.rev ((curV, curCnt) :: accRev))
          else
            let val v = Array.sub (tmp, i)
            in
              if v = curV then lp (i + 1, curV, curCnt + 1, accRev)
              else lp (i + 1, v, 1, (curV, curCnt) :: accRev)
            end
      in
        lp (1, Array.sub (tmp, 0), 1, [])
      end

  fun normalizedMutualInfo {labelsTrue, labelsPred} : real =
    let
      val {n, r, c, entries, aSum, bSum} = contingency (labelsTrue, labelsPred)
      val {hc, hk, mi} = entropyAndMi (n, r, c, entries, aSum, bSum)
      val den = 0.5 * (hc + hk)
    in
      if hc <= 0.0 andalso hk <= 0.0 then 1.0
      else if den <= 0.0 then 0.0
      else Real.max (0.0, Real.min (1.0, mi / den))
    end

  fun adjustedMutualInfo {labelsTrue, labelsPred} : real =
    let
      val {n, r, c, entries, aSum, bSum} = contingency (labelsTrue, labelsPred)
      val {hc, hk, mi} = entropyAndMi (n, r, c, entries, aSum, bSum)
    in
      if (r = 1 andalso c = 1) orelse (r = n andalso c = n) orelse (hc <= 0.0 andalso hk <= 0.0) then 1.0
      else
        let
          val dn = Real.fromInt n
          val logNfact = Special.lgamma (dn + 1.0)
          fun lgFact x = Special.lgamma (Real.fromInt (x + 1))
          val aGroups = groupIntMultiplicities (aSum, r)
          val bGroups = groupIntMultiplicities (bSum, c)
          val nAg = Vector.length aGroups
          val nBg = Vector.length bGroups
          fun emiLoop (i, acc) =
            if i >= nAg then acc
            else
              let
                val (ai, multA) = Vector.sub (aGroups, i)
                val lga = lgFact ai
                val lgna = lgFact (n - ai)
                val rMultA = Real.fromInt multA
                fun colLoop (j, s) =
                  if j >= nBg then s
                  else
                    let
                      val (bj, multB) = Vector.sub (bGroups, j)
                      val lgb = lgFact bj
                      val lgnb = lgFact (n - bj)
                      val lo = Int.max (1, ai + bj - n)
                      val hi = Int.min (ai, bj)
                      val numConst = lga + lgb + lgna + lgnb - logNfact
                      fun nijLoop (nij, t) =
                        if nij > hi then t
                        else
                          let
                            val rn = Real.fromInt nij
                            val term1 = (rn / dn) * Math.ln ((dn * rn) / (Real.fromInt ai * Real.fromInt bj))
                            val logP = numConst - lgFact nij - lgFact (ai - nij) -
                                       lgFact (bj - nij) - lgFact (n - ai - bj + nij)
                          in
                            nijLoop (nij + 1, t + term1 * Math.exp logP)
                          end
                    in
                      colLoop (j + 1, s + rMultA * Real.fromInt multB * nijLoop (lo, 0.0))
                    end
              in
                emiLoop (i + 1, acc + colLoop (0, 0.0))
              end
          val emi = emiLoop (0, 0.0)
          val den = 0.5 * (hc + hk) - emi
        in
          if Real.abs den <= 1.0e~15 then
            if Real.abs (mi - emi) <= 1.0e~15 then 1.0 else 0.0
          else
            (mi - emi) / den
        end
    end

  fun homogeneityCompletenessVMeasure {labelsTrue, labelsPred} =
    let
      val {n, r, c, entries, aSum, bSum} = contingency (labelsTrue, labelsPred)
      val {hc, hk, mi} = entropyAndMi (n, r, c, entries, aSum, bSum)
      val h = if hc <= 0.0 then 1.0 else Real.max (0.0, Real.min (1.0, mi / hc))
      val comp = if hk <= 0.0 then 1.0 else Real.max (0.0, Real.min (1.0, mi / hk))
      val v = if h + comp <= 0.0 then 0.0 else 2.0 * h * comp / (h + comp)
    in
      {homogeneity = h, completeness = comp, vMeasure = v}
    end

  fun fowlkesMallows {labelsTrue, labelsPred} : real =
    let
      val {n = _, r, c, entries, aSum, bSum} = contingency (labelsTrue, labelsPred)
      val zero = IntInf.fromInt 0
      val nEnt = Vector.length entries
      fun sumEnt (i, acc) =
        if i >= nEnt then acc
        else sumEnt (i + 1, IntInf.+ (acc, comb2Inf (#3 (Vector.sub (entries, i)))))
      fun sumVec (arr, len, i, acc) =
        if i >= len then acc else sumVec (arr, len, i + 1, IntInf.+ (acc, comb2Inf (Array.sub (arr, i))))
      val tpInf = sumEnt (0, zero)
      val pInf = sumVec (aSum, r, 0, zero)
      val qInf = sumVec (bSum, c, 0, zero)
    in
      if tpInf = zero orelse pInf = zero orelse qInf = zero then 0.0
      else
        let
          val tp = Real.fromLargeInt (IntInf.toLarge tpInf)
          val p = Real.fromLargeInt (IntInf.toLarge pInf)
          val q = Real.fromLargeInt (IntInf.toLarge qInf)
        in
          Math.sqrt (tp / p) * Math.sqrt (tp / q)
        end
    end

  (* ---- Ranking & Calibration Metrics ---- *)

  fun log2 (x : real) : real = Math.ln x / Math.ln 2.0

  fun singleDcg (kOpt : int option, rel : real vector, scores : real vector) : real =
    let
      val m = Vector.length rel
      val kk =
        case kOpt of
          NONE => m
        | SOME k =>
            if k <= 0 then MlError.fail (MlError.InvalidConfig, "k must be positive")
            else Int.min (k, m)
      val pairs = Array.tabulate (m, fn i => (Vector.sub (scores, i), Vector.sub (rel, i)))
      val () = ArraySort.sort (fn ((s1, _), (s2, _)) => Real.compare (s2, s1)) pairs
      fun disc (r : int) : real = 1.0 / log2 (Real.fromInt (r + 2))
      fun lp (i, acc) =
        if i >= kk then acc
        else
          let
            val s = #1 (Array.sub (pairs, i))
            fun groupEnd (j, sumRel) =
              if j >= m then (j, sumRel)
              else
                let val (sj, rj) = Array.sub (pairs, j)
                in if Real.== (sj, s) then groupEnd (j + 1, sumRel + rj) else (j, sumRel) end
            val (nextI, sumRel) = groupEnd (i, 0.0)
            val cnt = Real.fromInt (nextI - i)
            val avgRel = sumRel / cnt
            val endR = Int.min (nextI, kk)
            fun sumDisc (r, dAcc) =
              if r >= endR then dAcc else sumDisc (r + 1, dAcc + disc r)
          in
            lp (nextI, acc + avgRel * sumDisc (i, 0.0))
          end
    in
      lp (0, 0.0)
    end

  fun singleNdcg (kOpt : int option, rel : real vector, scores : real vector) : real =
    let
      val m = Vector.length rel
      val () =
        let
          fun chk i =
            if i >= m then ()
            else if Vector.sub (rel, i) < 0.0 then
              MlError.fail (MlError.InvalidInput, "ndcgScore requires non-negative yTrue")
            else chk (i + 1)
        in
          chk 0
        end
      val idcg = singleDcg (kOpt, rel, rel)
    in
      if idcg <= 0.0 then 0.0
      else singleDcg (kOpt, rel, scores) / idcg
    end

  fun ndcgScore {k, yTrue, yScore} : real =
    case (Tensor.shape yTrue, Tensor.shape yScore) of
      ([m1], [m2]) =>
        let
          val yt = check1dF64 ("yTrue", yTrue)
          val ys = check1dF64 ("yScore", yScore)
          val () =
            if m1 <> m2 then MlError.fail (MlError.ShapeMismatch, "length mismatch")
            else ()
          val v1 = Vector.tabulate (m1, fn i => RealVector.sub (yt, i))
          val v2 = Vector.tabulate (m1, fn i => RealVector.sub (ys, i))
        in
          singleNdcg (k, v1, v2)
        end
    | ([q1, m1], [q2, m2]) =>
        let
          val (nq, m, yt) = check2dF64 ("yTrue", yTrue)
          val (nq2, m2', ys) = check2dF64 ("yScore", yScore)
          val () =
            if nq <> nq2 orelse m <> m2' then
              MlError.fail (MlError.ShapeMismatch, "yTrue and yScore shapes do not match")
            else ()
          val _ = (q1, m1, q2, m2)
          fun lp (q, acc) =
            if q >= nq then acc / Real.fromInt nq
            else
              let
                val b = q * m
                val v1 = Vector.tabulate (m, fn j => RealVector.sub (yt, b + j))
                val v2 = Vector.tabulate (m, fn j => RealVector.sub (ys, b + j))
              in
                lp (q + 1, acc + singleNdcg (k, v1, v2))
              end
        in
          lp (0, 0.0)
        end
    | _ =>
        MlError.fail (MlError.ShapeMismatch, "yTrue and yScore must both be 1-D or 2-D")

  fun singleApAtK (k : int, rel : Int64.int vector, scores : real vector) : real =
    let
      val m = Vector.length rel
      val kk = Int.min (k, m)
      val pairs = Array.tabulate (m, fn i =>
        (Vector.sub (scores, i), if Int64.> (Vector.sub (rel, i), Int64.fromInt 0) then 1 else 0, i))
      val () = ArraySort.sort (fn ((s1, _, i1), (s2, _, i2)) =>
        case Real.compare (s2, s1) of EQUAL => Int.compare (i1, i2) | ord => ord) pairs
      val totalPos =
        let
          fun cnt (i, c) = if i >= m then c else cnt (i + 1, c + #2 (Array.sub (pairs, i)))
        in
          cnt (0, 0)
        end
    in
      if totalPos = 0 then 0.0
      else
        let
          val denom = Real.fromInt (Int.min (k, totalPos))
          fun lp (r, hits, acc) =
            if r >= kk then acc / denom
            else
              let
                val relR = #2 (Array.sub (pairs, r))
                val hits' = hits + relR
                val acc' =
                  if relR = 1 then acc + Real.fromInt hits' / Real.fromInt (r + 1)
                  else acc
              in
                lp (r + 1, hits', acc')
              end
        in
          lp (0, 0, 0.0)
        end
    end

  fun averagePrecisionAtK {k, yTrue, yScore} : real =
    let
      val () =
        if k < 1 then MlError.fail (MlError.InvalidConfig, "k must be >= 1") else ()
    in
      case (Tensor.shape yTrue, Tensor.shape yScore) of
        ([m1], [m2]) =>
          let
            val yt = check1dI64 ("yTrue", yTrue)
            val ys = check1dF64 ("yScore", yScore)
            val () = if m1 <> m2 then MlError.fail (MlError.ShapeMismatch, "length mismatch") else ()
          in
            singleApAtK (k, yt, Vector.tabulate (m1, fn i => RealVector.sub (ys, i)))
          end
      | ([q1, m1], [q2, m2]) =>
          let
            val () =
              if q1 <= 0 orelse m1 <= 0 then MlError.fail (MlError.EmptyData, "empty input")
              else if q1 <> q2 orelse m1 <> m2 then MlError.fail (MlError.ShapeMismatch, "shape mismatch")
              else ()
            val ytv = Tensor.toVector yTrue
            val (_, _, ysv) = check2dF64 ("yScore", yScore)
            fun lp (q, acc) =
              if q >= q1 then acc / Real.fromInt q1
              else
                let
                  val b = q * m1
                  val v1 = Vector.tabulate (m1, fn j => Vector.sub (ytv, b + j))
                  val v2 = Vector.tabulate (m1, fn j => RealVector.sub (ysv, b + j))
                in
                  lp (q + 1, acc + singleApAtK (k, v1, v2))
                end
          in
            lp (0, 0.0)
          end
      | _ =>
          MlError.fail (MlError.ShapeMismatch, "yTrue and yScore must both be 1-D or 2-D")
    end

  fun singleMrr (rel : Int64.int vector, scores : real vector) : real =
    let
      val m = Vector.length rel
      val pairs = Array.tabulate (m, fn i =>
        (Vector.sub (scores, i), if Int64.> (Vector.sub (rel, i), Int64.fromInt 0) then 1 else 0, i))
      val () = ArraySort.sort (fn ((s1, _, i1), (s2, _, i2)) =>
        case Real.compare (s2, s1) of EQUAL => Int.compare (i1, i2) | ord => ord) pairs
      fun findFirst r =
        if r >= m then 0.0
        else if #2 (Array.sub (pairs, r)) = 1 then 1.0 / Real.fromInt (r + 1)
        else findFirst (r + 1)
    in
      findFirst 0
    end

  fun mrrScore {yTrue, yScore} : real =
    case (Tensor.shape yTrue, Tensor.shape yScore) of
      ([m1], [m2]) =>
        let
          val yt = check1dI64 ("yTrue", yTrue)
          val ys = check1dF64 ("yScore", yScore)
          val () = if m1 <> m2 then MlError.fail (MlError.ShapeMismatch, "length mismatch") else ()
        in
          singleMrr (yt, Vector.tabulate (m1, fn i => RealVector.sub (ys, i)))
        end
    | ([q1, m1], [q2, m2]) =>
        let
          val () =
            if q1 <= 0 orelse m1 <= 0 then MlError.fail (MlError.EmptyData, "empty input")
            else if q1 <> q2 orelse m1 <> m2 then MlError.fail (MlError.ShapeMismatch, "shape mismatch")
            else ()
          val ytv = Tensor.toVector yTrue
          val (_, _, ysv) = check2dF64 ("yScore", yScore)
          fun lp (q, acc) =
            if q >= q1 then acc / Real.fromInt q1
            else
              let
                val b = q * m1
                val v1 = Vector.tabulate (m1, fn j => Vector.sub (ytv, b + j))
                val v2 = Vector.tabulate (m1, fn j => RealVector.sub (ysv, b + j))
              in
                lp (q + 1, acc + singleMrr (v1, v2))
              end
        in
          lp (0, 0.0)
        end
    | _ =>
        MlError.fail (MlError.ShapeMismatch, "yTrue and yScore must both be 1-D or 2-D")

  fun binCalibration (nBins : int, strategy : string, yTrue : Tensor.i64, yProb : Tensor.f64) =
    let
      val () =
        if nBins <= 0 then MlError.fail (MlError.InvalidConfig, "nBins must be positive")
        else if nBins > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nBins exceeds maxSamples")
        else if strategy <> "uniform" andalso strategy <> "quantile" then
          MlError.fail (MlError.InvalidConfig, "strategy must be \"uniform\" or \"quantile\"")
        else ()
      val yt = check1dI64 ("yTrue", yTrue)
      val pv = check1dF64 ("yProb", yProb)
      val n = Vector.length yt
      val () =
        if RealVector.length pv <> n then
          MlError.fail (MlError.ShapeMismatch, "yTrue and yProb length mismatch")
        else ()
      val yBin = Array.tabulate (n, fn i =>
        let val v = Vector.sub (yt, i)
        in
          if v = Int64.fromInt 0 then 0.0
          else if v = Int64.fromInt 1 then 1.0
          else MlError.fail (MlError.InvalidLabel, "calibration requires binary labels in {0, 1}")
        end)
      val () =
        let
          fun chk i =
            if i >= n then ()
            else
              let val p = RealVector.sub (pv, i)
              in
                if p < 0.0 orelse p > 1.0 then
                  MlError.fail (MlError.InvalidInput, "yProb must be in [0, 1]")
                else chk (i + 1)
              end
        in
          chk 0
        end
      val sumY = RealArray.array (nBins, 0.0)
      val sumP = RealArray.array (nBins, 0.0)
      val cnts = Array.array (nBins, 0)
      val () =
        if strategy = "uniform" then
          let
            fun lp i =
              if i >= n then ()
              else
                let
                  val p = RealVector.sub (pv, i)
                  val b = Int.min (nBins - 1, Int.max (0, Real.floor (p * Real.fromInt nBins)))
                in
                  RealArray.update (sumY, b, RealArray.sub (sumY, b) + Array.sub (yBin, i));
                  RealArray.update (sumP, b, RealArray.sub (sumP, b) + p);
                  Array.update (cnts, b, Array.sub (cnts, b) + 1);
                  lp (i + 1)
                end
          in
            lp 0
          end
        else
          let
            val pVec = Vector.tabulate (n, fn i => RealVector.sub (pv, i))
            val qs = Vector.tabulate (nBins + 1, fn b => Real.fromInt b / Real.fromInt nBins)
            val edges = Stats.quantiles Stats.R7 (pVec, qs)
            fun findBin p =
              let
                fun lp b =
                  if b >= nBins - 1 then nBins - 1
                  else if p <= Vector.sub (edges, b + 1) then b
                  else lp (b + 1)
              in
                lp 0
              end
            fun lp i =
              if i >= n then ()
              else
                let
                  val p = RealVector.sub (pv, i)
                  val b = findBin p
                in
                  RealArray.update (sumY, b, RealArray.sub (sumY, b) + Array.sub (yBin, i));
                  RealArray.update (sumP, b, RealArray.sub (sumP, b) + p);
                  Array.update (cnts, b, Array.sub (cnts, b) + 1);
                  lp (i + 1)
                end
          in
            lp 0
          end
      fun collect (b, ptRev, ppRev, cRev) =
        if b >= nBins then (n, List.rev ptRev, List.rev ppRev, List.rev cRev)
        else
          let val c = Array.sub (cnts, b)
          in
            if c = 0 then collect (b + 1, ptRev, ppRev, cRev)
            else
              let val dc = Real.fromInt c
              in
                collect (b + 1,
                  (RealArray.sub (sumY, b) / dc) :: ptRev,
                  (RealArray.sub (sumP, b) / dc) :: ppRev,
                  Int64.fromInt c :: cRev)
              end
          end
    in
      collect (0, [], [], [])
    end

  fun calibrationCurve {nBins, strategy, yTrue, yProb} =
    let
      val (_, pt, pp, cnts) = binCalibration (nBins, strategy, yTrue, yProb)
      val m = List.length cnts
    in
      {
        probTrue = Tensor.fromList TensorDtype.f64 ([m], pt),
        probPred = Tensor.fromList TensorDtype.f64 ([m], pp),
        counts = Tensor.fromList TensorDtype.i64 ([m], cnts)
      }
    end

  fun expectedCalibrationError {nBins, yTrue, yProb} : real =
    let
      val (n, pt, pp, cnts) = binCalibration (nBins, "uniform", yTrue, yProb)
      val dn = Real.fromInt n
      fun lp ([], [], [], acc) = acc
        | lp (t :: ts, p :: ps, c :: cs, acc) =
            lp (ts, ps, cs, acc + (Real.fromLargeInt (Int64.toLarge c) / dn) * Real.abs (t - p))
        | lp (_, _, _, acc) = acc
    in
      lp (pt, pp, cnts, 0.0)
    end

  fun maxCalibrationError {nBins, yTrue, yProb} : real =
    let
      val (_, pt, pp, _) = binCalibration (nBins, "uniform", yTrue, yProb)
      fun lp ([], [], mx) = mx
        | lp (t :: ts, p :: ps, mx) = lp (ts, ps, Real.max (mx, Real.abs (t - p)))
        | lp (_, _, mx) = mx
    in
      lp (pt, pp, 0.0)
    end

  (* ---- Composable CV / HPO Scorers ---- *)

  val accuracyScorer : class_scorer = {
    name = "accuracy",
    needsProba = false,
    score = fn {yTrue, yPred, yProba = _} =>
      accuracy {yTrue = yTrue, yPred = yPred, sampleWeight = NONE}
  }

  val balancedAccuracyScorer : class_scorer = {
    name = "balanced_accuracy",
    needsProba = false,
    score = fn {yTrue, yPred, yProba = _} =>
      balancedAccuracy {yTrue = yTrue, yPred = yPred, sampleWeight = NONE}
  }

  val f1MacroScorer : class_scorer = {
    name = "f1_macro",
    needsProba = false,
    score = fn {yTrue, yPred, yProba = _} =>
      f1 {average = AvgMacro, yTrue = yTrue, yPred = yPred}
  }

  val rocAucScorer : class_scorer = {
    name = "roc_auc",
    needsProba = true,
    score = fn {yTrue, yPred = _, yProba} =>
      case yProba of
        NONE => MlError.fail (MlError.InvalidInput, "rocAucScorer requires yProba")
      | SOME yp =>
          (case Tensor.shape yp of
             [_] => rocAuc {yTrue = yTrue, yScore = yp}
           | [_, 2] =>
               rocAuc {
                 yTrue = yTrue,
                 yScore = Tensor.slice (yp, [Tensor.All, Tensor.Idx 1])
               }
           | [_, _] =>
               rocAucMulticlass {multiClass = RocOvr, average = AvgMacro, yTrue = yTrue, yProba = yp}
           | s =>
               MlError.fail (MlError.ShapeMismatch,
                 "yProba must be 1-D or 2-D, got rank " ^ Int.toString (List.length s)))
  }

  val negLogLossScorer : class_scorer = {
    name = "neg_log_loss",
    needsProba = true,
    score = fn {yTrue, yPred = _, yProba} =>
      case yProba of
        NONE => MlError.fail (MlError.InvalidInput, "negLogLossScorer requires yProba")
      | SOME yp => ~ (logLoss {eps = 1.0e~15, yTrue = yTrue, yProba = yp})
  }

  val r2Scorer : reg_scorer = {
    name = "r2",
    score = fn {yTrue, yPred} => r2 {yTrue = yTrue, yPred = yPred, sampleWeight = NONE}
  }

  val negMseScorer : reg_scorer = {
    name = "neg_mse",
    score = fn {yTrue, yPred} => ~ (mse {yTrue = yTrue, yPred = yPred, sampleWeight = NONE})
  }

  val negRmseScorer : reg_scorer = {
    name = "neg_rmse",
    score = fn {yTrue, yPred} => ~ (rmse {yTrue = yTrue, yPred = yPred, sampleWeight = NONE})
  }

  val negMaeScorer : reg_scorer = {
    name = "neg_mae",
    score = fn {yTrue, yPred} => ~ (mae {yTrue = yTrue, yPred = yPred, sampleWeight = NONE})
  }
end
