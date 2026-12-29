(* First-class open value-level estimator and transformer composition: pipelines,
   feature unions, column transformers, target transforms, multiclass/multioutput
   wrappers, voting, stacking, and bagging.

   Implements: ML_PIPE *)
structure MlPipe :> ML_PIPE =
struct
  type fitted_transformer = {
    name : string,
    transform : Tensor.f64 -> Tensor.f64,
    inverseTransform : (Tensor.f64 -> Tensor.f64) option
  }

  type transformer_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.i64 option * Tensor.f64 option -> fitted_transformer
  }

  type fitted_classifier = {
    name : string,
    classes : Tensor.i64,
    predict : Tensor.f64 -> Tensor.i64,
    predictProba : (Tensor.f64 -> Tensor.f64) option,
    decisionFunction : (Tensor.f64 -> Tensor.f64) option
  }

  type classifier_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.i64 * Tensor.f64 option -> fitted_classifier
  }

  type fitted_regressor = {
    name : string,
    predict : Tensor.f64 -> Tensor.f64
  }

  type regressor_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.f64 * Tensor.f64 option -> fitted_regressor
  }

  type fitted_clusterer = {
    name : string,
    labels : Tensor.i64,
    predict : (Tensor.f64 -> Tensor.i64) option
  }

  type clusterer_spec = {
    name : string,
    fit : Tensor.f64 -> fitted_clusterer
  }

  type fitted_anomaly = {
    name : string,
    decisionFunction : Tensor.f64 -> Tensor.f64,
    predict : Tensor.f64 -> Tensor.i64
  }

  type anomaly_spec = {
    name : string,
    fit : Tensor.f64 -> fitted_anomaly
  }

  datatype voting_mode = HardVote | SoftVote

  (* ---- Internal Helpers ---- *)

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int option =
    let
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            case Int64.compare (x, Vector.sub (v, mid)) of
              EQUAL => SOME mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length v - 1)
    end

  fun fitTransformList (stages : transformer_spec list, x : Tensor.f64,
                        yOpt : Tensor.i64 option, wOpt : Tensor.f64 option)
      : fitted_transformer list * Tensor.f64 =
    let
      fun lp ([], curX, accRev) = (List.rev accRev, curX)
        | lp (s :: ss, curX, accRev) =
            let
              val ft = #fit s (curX, yOpt, wOpt)
              val nextX = #transform ft curX
            in
              lp (ss, nextX, ft :: accRev)
            end
    in
      lp (stages, x, [])
    end

  fun applyTransforms (fitted : fitted_transformer list) (x : Tensor.f64) : Tensor.f64 =
    List.foldl (fn (ft, cur) => #transform ft cur) x fitted

  fun joinedName (prefix : string, names : string list) : string =
    case names of
      [] => prefix
    | _ => prefix ^ "(" ^ String.concatWith "," names ^ ")"

  fun selectCols (x : Tensor.f64, cols : int list) : Tensor.f64 =
    let
      val (n, p) =
        case Tensor.shape x of
          [r, c] => (r, c)
        | s => MlError.fail (MlError.ShapeMismatch,
                 "expected 2-D matrix, got rank " ^ Int.toString (List.length s))
      val () =
        List.app (fn c =>
          if c < 0 orelse c >= p then
            MlError.fail (MlError.InvalidInput,
              "column index " ^ Int.toString c ^ " out of [0, " ^ Int.toString p ^ ")")
          else ()) cols
      val k = List.length cols
      val () =
        if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt k), IntInf.fromInt 8),
                     #maxBytes MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded, "selected column matrix exceeds maxBytes")
        else ()
      val colVec = Vector.fromList cols
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val out = RealArray.array (n * k, 0.0)
      fun copyRow r =
        let
          val srcBase = r * p
          val dstBase = r * k
          fun lp j =
            if j >= k then ()
            else
              (RealArray.update (out, dstBase + j,
                 RealVector.sub (xv, srcBase + Vector.sub (colVec, j)));
               lp (j + 1))
        in
          lp 0
        end
      val () =
        let
          fun lp r = if r >= n then () else (copyRow r; lp (r + 1))
        in
          lp 0
        end
    in
      Tensor.fromRealVector ([n, k], RealArray.vector out)
    end

  fun sigmoid (z : real) : real =
    if z >= 0.0 then 1.0 / (1.0 + Math.exp (~z))
    else
      let val ez = Math.exp z in ez / (1.0 + ez) end

  fun binaryPosScore (fc : fitted_classifier, x : Tensor.f64, n : int) : real vector * bool =
    let
      val cv = Tensor.toVector (#classes fc)
      val posCol =
        let
          fun findIdx i =
            if i >= Vector.length cv then Vector.length cv - 1
            else if Vector.sub (cv, i) = Int64.fromInt 1 then i
            else findIdx (i + 1)
        in
          findIdx 0
        end
    in
      case #predictProba fc of
        SOME pp =>
          let
            val pMat = Tensor.contiguous (pp x)
            val pv = Tensor.toRealVector pMat
          in
            case Tensor.shape pMat of
              [m] =>
                if m <> n then MlError.fail (MlError.ShapeMismatch, "predictProba length mismatch")
                else (Vector.tabulate (n, fn i => RealVector.sub (pv, i)), true)
            | [m, k] =>
                if m <> n then MlError.fail (MlError.ShapeMismatch, "predictProba row mismatch")
                else (Vector.tabulate (n, fn i => RealVector.sub (pv, i * k + posCol)), true)
            | _ => MlError.fail (MlError.ShapeMismatch, "invalid predictProba shape")
          end
      | NONE =>
          (case #decisionFunction fc of
             SOME df =>
               let
                 val dMat = Tensor.contiguous (df x)
                 val dv = Tensor.toRealVector dMat
               in
                 case Tensor.shape dMat of
                   [m] =>
                     if m <> n then MlError.fail (MlError.ShapeMismatch, "decisionFunction length mismatch")
                     else (Vector.tabulate (n, fn i => RealVector.sub (dv, i)), false)
                 | [m, k] =>
                     if m <> n then MlError.fail (MlError.ShapeMismatch, "decisionFunction row mismatch")
                     else (Vector.tabulate (n, fn i => RealVector.sub (dv, i * k + posCol)), false)
                 | _ => MlError.fail (MlError.ShapeMismatch, "invalid decisionFunction shape")
               end
           | NONE =>
               let
                 val preds = Tensor.toVector (#predict fc x)
               in
                 (Vector.tabulate (n, fn i =>
                    if Vector.sub (preds, i) = Int64.fromInt 1 then 1.0 else 0.0), true)
               end)
    end

  fun concatBlocksHoriz (blocks : Tensor.f64 list) : Tensor.f64 =
    case blocks of
      [] => MlError.fail (MlError.EmptyData, "cannot concatenate zero feature blocks")
    | b0 :: rest =>
        let
          val (n0, c0) =
            case Tensor.shape b0 of
              [r, c] => (r, c)
            | s => MlError.fail (MlError.ShapeMismatch,
                     "transformer output must be 2-D, got rank " ^ Int.toString (List.length s))
          fun checkRest ([], totCols) = totCols
            | checkRest (b :: bs, totCols) =
                (case Tensor.shape b of
                   [r, c] =>
                     if r <> n0 then
                       MlError.fail (MlError.ShapeMismatch,
                         "transformer output row count " ^ Int.toString r ^
                         " does not match " ^ Int.toString n0)
                     else
                       checkRest (bs, IntInf.+ (totCols, IntInf.fromInt c))
                 | s =>
                     MlError.fail (MlError.ShapeMismatch,
                       "transformer output must be 2-D, got rank " ^ Int.toString (List.length s)))
          val totColsInf = checkRest (rest, IntInf.fromInt c0)
          val lim = MlError.defaultLimits
          val () =
            if IntInf.> (totColsInf, IntInf.fromInt (#maxFeatures lim)) then
              MlError.fail (MlError.LimitExceeded, "concatenated feature count exceeds maxFeatures")
            else if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt n0, totColsInf), IntInf.fromInt 8),
                              #maxBytes lim) then
              MlError.fail (MlError.LimitExceeded, "concatenated feature matrix exceeds maxBytes")
            else ()
        in
          Tensor.concat {axis = 1} blocks
        end

  fun normalizeWeights (nEst : int, wOpt : real list option) : real vector =
    case wOpt of
      NONE => Vector.tabulate (nEst, fn _ => 1.0)
    | SOME ws =>
        if List.length ws <> nEst then
          MlError.fail (MlError.InvalidConfig,
            "weights length does not match estimators length")
        else
          let
            val maxW = List.foldl (fn (w, mx) =>
              if not (Real.isFinite w) orelse w < 0.0 then
                MlError.fail (MlError.InvalidConfig, "weights must be finite and non-negative")
              else
                Real.max (mx, w)) 0.0 ws
          in
            if maxW <= 0.0 then
              MlError.fail (MlError.InvalidConfig, "weights must have positive sum")
            else
              let
                val scaled = List.map (fn w => w / maxW) ws
              in
                Vector.fromList scaled
              end
          end

  (* ---- Pipelines, Unions, Column & Target Transforms ---- *)

  fun pipelineTransformer (stages : transformer_spec list) : transformer_spec =
    {
      name = joinedName ("Pipeline", List.map #name stages),
      fit = fn (x, yOpt, wOpt) =>
        let
          val (fitted, _) = fitTransformList (stages, x, yOpt, wOpt)
          val invOpt =
            let
              fun collect ([], acc) = SOME (List.rev acc)
                | collect (ft :: fts, acc) =
                    case #inverseTransform ft of
                      NONE => NONE
                    | SOME inv => collect (fts, inv :: acc)
            in
              case collect (fitted, []) of
                NONE => NONE
              | SOME invs =>
                  let val revInvs = List.rev invs
                  in SOME (fn z => List.foldl (fn (inv, cur) => inv cur) z revInvs) end
            end
        in
          {
            name = joinedName ("Pipeline", List.map #name stages),
            transform = applyTransforms fitted,
            inverseTransform = invOpt
          }
        end
    }

  fun pipelineClassifier (stages : transformer_spec list, clf : classifier_spec) : classifier_spec =
    let
      val nm = joinedName ("Pipeline", List.map #name stages @ [#name clf])
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (fittedStages, xLast) = fitTransformList (stages, x, SOME y, NONE)
            val fc = #fit clf (xLast, y, wOpt)
            val tx = applyTransforms fittedStages
          in
            {
              name = nm,
              classes = #classes fc,
              predict = fn xIn => #predict fc (tx xIn),
              predictProba = Option.map (fn pp => fn xIn => pp (tx xIn)) (#predictProba fc),
              decisionFunction = Option.map (fn df => fn xIn => df (tx xIn)) (#decisionFunction fc)
            }
          end
      }
    end

  fun pipelineRegressor (stages : transformer_spec list, reg : regressor_spec) : regressor_spec =
    let
      val nm = joinedName ("Pipeline", List.map #name stages @ [#name reg])
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (fittedStages, xLast) = fitTransformList (stages, x, NONE, SOME y)
            val fr = #fit reg (xLast, y, wOpt)
            val tx = applyTransforms fittedStages
          in
            {
              name = nm,
              predict = fn xIn => #predict fr (tx xIn)
            }
          end
      }
    end

  fun pipelineClusterer (stages : transformer_spec list, clu : clusterer_spec) : clusterer_spec =
    let
      val nm = joinedName ("Pipeline", List.map #name stages @ [#name clu])
    in
      {
        name = nm,
        fit = fn x =>
          let
            val (fittedStages, xLast) = fitTransformList (stages, x, NONE, NONE)
            val fcl = #fit clu xLast
            val tx = applyTransforms fittedStages
          in
            {
              name = nm,
              labels = #labels fcl,
              predict = Option.map (fn pred => fn xIn => pred (tx xIn)) (#predict fcl)
            }
          end
      }
    end

  fun featureUnion (transformers : transformer_spec list) : transformer_spec =
    let
      val () =
        if List.null transformers then
          MlError.fail (MlError.InvalidConfig, "featureUnion requires at least one transformer")
        else
          ()
      val nm = joinedName ("FeatureUnion", List.map #name transformers)
    in
      {
        name = nm,
        fit = fn (x, yOpt, wOpt) =>
          let
            val fitted = List.map (fn t => #fit t (x, yOpt, wOpt)) transformers
          in
            {
              name = nm,
              transform = fn xIn =>
                concatBlocksHoriz (List.map (fn ft => #transform ft xIn) fitted),
              inverseTransform = NONE
            }
          end
      }
    end

  fun columnTransformer {transformers, remainder} : transformer_spec =
    let
      val () =
        if remainder <> "drop" andalso remainder <> "passthrough" then
          MlError.fail (MlError.InvalidConfig,
            "remainder must be \"drop\" or \"passthrough\"")
        else if List.null transformers andalso remainder = "drop" then
          MlError.fail (MlError.InvalidConfig,
            "columnTransformer has no transformers and remainder=\"drop\"")
        else
          let
            val _ = List.foldl (fn ((tName, cols, _), seen) =>
              if StringSet.member (seen, tName) then
                MlError.fail (MlError.InvalidConfig,
                  "columnTransformer has duplicate transformer name \"" ^ tName ^ "\"")
              else if List.null cols then
                MlError.fail (MlError.InvalidConfig,
                  "columnTransformer \"" ^ tName ^ "\" has empty column list")
              else
                StringSet.add (seen, tName)) StringSet.empty transformers
          in
            ()
          end
      val nm = joinedName ("ColumnTransformer", List.map #1 transformers)
    in
      {
        name = nm,
        fit = fn (x, yOpt, wOpt) =>
          let
            val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
            val _ = n
            val used = Array.array (p, false)
            val fittedBlocks = List.map (fn (tName, cols, spec) =>
              let
                val () = List.app (fn c =>
                  if c < 0 orelse c >= p then
                    MlError.fail (MlError.InvalidInput,
                      "column index " ^ Int.toString c ^ " out of [0, " ^ Int.toString p ^ ")")
                  else Array.update (used, c, true)) cols
                val xSub = selectCols (x, cols)
                val ft = #fit spec (xSub, yOpt, wOpt)
              in
                (tName, cols, ft)
              end) transformers
            val remCols =
              if remainder = "passthrough" then
                let
                  fun collect (c, acc) =
                    if c >= p then List.rev acc
                    else if Array.sub (used, c) then collect (c + 1, acc)
                    else collect (c + 1, c :: acc)
                in
                  collect (0, [])
                end
              else
                []
            val () =
              if List.null fittedBlocks andalso List.null remCols then
                MlError.fail (MlError.EmptyData, "columnTransformer selected zero columns")
              else ()
            fun transformFn xIn =
              let
                val (_, pIn) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val () =
                  if pIn <> p then
                    MlError.fail (MlError.ShapeMismatch,
                      "expected " ^ Int.toString p ^ " features, got " ^ Int.toString pIn)
                  else ()
                val blocks = List.map (fn (_, cols, ft) =>
                  #transform ft (selectCols (xIn, cols))) fittedBlocks
                val allBlocks =
                  if List.null remCols then blocks
                  else blocks @ [selectCols (xIn, remCols)]
              in
                concatBlocksHoriz allBlocks
              end
          in
            {
              name = nm,
              transform = transformFn,
              inverseTransform = NONE
            }
          end
      }
    end

  fun transformedTargetRegressor {regressor, func, inverseFunc} : regressor_spec =
    let
      val nm = "TransformedTargetRegressor(" ^ #name regressor ^ ")"
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val n =
              case Tensor.shape x of
                [r, _] => r
              | _ => MlError.fail (MlError.ShapeMismatch, "expected 2-D x")
            val () = MlMatrix.validateTarget1d (n, y)
            val yTrans = func y
            val () = MlMatrix.validateTarget1d (n, yTrans)
            val fr = #fit regressor (x, yTrans, wOpt)
          in
            {
              name = nm,
              predict = fn xIn => inverseFunc (#predict fr xIn)
            }
          end
      }
    end

  (* ---- Multi-Class, Multi-Output & Ensemble Meta-Estimators ---- *)

  fun oneVsRestClassifier (est : classifier_spec) : classifier_spec =
    let
      val nm = "OneVsRest(" ^ #name est ^ ")"
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
            val {classes, ...} = MlMatrix.validateLabels (n, y)
            val k = Tensor.size classes
            val cv = Tensor.toVector classes
            val yv = Tensor.toVector y
          in
            if k = 1 then
              let
                val onlyClass = Vector.sub (cv, 0)
              in
                {
                  name = nm,
                  classes = classes,
                  predict = fn xIn =>
                    let val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                    in Tensor.full TensorDtype.i64 ([m], onlyClass) end,
                  predictProba = SOME (fn xIn =>
                    let val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                    in Tensor.ones TensorDtype.f64 [m, 1] end),
                  decisionFunction = SOME (fn xIn =>
                    let val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                    in Tensor.ones TensorDtype.f64 [m, 1] end)
                }
              end
            else
              let
                val fittedEsts = Vector.tabulate (k, fn c =>
                  let
                    val cVal = Vector.sub (cv, c)
                    val yBin = Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
                      if Vector.sub (yv, i) = cVal then Int64.fromInt 1 else Int64.fromInt 0))
                  in
                    #fit est (x, yBin, wOpt)
                  end)
                fun scoreMat xIn =
                  let
                    val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                    val cols = Vector.tabulate (k, fn c =>
                      binaryPosScore (Vector.sub (fittedEsts, c), xIn, m))
                    val raw = RealArray.array (m * k, 0.0)
                    val prob = RealArray.array (m * k, 0.0)
                    val () =
                      let
                        fun lpRow i =
                          if i >= m then ()
                          else
                            let
                              val base = i * k
                              fun fill (c, pSum) =
                                if c >= k then pSum
                                else
                                  let
                                    val (sVec, isP) = Vector.sub (cols, c)
                                    val s = Vector.sub (sVec, i)
                                    val p = if isP then Real.max (0.0, s) else sigmoid s
                                  in
                                    RealArray.update (raw, base + c, s);
                                    RealArray.update (prob, base + c, p);
                                    fill (c + 1, pSum + p)
                                  end
                              val pSum = fill (0, 0.0)
                              fun norm c =
                                if c >= k then ()
                                else
                                  (RealArray.update (prob, base + c,
                                     if pSum <= 0.0 then 1.0 / Real.fromInt k
                                     else RealArray.sub (prob, base + c) / pSum);
                                   norm (c + 1))
                            in
                              norm 0;
                              lpRow (i + 1)
                            end
                      in
                        lpRow 0
                      end
                  in
                    (m, raw, prob)
                  end
              in
                {
                  name = nm,
                  classes = classes,
                  predict = fn xIn =>
                    let
                      val (m, raw, _) = scoreMat xIn
                      val out = Vector.tabulate (m, fn i =>
                        let
                          val base = i * k
                          fun best (c, bc, bv) =
                            if c >= k then Vector.sub (cv, bc)
                            else
                              let val v = RealArray.sub (raw, base + c)
                              in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
                        in
                          best (1, 0, RealArray.sub (raw, base))
                        end)
                    in
                      Tensor.fromVector TensorDtype.i64 ([m], out)
                    end,
                  predictProba = SOME (fn xIn =>
                    let val (m, _, prob) = scoreMat xIn
                    in Tensor.fromRealVector ([m, k], RealArray.vector prob) end),
                  decisionFunction = SOME (fn xIn =>
                    let val (m, raw, _) = scoreMat xIn
                    in Tensor.fromRealVector ([m, k], RealArray.vector raw) end)
                }
              end
          end
      }
    end

  fun oneVsOneClassifier (est : classifier_spec) : classifier_spec =
    let
      val nm = "OneVsOne(" ^ #name est ^ ")"
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
            val {classes, ...} = MlMatrix.validateLabels (n, y)
            val k = Tensor.size classes
            val () =
              if k < 2 then
                MlError.fail (MlError.InvalidLabel, "oneVsOneClassifier requires >= 2 classes")
              else
                let
                  val nPairs = IntInf.div (IntInf.* (IntInf.fromInt k, IntInf.fromInt (k - 1)), IntInf.fromInt 2)
                in
                  if IntInf.> (nPairs, IntInf.fromInt (#maxTrees MlError.defaultLimits)) then
                    MlError.fail (MlError.LimitExceeded, "oneVsOneClassifier pair count exceeds maxTrees")
                  else ()
                end
            val cv = Tensor.toVector classes
            val yv = Tensor.toVector y
            val pairsRev = ref ([] : (int * int * fitted_classifier) list)
            val () =
              let
                fun loopI i =
                  if i >= k then ()
                  else
                    let
                      val ci = Vector.sub (cv, i)
                      fun loopJ j =
                        if j >= k then ()
                        else
                          let
                            val cj = Vector.sub (cv, j)
                            val idxsRev = ref ([] : int list)
                            val yBinRev = ref ([] : Int64.int list)
                            val () =
                              let
                                fun scan r =
                                  if r >= n then ()
                                  else
                                    let val yr = Vector.sub (yv, r)
                                    in
                                      if yr = ci then
                                        (idxsRev := r :: !idxsRev;
                                         yBinRev := Int64.fromInt 1 :: !yBinRev)
                                      else if yr = cj then
                                        (idxsRev := r :: !idxsRev;
                                         yBinRev := Int64.fromInt 0 :: !yBinRev)
                                      else ();
                                      scan (r + 1)
                                    end
                              in
                                scan 0
                              end
                            val idxT = Tensor.fromList TensorDtype.i64
                              ([List.length (!idxsRev)], List.map Int64.fromInt (List.rev (!idxsRev)))
                            val xSub = MlMatrix.takeRows (x, idxT)
                            val ySub = Tensor.fromList TensorDtype.i64
                              ([List.length (!yBinRev)], List.rev (!yBinRev))
                            val wSubOpt = Option.map (fn w => MlMatrix.takeTargets (w, idxT)) wOpt
                            val fc = #fit est (xSub, ySub, wSubOpt)
                          in
                            pairsRev := (i, j, fc) :: !pairsRev;
                            loopJ (j + 1)
                          end
                    in
                      loopJ (i + 1);
                      loopI (i + 1)
                    end
              in
                loopI 0
              end
            val pairs = List.rev (!pairsRev)
            fun evalPairs xIn =
              let
                val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val votes = RealArray.array (m * k, 0.0)
                val confs = RealArray.array (m * k, 0.0)
                val () =
                  List.app (fn (ci, cj, fc) =>
                    let
                      val preds = Tensor.toVector (#predict fc xIn)
                      val (scores, isP) = binaryPosScore (fc, xIn, m)
                      fun lp r =
                        if r >= m then ()
                        else
                          let
                            val p = Vector.sub (preds, r)
                            val rawS = Vector.sub (scores, r)
                            val conf = if isP then rawS - 0.5 else rawS
                            val base = r * k
                          in
                            if p = Int64.fromInt 1 then
                              RealArray.update (votes, base + ci, RealArray.sub (votes, base + ci) + 1.0)
                            else
                              RealArray.update (votes, base + cj, RealArray.sub (votes, base + cj) + 1.0);
                            RealArray.update (confs, base + ci, RealArray.sub (confs, base + ci) + conf);
                            RealArray.update (confs, base + cj, RealArray.sub (confs, base + cj) - conf);
                            lp (r + 1)
                          end
                    in
                      lp 0
                    end) pairs
                val combined = RealArray.tabulate (m * k, fn idx =>
                  let
                    val v = RealArray.sub (votes, idx)
                    val c = RealArray.sub (confs, idx)
                  in
                    v + c / (3.0 * (Real.abs c + 1.0))
                  end)
              in
                (m, combined)
              end
          in
            {
              name = nm,
              classes = classes,
              predict = fn xIn =>
                let
                  val (m, scores) = evalPairs xIn
                  val out = Vector.tabulate (m, fn r =>
                    let
                      val base = r * k
                      fun best (c, bc, bv) =
                        if c >= k then Vector.sub (cv, bc)
                        else
                          let val v = RealArray.sub (scores, base + c)
                          in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
                    in
                      best (1, 0, RealArray.sub (scores, base))
                    end)
                in
                  Tensor.fromVector TensorDtype.i64 ([m], out)
                end,
              predictProba = NONE,
              decisionFunction = SOME (fn xIn =>
                let val (m, scores) = evalPairs xIn
                in Tensor.fromRealVector ([m, k], RealArray.vector scores) end)
            }
          end
      }
    end

  fun outputCodeClassifier {estimator, codeSize, seed} : classifier_spec =
    let
      val () =
        if not (Real.isFinite codeSize) orelse codeSize <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "codeSize must be finite and positive")
        else ()
      val nm = "OutputCode(" ^ #name estimator ^ ")"
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
            val {classes, ...} = MlMatrix.validateLabels (n, y)
            val k = Tensor.size classes
            val () =
              if k < 2 then
                MlError.fail (MlError.InvalidLabel, "outputCodeClassifier requires >= 2 classes")
              else ()
            val cv = Tensor.toVector classes
            val yv = Tensor.toVector y
            val maxBits = #maxFeatures MlError.defaultLimits
            val rawBits = codeSize * Real.fromInt k
            val () =
              if not (Real.isFinite rawBits) orelse rawBits > Real.fromInt maxBits then
                MlError.fail (MlError.LimitExceeded, "outputCodeClassifier code size exceeds maxFeatures")
              else ()
            val nBits = Int.max (1, Real.round rawBits)
            val g0 = Random.fromSeed seed
            val codeBook = RealArray.array (k * nBits, 1.0)
            val _ =
              let
                fun fillCol (b, g) =
                  if b >= nBits then g
                  else
                    let
                      fun fillRow (c, posCnt, gCur) =
                        if c >= k then (posCnt, gCur)
                        else
                          let
                            val (bit, gNext) = Random.bool gCur
                            val v = if bit then 1.0 else ~1.0
                          in
                            RealArray.update (codeBook, c * nBits + b, v);
                            fillRow (c + 1, posCnt + (if bit then 1 else 0), gNext)
                          end
                      val (posCnt, g1) = fillRow (0, 0, g)
                      (* Ensure both +1 and -1 appear in every column *)
                      val g2 =
                        if posCnt = 0 orelse posCnt = k then
                          let
                            val (w, gNext) = Random.below (Word64.fromInt k) g1
                            val flipC = Word64.toInt w
                            val cur = RealArray.sub (codeBook, flipC * nBits + b)
                          in
                            RealArray.update (codeBook, flipC * nBits + b, ~cur);
                            gNext
                          end
                        else
                          g1
                    in
                      fillCol (b + 1, g2)
                    end
              in
                fillCol (0, g0)
              end
            val yIdx = Vector.tabulate (n, fn i => valOf (bsearchI64 (cv, Vector.sub (yv, i))))
            val ests = Vector.tabulate (nBits, fn b =>
              let
                val yBin = Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
                  if RealArray.sub (codeBook, Vector.sub (yIdx, i) * nBits + b) > 0.0 then
                    Int64.fromInt 1
                  else
                    Int64.fromInt 0))
              in
                #fit estimator (x, yBin, wOpt)
              end)
            fun negDists xIn =
              let
                val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val predBits = RealArray.array (m * nBits, 0.0)
                val () =
                  let
                    fun lpB b =
                      if b >= nBits then ()
                      else
                        let
                          val (sc, isP) = binaryPosScore (Vector.sub (ests, b), xIn, m)
                          fun lpR i =
                            if i >= m then ()
                            else
                              let
                                val s = Vector.sub (sc, i)
                                val mapped = if isP then 2.0 * s - 1.0 else 2.0 * sigmoid s - 1.0
                              in
                                RealArray.update (predBits, i * nBits + b, mapped);
                                lpR (i + 1)
                              end
                        in
                          lpR 0;
                          lpB (b + 1)
                        end
                  in
                    lpB 0
                  end
                val out = RealArray.array (m * k, 0.0)
                val () =
                  let
                    fun lpR i =
                      if i >= m then ()
                      else
                        let
                          val pBase = i * nBits
                          val oBase = i * k
                          fun lpC c =
                            if c >= k then ()
                            else
                              let
                                val cBase = c * nBits
                                fun distSq (b, acc) =
                                  if b >= nBits then Math.sqrt acc
                                  else
                                    let val d = RealArray.sub (predBits, pBase + b) -
                                                RealArray.sub (codeBook, cBase + b)
                                    in distSq (b + 1, acc + d * d) end
                              in
                                RealArray.update (out, oBase + c, ~ (distSq (0, 0.0)));
                                lpC (c + 1)
                              end
                        in
                          lpC 0;
                          lpR (i + 1)
                        end
                  in
                    lpR 0
                  end
              in
                (m, out)
              end
          in
            {
              name = nm,
              classes = classes,
              predict = fn xIn =>
                let
                  val (m, nd) = negDists xIn
                  val out = Vector.tabulate (m, fn i =>
                    let
                      val base = i * k
                      fun best (c, bc, bv) =
                        if c >= k then Vector.sub (cv, bc)
                        else
                          let val v = RealArray.sub (nd, base + c)
                          in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
                    in
                      best (1, 0, RealArray.sub (nd, base))
                    end)
                in
                  Tensor.fromVector TensorDtype.i64 ([m], out)
                end,
              predictProba = NONE,
              decisionFunction = SOME (fn xIn =>
                let val (m, nd) = negDists xIn
                in Tensor.fromRealVector ([m, k], RealArray.vector nd) end)
            }
          end
      }
    end

  fun multiOutputRegressor (est : regressor_spec) =
    {
      fit = fn (x : Tensor.f64, y : Tensor.f64) =>
        let
          val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
          val t = MlMatrix.validateTarget2d (n, y)
          val yv = Tensor.toRealVector (Tensor.contiguous y)
          val fitted = Vector.tabulate (t, fn col =>
            let
              val yCol = Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i =>
                RealVector.sub (yv, i * t + col)))
            in
              #fit est (x, yCol, NONE)
            end)
        in
          {
            predict = fn xIn =>
              let
                val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val out = RealArray.array (m * t, 0.0)
                val () =
                  let
                    fun lpCol col =
                      if col >= t then ()
                      else
                        let
                          val pred = Tensor.toRealVector (Tensor.contiguous (#predict (Vector.sub (fitted, col)) xIn))
                          fun lpRow r =
                            if r >= m then ()
                            else
                              (RealArray.update (out, r * t + col, RealVector.sub (pred, r));
                               lpRow (r + 1))
                        in
                          lpRow 0;
                          lpCol (col + 1)
                        end
                  in
                    lpCol 0
                  end
              in
                Tensor.fromRealVector ([m, t], RealArray.vector out)
              end
          }
        end
    }

  fun validateY2dI64 (n : int, y : Tensor.i64) : int * Int64.int vector =
    case Tensor.shape y of
      [m, t] =>
        if m <= 0 orelse t <= 0 then
          MlError.fail (MlError.EmptyData, "2-D target matrix is empty")
        else if m <> n then
          MlError.fail (MlError.ShapeMismatch, "y row count does not match x")
        else if t > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "target column count exceeds maxFeatures")
        else
          (t, Tensor.toVector y)
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          "expected 2-D target matrix, got rank " ^ Int.toString (List.length s))

  fun multiOutputClassifier (est : classifier_spec) =
    {
      fit = fn (x : Tensor.f64, y : Tensor.i64) =>
        let
          val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
          val (t, yv) = validateY2dI64 (n, y)
          val fitted = Vector.tabulate (t, fn col =>
            let
              val yCol = Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
                Vector.sub (yv, i * t + col)))
            in
              #fit est (x, yCol, NONE)
            end)
        in
          {
            predict = fn xIn =>
              let
                val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val out = Array.array (m * t, Int64.fromInt 0)
                val () =
                  let
                    fun lpCol col =
                      if col >= t then ()
                      else
                        let
                          val pred = Tensor.toVector (#predict (Vector.sub (fitted, col)) xIn)
                          fun lpRow r =
                            if r >= m then ()
                            else
                              (Array.update (out, r * t + col, Vector.sub (pred, r));
                               lpRow (r + 1))
                        in
                          lpRow 0;
                          lpCol (col + 1)
                        end
                  in
                    lpCol 0
                  end
              in
                Tensor.fromVector TensorDtype.i64 ([m, t], Array.vector out)
              end
          }
        end
    }

  fun classifierChain {estimator, order, seed} =
    let
      val _ = seed
    in
      {
        fit = fn (x : Tensor.f64, y : Tensor.i64) =>
          let
            val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
            val (t, yv) = validateY2dI64 (n, y)
            val ordVec =
              case order of
                NONE => Vector.tabulate (t, fn i => i)
              | SOME ord =>
                  if List.length ord <> t then
                    MlError.fail (MlError.InvalidConfig, "order length must match number of targets")
                  else
                    let
                      val seen = Array.array (t, false)
                      val () = List.app (fn c =>
                        if c < 0 orelse c >= t then
                          MlError.fail (MlError.InvalidConfig, "order index out of bounds")
                        else if Array.sub (seen, c) then
                          MlError.fail (MlError.InvalidConfig, "order contains duplicate target index")
                        else
                          Array.update (seen, c, true)) ord
                    in
                      Vector.fromList ord
                    end
            fun buildStep (s, xCur, accRev) =
              if s >= t then List.rev accRev
              else
                let
                  val colIdx = Vector.sub (ordVec, s)
                  val yColI64 = Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
                    Vector.sub (yv, i * t + colIdx)))
                  val fc = #fit estimator (xCur, yColI64, NONE)
                  val yColF64 = Tensor.fromRealVector ([n, 1], RealVector.tabulate (n, fn i =>
                    Real.fromLargeInt (Int64.toLarge (Vector.sub (yv, i * t + colIdx)))))
                  val xNext = Tensor.concat {axis = 1} [xCur, yColF64]
                in
                  buildStep (s + 1, xNext, (colIdx, fc) :: accRev)
                end
            val chain = buildStep (0, x, [])
          in
            {
              predict = fn xIn =>
                let
                  val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                  val out = Array.array (m * t, Int64.fromInt 0)
                  fun runStep ([], _) = ()
                    | runStep ((colIdx, fc) :: rest, xCur) =
                        let
                          val pred = #predict fc xCur
                          val pv = Tensor.toVector pred
                          val () =
                            let
                              fun lp r =
                                if r >= m then ()
                                else (Array.update (out, r * t + colIdx, Vector.sub (pv, r)); lp (r + 1))
                            in
                              lp 0
                            end
                          val predF64 = Tensor.fromRealVector ([m, 1], RealVector.tabulate (m, fn r =>
                            Real.fromLargeInt (Int64.toLarge (Vector.sub (pv, r)))))
                          val xNext = Tensor.concat {axis = 1} [xCur, predF64]
                        in
                          runStep (rest, xNext)
                        end
                  val () = runStep (chain, xIn)
                in
                  Tensor.fromVector TensorDtype.i64 ([m, t], Array.vector out)
                end
            }
          end
      }
    end

  fun votingClassifier {estimators, voting, weights} : classifier_spec =
    let
      val nEst = List.length estimators
      val () =
        if nEst = 0 then
          MlError.fail (MlError.InvalidConfig, "votingClassifier requires at least one estimator")
        else ()
      val wVec = normalizeWeights (nEst, weights)
      val nm = joinedName ("VotingClassifier", List.map #name estimators)
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
            val {classes, ...} = MlMatrix.validateLabels (n, y)
            val k = Tensor.size classes
            val cv = Tensor.toVector classes
            val fitted = Vector.fromList (List.map (fn est => #fit est (x, y, wOpt)) estimators)
            val () =
              case voting of
                SoftVote =>
                  Vector.app (fn fc =>
                    case #predictProba fc of
                      NONE => MlError.fail (MlError.UnsupportedOperation,
                                "SoftVote requires predictProba on all estimators (" ^ #name fc ^ ")")
                    | SOME _ => ()) fitted
              | HardVote => ()
            fun sumW () =
              let
                fun lp (e, s) = if e >= nEst then s else lp (e + 1, s + Vector.sub (wVec, e))
              in
                lp (0, 0.0)
              end
            val wTot = sumW ()
            fun softScores xIn =
              let
                val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val acc = RealArray.array (m * k, 0.0)
                val () =
                  let
                    fun lpE e =
                      if e >= nEst then ()
                      else
                        let
                          val fc = Vector.sub (fitted, e)
                          val pp = valOf (#predictProba fc)
                          val pMat = Tensor.contiguous (pp xIn)
                          val pv = Tensor.toRealVector pMat
                          val estCv = Tensor.toVector (#classes fc)
                          val estK = Vector.length estCv
                          val w = Vector.sub (wVec, e)
                          val colMap = Vector.tabulate (estK, fn ec =>
                            valOf (bsearchI64 (cv, Vector.sub (estCv, ec))))
                          val () =
                            case Tensor.shape pMat of
                              [mr] =>
                                if mr <> m orelse estK <> 2 then
                                  MlError.fail (MlError.ShapeMismatch, "predictProba shape mismatch")
                                else
                                  let
                                    val c0 = Vector.sub (colMap, 0)
                                    val c1 = Vector.sub (colMap, 1)
                                    fun lpR i =
                                      if i >= m then ()
                                      else
                                        let
                                          val p1 = RealVector.sub (pv, i)
                                          val aBase = i * k
                                        in
                                          RealArray.update (acc, aBase + c0, RealArray.sub (acc, aBase + c0) + w * (1.0 - p1));
                                          RealArray.update (acc, aBase + c1, RealArray.sub (acc, aBase + c1) + w * p1);
                                          lpR (i + 1)
                                        end
                                  in lpR 0 end
                            | [mr, mc] =>
                                if mr <> m orelse mc <> estK then
                                  MlError.fail (MlError.ShapeMismatch, "predictProba shape mismatch")
                                else
                                  let
                                    fun lpR i =
                                      if i >= m then ()
                                      else
                                        let
                                          val pBase = i * estK
                                          val aBase = i * k
                                          fun lpC ec =
                                            if ec >= estK then ()
                                            else
                                              let val gc = Vector.sub (colMap, ec)
                                              in
                                                RealArray.update (acc, aBase + gc,
                                                  RealArray.sub (acc, aBase + gc) + w * RealVector.sub (pv, pBase + ec));
                                                lpC (ec + 1)
                                              end
                                        in
                                          lpC 0;
                                          lpR (i + 1)
                                        end
                                  in lpR 0 end
                            | _ => MlError.fail (MlError.ShapeMismatch, "invalid predictProba shape")
                        in
                          lpE (e + 1)
                        end
                  in
                    lpE 0
                  end
                val () =
                  let
                    fun norm i =
                      if i >= m * k then ()
                      else (RealArray.update (acc, i, RealArray.sub (acc, i) / wTot); norm (i + 1))
                  in
                    norm 0
                  end
              in
                (m, acc)
              end
          in
            {
              name = nm,
              classes = classes,
              predict = fn xIn =>
                (case voting of
                   SoftVote =>
                     let
                       val (m, probs) = softScores xIn
                       val out = Vector.tabulate (m, fn i =>
                         let
                           val base = i * k
                           fun best (c, bc, bv) =
                             if c >= k then Vector.sub (cv, bc)
                             else
                               let val v = RealArray.sub (probs, base + c)
                               in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
                         in
                           best (1, 0, RealArray.sub (probs, base))
                         end)
                     in
                       Tensor.fromVector TensorDtype.i64 ([m], out)
                     end
                 | HardVote =>
                     let
                       val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                       val votes = RealArray.array (m * k, 0.0)
                       val () =
                         let
                           fun lpE e =
                             if e >= nEst then ()
                             else
                               let
                                 val preds = Tensor.toVector (#predict (Vector.sub (fitted, e)) xIn)
                                 val w = Vector.sub (wVec, e)
                                 fun lpR i =
                                   if i >= m then ()
                                   else
                                     (case bsearchI64 (cv, Vector.sub (preds, i)) of
                                        SOME c =>
                                          let val idx = i * k + c
                                          in RealArray.update (votes, idx, RealArray.sub (votes, idx) + w) end
                                      | NONE => ();
                                      lpR (i + 1))
                               in
                                 lpR 0;
                                 lpE (e + 1)
                               end
                         in
                           lpE 0
                         end
                       val out = Vector.tabulate (m, fn i =>
                         let
                           val base = i * k
                           fun best (c, bc, bv) =
                             if c >= k then Vector.sub (cv, bc)
                             else
                               let val v = RealArray.sub (votes, base + c)
                               in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
                         in
                           best (1, 0, RealArray.sub (votes, base))
                         end)
                     in
                       Tensor.fromVector TensorDtype.i64 ([m], out)
                     end),
              predictProba =
                (case voting of
                   SoftVote => SOME (fn xIn =>
                     let val (m, probs) = softScores xIn
                     in Tensor.fromRealVector ([m, k], RealArray.vector probs) end)
                 | HardVote => NONE),
              decisionFunction = NONE
            }
          end
      }
    end

  fun votingRegressor {estimators, weights} : regressor_spec =
    let
      val nEst = List.length estimators
      val () =
        if nEst = 0 then
          MlError.fail (MlError.InvalidConfig, "votingRegressor requires at least one estimator")
        else ()
      val wVec = normalizeWeights (nEst, weights)
      val nm = joinedName ("VotingRegressor", List.map #name estimators)
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val fitted = Vector.fromList (List.map (fn est => #fit est (x, y, wOpt)) estimators)
            val wTot =
              let fun lp (e, s) = if e >= nEst then s else lp (e + 1, s + Vector.sub (wVec, e))
              in lp (0, 0.0) end
          in
            {
              name = nm,
              predict = fn xIn =>
                let
                  val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                  val acc = RealArray.array (m, 0.0)
                  val () =
                    let
                      fun lpE e =
                        if e >= nEst then ()
                        else
                          let
                            val pv = Tensor.toRealVector (Tensor.contiguous (#predict (Vector.sub (fitted, e)) xIn))
                            val w = Vector.sub (wVec, e) / wTot
                            fun lpR i =
                              if i >= m then ()
                              else
                                (RealArray.update (acc, i, RealArray.sub (acc, i) + w * RealVector.sub (pv, i));
                                 lpR (i + 1))
                          in
                            lpR 0;
                            lpE (e + 1)
                          end
                    in
                      lpE 0
                    end
                in
                  Tensor.fromRealVector ([m], RealArray.vector acc)
                end
            }
          end
      }
    end

  fun clfMetaFeatures (fc : fitted_classifier, x : Tensor.f64, globalClasses : Int64.int vector)
      : Tensor.f64 =
    let
      val (m, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val k = Vector.length globalClasses
      val out = RealArray.array (m * k, 0.0)
    in
      case #predictProba fc of
        SOME pp =>
          let
            val pMat = Tensor.contiguous (pp x)
            val pv = Tensor.toRealVector pMat
            val fcCv = Tensor.toVector (#classes fc)
            val fcK = Vector.length fcCv
            val colMap = Vector.tabulate (fcK, fn ec =>
              valOf (bsearchI64 (globalClasses, Vector.sub (fcCv, ec))))
            val () =
              case Tensor.shape pMat of
                [mr] =>
                  if mr <> m orelse fcK <> 2 then
                    MlError.fail (MlError.ShapeMismatch, "predictProba shape mismatch")
                  else
                    let
                      val c0 = Vector.sub (colMap, 0)
                      val c1 = Vector.sub (colMap, 1)
                      fun lpR i =
                        if i >= m then ()
                        else
                          let val p1 = RealVector.sub (pv, i)
                          in
                            RealArray.update (out, i * k + c0, 1.0 - p1);
                            RealArray.update (out, i * k + c1, p1);
                            lpR (i + 1)
                          end
                    in lpR 0 end
              | [mr, mc] =>
                  if mr <> m orelse mc <> fcK then
                    MlError.fail (MlError.ShapeMismatch, "predictProba shape mismatch")
                  else
                    let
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
                    in lpR 0 end
              | _ => MlError.fail (MlError.ShapeMismatch, "invalid predictProba shape")
          in
            Tensor.fromRealVector ([m, k], RealArray.vector out)
          end
      | NONE =>
          (case #decisionFunction fc of
             SOME df =>
               let
                 val dMat = Tensor.contiguous (df x)
                 val dv = Tensor.toRealVector dMat
                 val fcCv = Tensor.toVector (#classes fc)
                 val fcK = Vector.length fcCv
                 val colMap = Vector.tabulate (fcK, fn ec =>
                   valOf (bsearchI64 (globalClasses, Vector.sub (fcCv, ec))))
               in
                 case Tensor.shape dMat of
                   [mr] =>
                     if mr <> m then
                       MlError.fail (MlError.ShapeMismatch, "decisionFunction length mismatch")
                     else
                       let
                         fun lpR i =
                           if i >= m then ()
                           else
                             let val v = RealVector.sub (dv, i)
                             in
                               if fcK >= 2 then
                                 (RealArray.update (out, i * k + Vector.sub (colMap, 0), ~v);
                                  RealArray.update (out, i * k + Vector.sub (colMap, 1), v))
                               else if fcK = 1 then
                                 RealArray.update (out, i * k + Vector.sub (colMap, 0), v)
                               else ();
                               lpR (i + 1)
                             end
                       in
                         lpR 0;
                         Tensor.fromRealVector ([m, k], RealArray.vector out)
                       end
                 | [mr, mc] =>
                     if mr <> m orelse mc <> fcK then
                       MlError.fail (MlError.ShapeMismatch, "decisionFunction shape mismatch")
                     else
                       let
                         fun lpR i =
                           if i >= m then ()
                           else
                             let
                               val dBase = i * fcK
                               val oBase = i * k
                               fun lpC ec =
                                 if ec >= fcK then ()
                                 else
                                   (RealArray.update (out, oBase + Vector.sub (colMap, ec),
                                      RealVector.sub (dv, dBase + ec));
                                    lpC (ec + 1))
                             in
                               lpC 0;
                               lpR (i + 1)
                             end
                       in
                         lpR 0;
                         Tensor.fromRealVector ([m, k], RealArray.vector out)
                       end
                 | _ => MlError.fail (MlError.ShapeMismatch, "invalid decisionFunction shape")
               end
           | NONE =>
               let
                 val preds = Tensor.toVector (#predict fc x)
                 val () =
                   let
                     fun lpR i =
                       if i >= m then ()
                       else
                         (case bsearchI64 (globalClasses, Vector.sub (preds, i)) of
                            SOME c => RealArray.update (out, i * k + c, 1.0)
                          | NONE => ();
                          lpR (i + 1))
                   in
                     lpR 0
                   end
               in
                 Tensor.fromRealVector ([m, k], RealArray.vector out)
               end)
    end

  fun stackingClassifier {estimators, finalEstimator, cvFolds, passthrough, seed} : classifier_spec =
    let
      val nEst = List.length estimators
      val () =
        if nEst = 0 then
          MlError.fail (MlError.InvalidConfig, "stackingClassifier requires >= 1 estimator")
        else if cvFolds < 2 then
          MlError.fail (MlError.InvalidConfig, "cvFolds must be >= 2")
        else ()
      val nm = joinedName ("StackingClassifier", List.map #name estimators @ [#name finalEstimator])
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
            val {classes, ...} = MlMatrix.validateLabels (n, y)
            val k = Tensor.size classes
            val cv = Tensor.toVector classes
            val folds = MlSplit.stratifiedKFold {y = y, nSplits = cvFolds, shuffle = false, seed = seed}
            val estVec = Vector.fromList estimators
            val oof = RealArray.array (n * nEst * k, 0.0)
            val totalCols = nEst * k
            val () =
              Vector.app (fn {train, test} =>
                let
                  val xTr = MlMatrix.takeRows (x, train)
                  val yTr = MlMatrix.takeLabels (y, train)
                  val wTrOpt = Option.map (fn w => MlMatrix.takeTargets (w, train)) wOpt
                  val xTe = MlMatrix.takeRows (x, test)
                  val teVec = Tensor.toVector test
                  val nTe = Vector.length teVec
                  fun lpE e =
                    if e >= nEst then ()
                    else
                      let
                        val fc = #fit (Vector.sub (estVec, e)) (xTr, yTr, wTrOpt)
                        val metaTe = Tensor.toRealVector (clfMetaFeatures (fc, xTe, cv))
                        fun lpR r =
                          if r >= nTe then ()
                          else
                            let
                              val dstRow = Int64.toInt (Vector.sub (teVec, r))
                              val srcBase = r * k
                              val dstBase = dstRow * totalCols + e * k
                              fun lpC c =
                                if c >= k then ()
                                else
                                  (RealArray.update (oof, dstBase + c,
                                     RealVector.sub (metaTe, srcBase + c));
                                   lpC (c + 1))
                            in
                              lpC 0;
                              lpR (r + 1)
                            end
                      in
                        lpR 0;
                        lpE (e + 1)
                      end
                in
                  lpE 0
                end) folds
            val zTrainBase = Tensor.fromRealVector ([n, totalCols], RealArray.vector oof)
            val zTrain =
              if passthrough then Tensor.concat {axis = 1} [zTrainBase, x]
              else zTrainBase
            val finalFitted = #fit finalEstimator (zTrain, y, wOpt)
            val fullBase = Vector.map (fn est => #fit est (x, y, wOpt)) estVec
            fun buildMeta xIn =
              let
                val blocks = List.tabulate (nEst, fn e =>
                  clfMetaFeatures (Vector.sub (fullBase, e), xIn, cv))
                val z = Tensor.concat {axis = 1} blocks
              in
                if passthrough then Tensor.concat {axis = 1} [z, xIn] else z
              end
          in
            {
              name = nm,
              classes = classes,
              predict = fn xIn => #predict finalFitted (buildMeta xIn),
              predictProba = Option.map (fn pp => fn xIn => pp (buildMeta xIn)) (#predictProba finalFitted),
              decisionFunction = Option.map (fn df => fn xIn => df (buildMeta xIn)) (#decisionFunction finalFitted)
            }
          end
      }
    end

  fun stackingRegressor {estimators, finalEstimator, cvFolds, passthrough, seed} : regressor_spec =
    let
      val nEst = List.length estimators
      val () =
        if nEst = 0 then
          MlError.fail (MlError.InvalidConfig, "stackingRegressor requires >= 1 estimator")
        else if cvFolds < 2 then
          MlError.fail (MlError.InvalidConfig, "cvFolds must be >= 2")
        else ()
      val nm = joinedName ("StackingRegressor", List.map #name estimators @ [#name finalEstimator])
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
            val () = MlMatrix.validateTarget1d (n, y)
            val folds = MlSplit.kFold {nSamples = n, nSplits = cvFolds, shuffle = false, seed = seed}
            val estVec = Vector.fromList estimators
            val oof = RealArray.array (n * nEst, 0.0)
            val () =
              Vector.app (fn {train, test} =>
                let
                  val xTr = MlMatrix.takeRows (x, train)
                  val yTr = MlMatrix.takeTargets (y, train)
                  val wTrOpt = Option.map (fn w => MlMatrix.takeTargets (w, train)) wOpt
                  val xTe = MlMatrix.takeRows (x, test)
                  val teVec = Tensor.toVector test
                  val nTe = Vector.length teVec
                  fun lpE e =
                    if e >= nEst then ()
                    else
                      let
                        val fr = #fit (Vector.sub (estVec, e)) (xTr, yTr, wTrOpt)
                        val pv = Tensor.toRealVector (Tensor.contiguous (#predict fr xTe))
                        fun lpR r =
                          if r >= nTe then ()
                          else
                            let val dstRow = Int64.toInt (Vector.sub (teVec, r))
                            in
                              RealArray.update (oof, dstRow * nEst + e, RealVector.sub (pv, r));
                              lpR (r + 1)
                            end
                      in
                        lpR 0;
                        lpE (e + 1)
                      end
                in
                  lpE 0
                end) folds
            val zTrainBase = Tensor.fromRealVector ([n, nEst], RealArray.vector oof)
            val zTrain =
              if passthrough then Tensor.concat {axis = 1} [zTrainBase, x]
              else zTrainBase
            val finalFitted = #fit finalEstimator (zTrain, y, wOpt)
            val fullBase = Vector.map (fn est => #fit est (x, y, wOpt)) estVec
            fun buildMeta xIn =
              let
                val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val cols = List.tabulate (nEst, fn e =>
                  Tensor.reshape (#predict (Vector.sub (fullBase, e)) xIn, [m, 1]))
                val z = Tensor.concat {axis = 1} cols
              in
                if passthrough then Tensor.concat {axis = 1} [z, xIn] else z
              end
          in
            {
              name = nm,
              predict = fn xIn => #predict finalFitted (buildMeta xIn)
            }
          end
      }
    end

  fun checkBaggingParams (nEst : int, maxSamples : real, maxFeatures : real) : unit =
    if nEst < 1 then
      MlError.fail (MlError.InvalidConfig, "nEstimators must be >= 1")
    else if nEst > #maxTrees MlError.defaultLimits then
      MlError.fail (MlError.LimitExceeded, "nEstimators exceeds maxTrees")
    else if not (Real.isFinite maxSamples) orelse maxSamples <= 0.0 orelse maxSamples > 1.0 then
      MlError.fail (MlError.InvalidConfig, "maxSamples must be finite in (0, 1]")
    else if not (Real.isFinite maxFeatures) orelse maxFeatures <= 0.0 orelse maxFeatures > 1.0 then
      MlError.fail (MlError.InvalidConfig, "maxFeatures must be finite in (0, 1]")
    else
      ()

  fun baggingClassifier {estimator, nEstimators, maxSamples, maxFeatures, bootstrap, seed} : classifier_spec =
    let
      val () = checkBaggingParams (nEstimators, maxSamples, maxFeatures)
      val nm = "BaggingClassifier(" ^ #name estimator ^ ")"
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
            val {classes, ...} = MlMatrix.validateLabels (n, y)
            val k = Tensor.size classes
            val cv = Tensor.toVector classes
            val mSamples = Int.max (1, Int.min (n, Real.round (maxSamples * Real.fromInt n)))
            val mFeatures = Int.max (1, Int.min (p, Real.round (maxFeatures * Real.fromInt p)))
            val g0 = Random.fromSeed seed
            fun build (t, g, accRev) =
              if t >= nEstimators then Vector.fromList (List.rev accRev)
              else
                let
                  val (rowIdx, g1) =
                    Tensor.randChoice {n = n, k = mSamples, replace = bootstrap, weights = NONE} g
                  val (cols, g2) =
                    if mFeatures = p then
                      (List.tabulate (p, fn j => j), g1)
                    else
                      let
                        val (cIdx, gNext) =
                          Tensor.randChoice {n = p, k = mFeatures, replace = false, weights = NONE} g1
                        val cVec = Tensor.toVector cIdx
                      in
                        (List.tabulate (mFeatures, fn j => Int64.toInt (Vector.sub (cVec, j))), gNext)
                      end
                  val xSub = selectCols (MlMatrix.takeRows (x, rowIdx), cols)
                  val ySub = MlMatrix.takeLabels (y, rowIdx)
                  val wSubOpt = Option.map (fn w => MlMatrix.takeTargets (w, rowIdx)) wOpt
                  val fc = #fit estimator (xSub, ySub, wSubOpt)
                in
                  build (t + 1, g2, (cols, fc) :: accRev)
                end
            val ensemble = build (0, g0, [])
            fun avgProba xIn =
              let
                val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                val acc = RealArray.array (m * k, 0.0)
                val () =
                  Vector.app (fn (cols, fc) =>
                    let
                      val xSub = if mFeatures = p then xIn else selectCols (xIn, cols)
                    in
                      case #predictProba fc of
                        SOME _ =>
                          let
                            val meta = Tensor.toRealVector (clfMetaFeatures (fc, xSub, cv))
                            fun lp i =
                              if i >= m * k then ()
                              else
                                (RealArray.update (acc, i, RealArray.sub (acc, i) + RealVector.sub (meta, i));
                                 lp (i + 1))
                          in
                            lp 0
                          end
                      | NONE =>
                          let
                            val preds = Tensor.toVector (#predict fc xSub)
                            fun lp i =
                              if i >= m then ()
                              else
                                (case bsearchI64 (cv, Vector.sub (preds, i)) of
                                   SOME c =>
                                     let val idx = i * k + c
                                     in RealArray.update (acc, idx, RealArray.sub (acc, idx) + 1.0) end
                                 | NONE => ();
                                 lp (i + 1))
                          in
                            lp 0
                          end
                    end) ensemble
                val dn = Real.fromInt nEstimators
                val () =
                  let
                    fun norm i =
                      if i >= m * k then ()
                      else (RealArray.update (acc, i, RealArray.sub (acc, i) / dn); norm (i + 1))
                  in
                    norm 0
                  end
              in
                (m, acc)
              end
          in
            {
              name = nm,
              classes = classes,
              predict = fn xIn =>
                let
                  val (m, probs) = avgProba xIn
                  val out = Vector.tabulate (m, fn i =>
                    let
                      val base = i * k
                      fun best (c, bc, bv) =
                        if c >= k then Vector.sub (cv, bc)
                        else
                          let val v = RealArray.sub (probs, base + c)
                          in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
                    in
                      best (1, 0, RealArray.sub (probs, base))
                    end)
                in
                  Tensor.fromVector TensorDtype.i64 ([m], out)
                end,
              predictProba = SOME (fn xIn =>
                let val (m, probs) = avgProba xIn
                in Tensor.fromRealVector ([m, k], RealArray.vector probs) end),
              decisionFunction = NONE
            }
          end
      }
    end

  fun baggingRegressor {estimator, nEstimators, maxSamples, maxFeatures, bootstrap, seed} : regressor_spec =
    let
      val () = checkBaggingParams (nEstimators, maxSamples, maxFeatures)
      val nm = "BaggingRegressor(" ^ #name estimator ^ ")"
    in
      {
        name = nm,
        fit = fn (x, y, wOpt) =>
          let
            val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
            val () = MlMatrix.validateTarget1d (n, y)
            val mSamples = Int.max (1, Int.min (n, Real.round (maxSamples * Real.fromInt n)))
            val mFeatures = Int.max (1, Int.min (p, Real.round (maxFeatures * Real.fromInt p)))
            val g0 = Random.fromSeed seed
            fun build (t, g, accRev) =
              if t >= nEstimators then Vector.fromList (List.rev accRev)
              else
                let
                  val (rowIdx, g1) =
                    Tensor.randChoice {n = n, k = mSamples, replace = bootstrap, weights = NONE} g
                  val (cols, g2) =
                    if mFeatures = p then
                      (List.tabulate (p, fn j => j), g1)
                    else
                      let
                        val (cIdx, gNext) =
                          Tensor.randChoice {n = p, k = mFeatures, replace = false, weights = NONE} g1
                        val cVec = Tensor.toVector cIdx
                      in
                        (List.tabulate (mFeatures, fn j => Int64.toInt (Vector.sub (cVec, j))), gNext)
                      end
                  val xSub = selectCols (MlMatrix.takeRows (x, rowIdx), cols)
                  val ySub = MlMatrix.takeTargets (y, rowIdx)
                  val wSubOpt = Option.map (fn w => MlMatrix.takeTargets (w, rowIdx)) wOpt
                  val fr = #fit estimator (xSub, ySub, wSubOpt)
                in
                  build (t + 1, g2, (cols, fr) :: accRev)
                end
            val ensemble = build (0, g0, [])
          in
            {
              name = nm,
              predict = fn xIn =>
                let
                  val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xIn
                  val acc = RealArray.array (m, 0.0)
                  val () =
                    Vector.app (fn (cols, fr) =>
                      let
                        val xSub = if mFeatures = p then xIn else selectCols (xIn, cols)
                        val pv = Tensor.toRealVector (Tensor.contiguous (#predict fr xSub))
                        fun lp i =
                          if i >= m then ()
                          else
                            (RealArray.update (acc, i, RealArray.sub (acc, i) + RealVector.sub (pv, i));
                             lp (i + 1))
                      in
                        lp 0
                      end) ensemble
                  val dn = Real.fromInt nEstimators
                  val () =
                    let
                      fun norm i =
                        if i >= m then ()
                        else (RealArray.update (acc, i, RealArray.sub (acc, i) / dn); norm (i + 1))
                    in
                      norm 0
                    end
                in
                  Tensor.fromRealVector ([m], RealArray.vector acc)
                end
            }
          end
      }
    end
end
