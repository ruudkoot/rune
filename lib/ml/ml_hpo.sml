(* Hyperparameter optimization over `MlPipe` specs and `MlSelect` CV splits:
   grid search, random search, successive halving, and GP-surrogate Bayesian
   optimization with `TensorOptimize.lbfgsB` acquisition maximization.

   Implements: ML_HPO *)
structure MlHpo :> ML_HPO =
struct
  datatype param_value =
      ParamInt of int
    | ParamReal of real
    | ParamBool of bool
    | ParamStr of string

  datatype param_dist =
      Choice of param_value list
    | IntRange of int * int
    | Uniform of real * real
    | LogUniform of real * real

  type param_row = (string * param_value) list

  datatype acquisition =
      AcqEi
    | AcqUcb of real
    | AcqPi

  type cv_result_row = {
    params : param_row,
    meanScore : real,
    stdScore : real,
    rank : int
  }

  type hpo_result = {
    bestParams : param_row,
    bestScore : real,
    cvResults : cv_result_row list
  }

  (* ---- General Helpers & Validation ---- *)

  fun clamp (x : real, lo : real, hi : real) : real =
    if x < lo then lo else if x > hi then hi else x

  (* Total descending score ordering placing NaN strictly after all non-NaN scores. *)
  fun compareScoreDesc (a : real, b : real) : order =
    case (Real.isNan a, Real.isNan b) of
      (true, true) => EQUAL
    | (true, false) => GREATER
    | (false, true) => LESS
    | (false, false) => Real.compare (b, a)

  fun scoresTie (a : real, b : real) : bool =
    (Real.isNan a andalso Real.isNan b) orelse Real.== (a, b)

  val maxSearchEvals : int = 1000000

  fun checkUniqueNames (what : string, names : string list) : unit =
    let
      fun lp ([], _) = ()
        | lp (nm :: rest, seen) =
            if nm = "" then
              MlError.fail (MlError.InvalidConfig, what ^ " parameter name must be non-empty")
            else if List.exists (fn s => s = nm) seen then
              MlError.fail (MlError.InvalidConfig,
                what ^ " contains duplicate parameter '" ^ nm ^ "'")
            else
              lp (rest, nm :: seen)
    in
      lp (names, [])
    end

  fun validateParamGrid (paramGrid : (string * param_value list) list) : unit =
    let
      val () =
        if List.null paramGrid then
          MlError.fail (MlError.InvalidConfig, "paramGrid must be non-empty")
        else
          ()
      val () = checkUniqueNames ("paramGrid", List.map #1 paramGrid)
      val () =
        List.app (fn (nm, vals) =>
          if List.null vals then
            MlError.fail (MlError.InvalidConfig,
              "paramGrid entry '" ^ nm ^ "' must have a non-empty value list")
          else
            ()) paramGrid
    in
      ()
    end

  fun validateParamDists (paramDists : (string * param_dist) list) : unit =
    let
      val () =
        if List.null paramDists then
          MlError.fail (MlError.InvalidConfig, "paramDists must be non-empty")
        else
          ()
      val () = checkUniqueNames ("paramDists", List.map #1 paramDists)
      val () =
        List.app (fn (nm, dist) =>
          case dist of
            Choice vs =>
              if List.null vs then
                MlError.fail (MlError.InvalidConfig,
                  "Choice distribution for '" ^ nm ^ "' must be non-empty")
              else
                ()
          | IntRange (lo, hi) =>
              if lo > hi then
                MlError.fail (MlError.InvalidConfig,
                  "IntRange for '" ^ nm ^ "' requires lo <= hi")
              else
                ()
          | Uniform (lo, hi) =>
              if not (Real.isFinite lo) orelse not (Real.isFinite hi) orelse lo > hi then
                MlError.fail (MlError.InvalidConfig,
                  "Uniform for '" ^ nm ^ "' requires finite lo <= hi")
              else
                ()
          | LogUniform (lo, hi) =>
              if not (Real.isFinite lo) orelse not (Real.isFinite hi)
                 orelse lo <= 0.0 orelse lo > hi then
                MlError.fail (MlError.InvalidConfig,
                  "LogUniform for '" ^ nm ^ "' requires finite 0 < lo <= hi")
              else
                ()) paramDists
    in
      ()
    end

  fun cartesianGrid (paramGrid : (string * param_value list) list) : param_row list =
    let
      val cap = IntInf.fromInt maxSearchEvals
      val totalProd =
        List.foldl (fn ((_, vals), acc) =>
          let val next = IntInf.* (acc, IntInf.fromInt (List.length vals))
          in
            if IntInf.> (next, cap) then
              MlError.fail (MlError.LimitExceeded,
                "gridSearch Cartesian product exceeds limit")
            else next
          end) (IntInf.fromInt 1) paramGrid
      val _ = totalProd
      fun build [] = [[]]
        | build ((nm, vals) :: rest) =
            let
              val tails = build rest
            in
              List.concat (List.map (fn v =>
                List.map (fn t => (nm, v) :: t) tails) vals)
            end
    in
      build paramGrid
    end

  fun sampleDist (dist : param_dist, g : Random.gen) : param_value * Random.gen =
    case dist of
      Choice vs =>
        let
          val len = List.length vs
          val (w, g') = Random.below (Word64.fromInt len) g
        in
          (List.nth (vs, Word64.toInt w), g')
        end
    | IntRange (lo, hi) =>
        let
          val (v, g') = Random.int (lo, hi) g
        in
          (ParamInt v, g')
        end
    | Uniform (lo, hi) =>
        if Real.== (lo, hi) then (ParamReal lo, g)
        else
          let val (u, g') = Random.real g
          in (ParamReal (clamp (lo * (1.0 - u) + hi * u, lo, hi)), g') end
    | LogUniform (lo, hi) =>
        if Real.== (lo, hi) then (ParamReal lo, g)
        else
          let
            val (u, g') = Random.real g
            val lnLo = Math.ln lo
            val lnHi = Math.ln hi
          in
            (ParamReal (Math.exp (lnLo + u * (lnHi - lnLo))), g')
          end

  fun sampleParamRow (paramDists : (string * param_dist) list, g0 : Random.gen)
      : param_row * Random.gen =
    let
      fun lp ([], g, accRev) = (List.rev accRev, g)
        | lp ((nm, dist) :: rest, g, accRev) =
            let
              val (pv, g') = sampleDist (dist, g)
            in
              lp (rest, g', (nm, pv) :: accRev)
            end
    in
      lp (paramDists, g0, [])
    end

  fun sampleParamRows (paramDists : (string * param_dist) list, nIter : int, seed : Word64.word)
      : param_row list =
    let
      val g0 = Random.fromSeed seed
      fun lp (i, g, accRev) =
        if i >= nIter then List.rev accRev
        else
          let val (row, g') = sampleParamRow (paramDists, g)
          in lp (i + 1, g', row :: accRev) end
    in
      lp (0, g0, [])
    end

  fun sameParamValue (a : param_value, b : param_value) : bool =
    case (a, b) of
      (ParamInt x, ParamInt y) => x = y
    | (ParamReal x, ParamReal y) => Real.== (x, y)
    | (ParamBool x, ParamBool y) => x = y
    | (ParamStr x, ParamStr y) => x = y
    | _ => false

  fun sameParamRow (r1 : param_row, r2 : param_row) : bool =
    ListPair.allEq (fn ((k1, v1), (k2, v2)) =>
      k1 = k2 andalso sameParamValue (v1, v2)) (r1, r2)

  fun buildRankedResult (evals : {params : param_row, meanScore : real, stdScore : real} list)
      : hpo_result =
    let
      val m = List.length evals
      val evalArr = Array.fromList evals
      val idxArr = Array.tabulate (m, fn i => i)
      val () = ArraySort.sort (fn (i, j) =>
        let
          val si = #meanScore (Array.sub (evalArr, i))
          val sj = #meanScore (Array.sub (evalArr, j))
        in
          case compareScoreDesc (si, sj) of
            EQUAL => Int.compare (i, j)
          | ord => ord
        end) idxArr
      val ranks = Array.array (m, 1)
      val () =
        let
          fun lp pos =
            if pos >= m then ()
            else
              let
                val idx = Array.sub (idxArr, pos)
                val r =
                  if pos = 0 then 1
                  else
                    let
                      val prevIdx = Array.sub (idxArr, pos - 1)
                      val sCur = #meanScore (Array.sub (evalArr, idx))
                      val sPrev = #meanScore (Array.sub (evalArr, prevIdx))
                    in
                      if scoresTie (sCur, sPrev) then Array.sub (ranks, prevIdx)
                      else pos + 1
                    end
              in
                Array.update (ranks, idx, r);
                lp (pos + 1)
              end
        in
          lp 0
        end
      val bestIdx = Array.sub (idxArr, 0)
      val bestRow = Array.sub (evalArr, bestIdx)
      val cvResults = List.tabulate (m, fn i =>
        let val e = Array.sub (evalArr, i)
        in
          {
            params = #params e,
            meanScore = #meanScore e,
            stdScore = #stdScore e,
            rank = Array.sub (ranks, i)
          }
        end)
    in
      {
        bestParams = #params bestRow,
        bestScore = #meanScore bestRow,
        cvResults = cvResults
      }
    end

  (* ---- Classification & Regression CV Evaluators ---- *)

  fun evalClassCandidate (buildEstimator : param_row -> MlPipe.classifier_spec,
                          x : Tensor.f64, y : Tensor.i64,
                          sampleWeight : Tensor.f64 option,
                          cv : MlSelect.split_indices vector,
                          scorer : MlMetrics.class_scorer)
                         (params : param_row)
      : {params : param_row, meanScore : real, stdScore : real} =
    let
      val res = MlSelect.crossValidateClass {
        estimator = buildEstimator params,
        x = x,
        y = y,
        sampleWeight = sampleWeight,
        cv = cv,
        scorer = scorer,
        returnTrainScore = false,
        returnEstimators = false
      }
    in
      {
        params = params,
        meanScore = #meanTestScore res,
        stdScore = #stdTestScore res
      }
    end

  fun evalRegCandidate (buildEstimator : param_row -> MlPipe.regressor_spec,
                        x : Tensor.f64, y : Tensor.f64,
                        sampleWeight : Tensor.f64 option,
                        cv : MlSelect.split_indices vector,
                        scorer : MlMetrics.reg_scorer)
                       (params : param_row)
      : {params : param_row, meanScore : real, stdScore : real} =
    let
      val res = MlSelect.crossValidateReg {
        estimator = buildEstimator params,
        x = x,
        y = y,
        sampleWeight = sampleWeight,
        cv = cv,
        scorer = scorer,
        returnTrainScore = false,
        returnEstimators = false
      }
    in
      {
        params = params,
        meanScore = #meanTestScore res,
        stdScore = #stdTestScore res
      }
    end

  (* ---- Grid & Random Search ---- *)

  fun gridSearchClass {buildEstimator, paramGrid, x, y, sampleWeight, cv, scorer} =
    let
      val () = validateParamGrid paramGrid
      val _ = MlMatrix.validateDense2d {allowNaN = true} x
      val grid = cartesianGrid paramGrid
      val evals = List.map (evalClassCandidate (buildEstimator, x, y, sampleWeight, cv, scorer)) grid
    in
      buildRankedResult evals
    end

  fun gridSearchReg {buildEstimator, paramGrid, x, y, sampleWeight, cv, scorer} =
    let
      val () = validateParamGrid paramGrid
      val _ = MlMatrix.validateDense2d {allowNaN = true} x
      val grid = cartesianGrid paramGrid
      val evals = List.map (evalRegCandidate (buildEstimator, x, y, sampleWeight, cv, scorer)) grid
    in
      buildRankedResult evals
    end

  fun randomSearchClass {buildEstimator, paramDists, nIter, x, y, sampleWeight, cv, scorer, seed} =
    let
      val () = validateParamDists paramDists
      val () =
        if nIter < 1 then
          MlError.fail (MlError.InvalidConfig, "nIter must be >= 1")
        else if nIter > maxSearchEvals then
          MlError.fail (MlError.LimitExceeded, "nIter exceeds search evaluation limit")
        else
          ()
      val _ = MlMatrix.validateDense2d {allowNaN = true} x
      val rows = sampleParamRows (paramDists, nIter, seed)
      val evals = List.map (evalClassCandidate (buildEstimator, x, y, sampleWeight, cv, scorer)) rows
    in
      buildRankedResult evals
    end

  fun randomSearchReg {buildEstimator, paramDists, nIter, x, y, sampleWeight, cv, scorer, seed} =
    let
      val () = validateParamDists paramDists
      val () =
        if nIter < 1 then
          MlError.fail (MlError.InvalidConfig, "nIter must be >= 1")
        else if nIter > maxSearchEvals then
          MlError.fail (MlError.LimitExceeded, "nIter exceeds search evaluation limit")
        else
          ()
      val _ = MlMatrix.validateDense2d {allowNaN = true} x
      val rows = sampleParamRows (paramDists, nIter, seed)
      val evals = List.map (evalRegCandidate (buildEstimator, x, y, sampleWeight, cv, scorer)) rows
    in
      buildRankedResult evals
    end

  (* ---- Successive Halving Search ---- *)

  fun shuffleIntArr (arr : int array, g0 : Random.gen) : Random.gen =
    let
      val n = Array.length arr
      fun lp (i, g) =
        if i <= 0 then g
        else
          let
            val (w, g') = Random.below (Word64.fromInt (i + 1)) g
            val j = Word64.toInt w
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i - 1, g')
          end
    in
      lp (n - 1, g0)
    end

  fun subsampleTrainFoldClass (yVec : Int64.int vector, train : Tensor.i64, m : int,
                               g0 : Random.gen) : Tensor.i64 * Random.gen =
    let
      val nSamples = Vector.length yVec
      val () =
        case Tensor.shape train of
          [_] => ()
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "train fold indices must be 1-D, got rank " ^ Int.toString (List.length s))
      val tv = Tensor.toVector train
      val nTr = Vector.length tv
    in
      if m >= nTr then (train, g0)
      else
        let
          (* Round-robin by class after shuffling within each class so all classes stay present *)
          val classes = VectorSort.sortUnique Int64.compare yVec
          val k = Vector.length classes
          val buckets = Array.array (k, [] : Int64.int list)
          fun findClass lbl =
            let
              fun go (lo, hi) =
                let val mid = lo + (hi - lo) div 2
                in
                  case Int64.compare (lbl, Vector.sub (classes, mid)) of
                    EQUAL => mid
                  | LESS => go (lo, mid - 1)
                  | GREATER => go (mid + 1, hi)
                end
            in
              go (0, k - 1)
            end
          val () =
            let
              fun lp i =
                if i >= nTr then ()
                else
                  let
                    val rowIdx = Vector.sub (tv, i)
                    val iv =
                      Int64.toInt rowIdx
                      handle Overflow =>
                        MlError.fail (MlError.InvalidInput, "train fold index overflows int")
                    val () =
                      if iv < 0 orelse iv >= nSamples then
                        MlError.fail (MlError.InvalidInput,
                          "train fold index " ^ Int.toString iv ^
                          " out of [0, " ^ Int.toString nSamples ^ ")")
                      else ()
                    val ci = findClass (Vector.sub (yVec, iv))
                  in
                    Array.update (buckets, ci, rowIdx :: Array.sub (buckets, ci));
                    lp (i + 1)
                  end
            in
              lp 0
            end
          val shufBuckets = Array.array (k, Vector.fromList [] : Int64.int vector)
          val gOut =
            let
              fun lp (c, g) =
                if c >= k then g
                else
                  let
                    val xs = List.rev (Array.sub (buckets, c))
                    val len = List.length xs
                    val ord = Array.tabulate (len, fn i => i)
                    val g' = shuffleIntArr (ord, g)
                    val src = Vector.fromList xs
                    val sv = Vector.tabulate (len, fn i => Vector.sub (src, Array.sub (ord, i)))
                  in
                    Array.update (shufBuckets, c, sv);
                    lp (c + 1, g')
                  end
            in
              lp (0, g0)
            end
          val pos = Array.array (k, 0)
          val chosen = Array.array (m, Int64.fromInt 0)
          fun pick (cnt, c) =
            if cnt >= m then ()
            else
              let
                val bv = Array.sub (shufBuckets, c)
                val p = Array.sub (pos, c)
              in
                if p < Vector.length bv then
                  (Array.update (chosen, cnt, Vector.sub (bv, p));
                   Array.update (pos, c, p + 1);
                   pick (cnt + 1, (c + 1) mod k))
                else
                  pick (cnt, (c + 1) mod k)
              end
          val () = pick (0, 0)
        in
          (Tensor.fromVector TensorDtype.i64 ([m], Array.vector chosen), gOut)
        end
    end

  fun subsampleTrainFoldReg (train : Tensor.i64, m : int, g0 : Random.gen)
      : Tensor.i64 * Random.gen =
    let
      val tv = Tensor.toVector train
      val nTr = Vector.length tv
    in
      if m >= nTr then (train, g0)
      else
        let
          val ord = Array.tabulate (nTr, fn i => i)
          val gOut = shuffleIntArr (ord, g0)
          val chosen = Vector.tabulate (m, fn i => Vector.sub (tv, Array.sub (ord, i)))
        in
          (Tensor.fromVector TensorDtype.i64 ([m], chosen), gOut)
        end
    end

  fun buildSubsampledCv (yOpt : Tensor.i64 option, cv : MlSelect.split_indices vector,
                         n : int, res : int, seed : Word64.word)
      : MlSelect.split_indices vector =
    if res >= n then cv
    else
      let
        val frac = Real.fromInt res / Real.fromInt n
        val g0 = Random.fromSeed seed
        val nFolds = Vector.length cv
        val yVecOpt = Option.map Tensor.toVector yOpt
        fun lp (f, g, accRev) =
          if f >= nFolds then Vector.fromList (List.rev accRev)
          else
            let
              val {train, test} = Vector.sub (cv, f)
              val nTr = Tensor.size train
              val m = Int.max (2, Int.min (nTr, Real.round (frac * Real.fromInt nTr)))
              val (trSub, g') =
                case yVecOpt of
                  SOME yv => subsampleTrainFoldClass (yv, train, m, g)
                | NONE => subsampleTrainFoldReg (train, m, g)
            in
              lp (f + 1, g', {train = trSub, test = test} :: accRev)
            end
      in
        lp (0, g0, [])
      end

  fun halvingRun {
      candidates : param_row list,
      nSamples : int,
      minSafe : int,
      factor : real,
      minResources : int option,
      yOpt : Tensor.i64 option,
      cv : MlSelect.split_indices vector,
      evalCand : MlSelect.split_indices vector -> param_row -> {params : param_row, meanScore : real, stdScore : real},
      seed : Word64.word
    } : hpo_result =
    let
      val () =
        if not (Real.isFinite factor) orelse factor <= 1.0 then
          MlError.fail (MlError.InvalidConfig, "halving factor must be finite and > 1.0")
        else if Vector.length cv < 1 then
          MlError.fail (MlError.InvalidConfig, "cv must contain at least 1 fold")
        else
          ()
      val nCands = List.length candidates
      val mr =
        case minResources of
          SOME r =>
            if r < 2 orelse r > nSamples then
              MlError.fail (MlError.InvalidConfig,
                "minResources must be in [2, nSamples]")
            else
              r
        | NONE =>
            let
              val rMax =
                if nCands <= 1 then 0
                else Real.floor (Math.ln (Real.fromInt nCands) / Math.ln factor)
              val raw = Real.floor (Real.fromInt nSamples / Math.pow (factor, Real.fromInt rMax))
            in
              Int.min (nSamples, Int.max (minSafe, raw))
            end

      val candVec = Vector.fromList candidates
      val latestRec : {params : param_row, meanScore : real, stdScore : real, resource : int} option array =
        Array.array (nCands, NONE)

      fun roundLoop (r : int, aliveIds : int list) : int list =
        let
          val nAlive = List.length aliveIds
          val resR =
            if nAlive <= 1 then nSamples
            else
              let
                val prod = Real.fromInt mr * Math.pow (factor, Real.fromInt r)
              in
                if not (Real.isFinite prod) orelse prod >= Real.fromInt nSamples then nSamples
                else Int.max (mr, Real.round prod)
              end
          val cvR = buildSubsampledCv (yOpt, cv, nSamples, resR, seed + Word64.fromInt (r * 997 + 17))
          val scoredIds = List.map (fn cid =>
            let
              val p = Vector.sub (candVec, cid)
              val ev = evalCand cvR p
            in
              Array.update (latestRec, cid, SOME {
                params = #params ev,
                meanScore = #meanScore ev,
                stdScore = #stdScore ev,
                resource = resR
              });
              (cid, #meanScore ev)
            end) aliveIds
          val sorted = ListSort.sort (fn ((id1, s1), (id2, s2)) =>
            case compareScoreDesc (s1, s2) of
              EQUAL => Int.compare (id1, id2)
            | ord => ord) scoredIds
        in
          if resR >= nSamples orelse nAlive <= 1 then
            List.map #1 sorted
          else
            let
              val keepK = Int.max (1, Int.min (nAlive - 1, Real.floor (Real.fromInt nAlive / factor)))
              val survivors = List.take (List.map #1 sorted, keepK)
            in
              roundLoop (r + 1, survivors)
            end
        end

      val initIds = List.tabulate (nCands, fn i => i)
      val finalWinners = roundLoop (0, initIds)
      val bestId = List.hd finalWinners
      val bestEntry = valOf (Array.sub (latestRec, bestId))

      (* Rank all candidates by (resource DESC, meanScore DESC) so final-round winners rank #1 *)
      val allIds = Array.tabulate (nCands, fn i => i)
      val () = ArraySort.sort (fn (i, j) =>
        let
          val ei = valOf (Array.sub (latestRec, i))
          val ej = valOf (Array.sub (latestRec, j))
        in
          case Int.compare (#resource ej, #resource ei) of
            EQUAL =>
              (case compareScoreDesc (#meanScore ei, #meanScore ej) of
                 EQUAL => Int.compare (i, j)
               | ord => ord)
          | ord => ord
        end) allIds
      val ranks = Array.array (nCands, 1)
      val () =
        let
          fun lp pos =
            if pos >= nCands then ()
            else
              let
                val idx = Array.sub (allIds, pos)
                val r =
                  if pos = 0 then 1
                  else
                    let
                      val prevIdx = Array.sub (allIds, pos - 1)
                      val eCur = valOf (Array.sub (latestRec, idx))
                      val ePrev = valOf (Array.sub (latestRec, prevIdx))
                    in
                      if #resource eCur = #resource ePrev
                         andalso scoresTie (#meanScore eCur, #meanScore ePrev) then
                        Array.sub (ranks, prevIdx)
                      else
                        pos + 1
                    end
              in
                Array.update (ranks, idx, r);
                lp (pos + 1)
              end
        in
          lp 0
        end
      val cvResults = List.tabulate (nCands, fn i =>
        let val e = valOf (Array.sub (latestRec, i))
        in
          {
            params = #params e,
            meanScore = #meanScore e,
            stdScore = #stdScore e,
            rank = Array.sub (ranks, i)
          }
        end)
    in
      {
        bestParams = #params bestEntry,
        bestScore = #meanScore bestEntry,
        cvResults = cvResults
      }
    end

  fun halvingGridSearchClass {buildEstimator, paramGrid, x, y, sampleWeight, cv,
                              scorer, factor, minResources, seed} =
    let
      val () = validateParamGrid paramGrid
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val nClasses = Tensor.size classes
      val minSafe = Int.max (4, 2 * nClasses * Int.max (1, Vector.length cv))
      val grid = cartesianGrid paramGrid
    in
      halvingRun {
        candidates = grid,
        nSamples = n,
        minSafe = minSafe,
        factor = factor,
        minResources = minResources,
        yOpt = SOME y,
        cv = cv,
        evalCand = fn cvR => evalClassCandidate (buildEstimator, x, y, sampleWeight, cvR, scorer),
        seed = seed
      }
    end

  fun halvingRandomSearchClass {buildEstimator, paramDists, nCandidates, x, y, sampleWeight,
                                cv, scorer, factor, minResources, seed} =
    let
      val () = validateParamDists paramDists
      val () =
        if nCandidates < 1 then
          MlError.fail (MlError.InvalidConfig, "nCandidates must be >= 1")
        else if nCandidates > maxSearchEvals then
          MlError.fail (MlError.LimitExceeded, "nCandidates exceeds search evaluation limit")
        else
          ()
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val nClasses = Tensor.size classes
      val minSafe = Int.max (4, 2 * nClasses * Int.max (1, Vector.length cv))
      val rows = sampleParamRows (paramDists, nCandidates, seed)
    in
      halvingRun {
        candidates = rows,
        nSamples = n,
        minSafe = minSafe,
        factor = factor,
        minResources = minResources,
        yOpt = SOME y,
        cv = cv,
        evalCand = fn cvR => evalClassCandidate (buildEstimator, x, y, sampleWeight, cvR, scorer),
        seed = seed
      }
    end

  fun halvingGridSearchReg {buildEstimator, paramGrid, x, y, sampleWeight, cv,
                            scorer, factor, minResources, seed} =
    let
      val () = validateParamGrid paramGrid
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val minSafe = Int.max (4, 2 * Vector.length cv)
      val grid = cartesianGrid paramGrid
    in
      halvingRun {
        candidates = grid,
        nSamples = n,
        minSafe = minSafe,
        factor = factor,
        minResources = minResources,
        yOpt = NONE,
        cv = cv,
        evalCand = fn cvR => evalRegCandidate (buildEstimator, x, y, sampleWeight, cvR, scorer),
        seed = seed
      }
    end

  fun halvingRandomSearchReg {buildEstimator, paramDists, nCandidates, x, y, sampleWeight,
                              cv, scorer, factor, minResources, seed} =
    let
      val () = validateParamDists paramDists
      val () =
        if nCandidates < 1 then
          MlError.fail (MlError.InvalidConfig, "nCandidates must be >= 1")
        else if nCandidates > maxSearchEvals then
          MlError.fail (MlError.LimitExceeded, "nCandidates exceeds search evaluation limit")
        else
          ()
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val () = MlMatrix.validateTarget1d (n, y)
      val minSafe = Int.max (4, 2 * Vector.length cv)
      val rows = sampleParamRows (paramDists, nCandidates, seed)
    in
      halvingRun {
        candidates = rows,
        nSamples = n,
        minSafe = minSafe,
        factor = factor,
        minResources = minResources,
        yOpt = NONE,
        cv = cv,
        evalCand = fn cvR => evalRegCandidate (buildEstimator, x, y, sampleWeight, cvR, scorer),
        seed = seed
      }
    end

  (* ---- Bayesian Hyperparameter Optimization (Sobol + GP Matern-5/2 ARD + L-BFGS-B) ---- *)

  datatype param_encoder =
      EncFixed of param_value
    | EncChoice of param_value vector
    | EncInt of int * int
    | EncUniform of real * real
    | EncLogUniform of real * real

  type param_space = {
    specs : (string * param_encoder) list,
    dim : int,
    isChoiceDim : bool vector
  }

  fun buildParamSpace (paramDists : (string * param_dist) list) : param_space =
    let
      fun pushBool (0, _, acc) = acc
        | pushBool (k, b, acc) = pushBool (k - 1, b, b :: acc)
      fun loop ([], dAcc, accRev, maskRev) =
            {specs = List.rev accRev, dim = dAcc, isChoiceDim = Vector.fromList (List.rev maskRev)}
        | loop ((nm, dist) :: rest, dAcc, accRev, maskRev) =
            (case dist of
               Choice [v] => loop (rest, dAcc, (nm, EncFixed v) :: accRev, maskRev)
             | Choice vs =>
                 let
                   val vvec = Vector.fromList vs
                   val k = Vector.length vvec
                 in
                   loop (rest, dAcc + k, (nm, EncChoice vvec) :: accRev, pushBool (k, true, maskRev))
                 end
             | IntRange (lo, hi) =>
                 if lo = hi then loop (rest, dAcc, (nm, EncFixed (ParamInt lo)) :: accRev, maskRev)
                 else loop (rest, dAcc + 1, (nm, EncInt (lo, hi)) :: accRev, false :: maskRev)
             | Uniform (lo, hi) =>
                 if Real.== (lo, hi) then loop (rest, dAcc, (nm, EncFixed (ParamReal lo)) :: accRev, maskRev)
                 else loop (rest, dAcc + 1, (nm, EncUniform (lo, hi)) :: accRev, false :: maskRev)
             | LogUniform (lo, hi) =>
                 if Real.== (lo, hi) then loop (rest, dAcc, (nm, EncFixed (ParamReal lo)) :: accRev, maskRev)
                 else loop (rest, dAcc + 1, (nm, EncLogUniform (lo, hi)) :: accRev, false :: maskRev))
    in
      loop (paramDists, 0, [], [])
    end

  (* Decodes a `[0, 1]^d` vector into a concrete `param_row` and its canonical `[0, 1]^d` encoding. *)
  fun decodeAndCanonicalize (space : param_space, uVec : RealVector.vector)
      : param_row * RealVector.vector =
    let
      val d = #dim space
      val canon = RealArray.array (d, 0.0)
      fun lp ([], _, accRev) = (List.rev accRev, RealArray.vector canon)
        | lp ((nm, enc) :: rest, off, accRev) =
            case enc of
              EncFixed v => lp (rest, off, (nm, v) :: accRev)
            | EncChoice vs =>
                let
                  val k = Vector.length vs
                  fun argmax (j, bestJ, bestV) =
                    if j >= k then bestJ
                    else
                      let val v = RealVector.sub (uVec, off + j)
                      in if v > bestV then argmax (j + 1, j, v) else argmax (j + 1, bestJ, bestV) end
                  val jStar = argmax (1, 0, RealVector.sub (uVec, off))
                  fun setHot j =
                    if j >= k then ()
                    else (RealArray.update (canon, off + j, if j = jStar then 1.0 else 0.0);
                          setHot (j + 1))
                in
                  setHot 0;
                  lp (rest, off + k, (nm, Vector.sub (vs, jStar)) :: accRev)
                end
            | EncInt (lo, hi) =>
                let
                  val u = clamp (RealVector.sub (uVec, off), 0.0, 1.0)
                  val loR = Real.fromInt lo
                  val hiR = Real.fromInt hi
                  val spanReal = hiR - loR + 1.0
                  val raw = Real.floor (clamp (loR + u * spanReal, loR, hiR))
                  val iv = Int.max (lo, Int.min (hi, raw))
                  val uCanon = ((Real.fromInt iv - loR) + 0.5) / spanReal
                in
                  RealArray.update (canon, off, uCanon);
                  lp (rest, off + 1, (nm, ParamInt iv) :: accRev)
                end
            | EncUniform (lo, hi) =>
                let
                  val u = clamp (RealVector.sub (uVec, off), 0.0, 1.0)
                in
                  RealArray.update (canon, off, u);
                  lp (rest, off + 1, (nm, ParamReal (clamp (lo * (1.0 - u) + hi * u, lo, hi))) :: accRev)
                end
            | EncLogUniform (lo, hi) =>
                let
                  val u = clamp (RealVector.sub (uVec, off), 0.0, 1.0)
                  val lnLo = Math.ln lo
                  val lnHi = Math.ln hi
                in
                  RealArray.update (canon, off, u);
                  lp (rest, off + 1, (nm, ParamReal (Math.exp (lnLo + u * (lnHi - lnLo)))) :: accRev)
                end
    in
      lp (#specs space, 0, [])
    end

  (* Deterministic scrambled Sobol (d <= 20) + Halton fallback (d > 20) over [0, 1)^d. *)
  local
    (* Primitive polynomials (s, a, [m_1, ..., m_s]) for Sobol dimensions 1..19 (dim 0 is van der Corput). *)
    val sobolSpecs : (int * word * word list) vector = Vector.fromList [
      (1, 0w0, [0w1]),
      (2, 0w1, [0w1, 0w3]),
      (3, 0w1, [0w1, 0w3, 0w1]),
      (3, 0w2, [0w1, 0w1, 0w5]),
      (4, 0w1, [0w1, 0w3, 0w5, 0w15]),
      (4, 0w4, [0w1, 0w1, 0w7, 0w11]),
      (5, 0w2, [0w1, 0w3, 0w7, 0w5, 0w7]),
      (5, 0w4, [0w1, 0w3, 0w3, 0w9, 0w9]),
      (5, 0w7, [0w1, 0w1, 0w5, 0w15, 0w17]),
      (5, 0w11, [0w1, 0w1, 0w3, 0w13, 0w19]),
      (5, 0w13, [0w1, 0w3, 0w1, 0w11, 0w29]),
      (5, 0w14, [0w1, 0w3, 0w5, 0w1, 0w25]),
      (6, 0w1, [0w1, 0w1, 0w7, 0w3, 0w29, 0w51]),
      (6, 0w13, [0w1, 0w3, 0w7, 0w7, 0w21, 0w3]),
      (6, 0w16, [0w1, 0w1, 0w5, 0w13, 0w3, 0w39]),
      (6, 0w19, [0w1, 0w3, 0w3, 0w1, 0w19, 0w57]),
      (6, 0w22, [0w1, 0w1, 0w1, 0w9, 0w27, 0w33]),
      (6, 0w25, [0w1, 0w3, 0w5, 0w15, 0w11, 0w45]),
      (7, 0w1, [0w1, 0w1, 0w3, 0w11, 0w23, 0w41, 0w77])
    ]

    val haltonPrimes : int vector = Vector.fromList [
      2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71,
      73, 79, 83, 89, 97, 101, 103, 107, 109, 113, 127, 131, 137, 139, 149, 151
    ]

    fun buildSobolDir (dimIdx : int) : Word32.word vector =
      let
        val dirs = Array.array (32, 0w0 : Word32.word)
      in
        if dimIdx = 0 then
          let
            fun lp i =
              if i >= 32 then Array.vector dirs
              else
                (Array.update (dirs, i, Word32.<< (0w1, Word.fromInt (31 - i)));
                 lp (i + 1))
          in
            lp 0
          end
        else
          let
            val (s, a, ms) = Vector.sub (sobolSpecs, dimIdx - 1)
            val mArr = Vector.fromList ms
            fun init i =
              if i >= s then ()
              else
                let
                  val mk = Word32.fromLargeInt (Word.toLargeInt (Vector.sub (mArr, i)))
                  val vi = Word32.<< (mk, Word.fromInt (31 - i))
                in
                  Array.update (dirs, i, vi);
                  init (i + 1)
                end
            val () = init 0
            fun fill i =
              if i >= 32 then Array.vector dirs
              else
                let
                  val vis = Array.sub (dirs, i - s)
                  val base = Word32.xorb (vis, Word32.>> (vis, Word.fromInt s))
                  fun terms (k, acc) =
                    if k >= s then acc
                    else
                      let
                        val bit = Word.andb (Word.>> (a, Word.fromInt (s - 1 - k)), 0w1)
                      in
                        if bit = 0w0 then terms (k + 1, acc)
                        else terms (k + 1, Word32.xorb (acc, Array.sub (dirs, i - k)))
                      end
                in
                  Array.update (dirs, i, terms (1, base));
                  fill (i + 1)
                end
          in
            fill s
          end
      end

    fun haltonVal (idx : int, base : int) : real =
      let
        val db = Real.fromInt base
        fun lp (n, f, acc) =
          if n <= 0 then acc
          else
            let val f' = f / db
            in lp (n div base, f', acc + f' * Real.fromInt (n mod base)) end
      in
        lp (idx, 1.0, 0.0)
      end

    fun rightmostZeroBit (n : int) : int =
      let
        fun lp (v, bit) =
          if v mod 2 = 0 then bit
          else lp (v div 2, bit + 1)
      in
        lp (n, 0)
      end
  in
    fun makeCandidateGenerator (d : int, seed : Word64.word) : int -> RealVector.vector =
      let
        val g0 = Random.fromSeed seed
        val (shifts, g1) =
          let
            fun lp (j, g, acc) =
              if j >= d then (Vector.fromList (List.rev acc), g)
              else
                let val (u, g') = Random.real g
                in lp (j + 1, g', u :: acc) end
          in
            lp (0, g0, [])
          end
        val _ = g1
        val nSobol = Int.min (d, 20)
        val dirCols = Vector.tabulate (nSobol, buildSobolDir)
        val state = Array.array (nSobol, 0w0 : Word32.word)
        val lastIdx = ref 0
        val scale = 1.0 / 4294967296.0
      in
        fn (step : int) =>
          let
            val cur = !lastIdx
            fun advance k =
              if k >= step then ()
              else
                let
                  val c = Int.min (31, rightmostZeroBit k)
                  fun upd j =
                    if j >= nSobol then ()
                    else
                      let
                        val vj = Vector.sub (Vector.sub (dirCols, j), c)
                      in
                        Array.update (state, j, Word32.xorb (Array.sub (state, j), vj));
                        upd (j + 1)
                      end
                in
                  upd 0;
                  advance (k + 1)
                end
            val () = advance cur
            val () = lastIdx := step
          in
            RealVector.tabulate (d, fn j =>
              let
                val raw =
                  if j < nSobol then
                    Real.fromLargeInt (Word32.toLargeInt (Array.sub (state, j))) * scale
                  else
                    let
                      val p = Vector.sub (haltonPrimes, (j - nSobol) mod Vector.length haltonPrimes)
                    in
                      haltonVal (step + 1, p)
                    end
                val shifted = raw + Vector.sub (shifts, j)
              in
                if shifted >= 1.0 then shifted - 1.0 else shifted
              end)
          end
      end
  end

  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  datatype acq_surrogate =
      SurrogateConst of real
    | SurrogateGp of {
        xTrain : RealVector.vector,
        nTrain : int,
        dim : int,
        alpha : RealVector.vector,
        kInv : RealVector.vector,
        constVal : real,
        invLenSq : RealVector.vector,
        yMean : real,
        yStd : real,
        fBest : real
      }

  fun buildSurrogate (xMat : Tensor.f64, yVec : Tensor.f64, d : int, seed : Word64.word)
      : acq_surrogate =
    let
      val n = Tensor.dim (xMat, 0)
    in
      if n <= 0 then SurrogateConst 0.0
      else
        let
          val yRv = Tensor.toRealVector (Tensor.contiguous yVec)
          fun maxY (i, mx) =
            if i >= n then mx else maxY (i + 1, Real.max (mx, RealVector.sub (yRv, i)))
          val fBest = maxY (1, RealVector.sub (yRv, 0))
        in
          if n < 2 orelse d <= 0 then SurrogateConst fBest
          else
            let
              (* Use isotropic Matern-5/2 while n < 2*d to avoid underdetermined ARD MLE
                 boundary degeneracies, switching to full ARD once enough points exist. *)
              val lsDim = if d > 1 andalso n < 2 * d then 1 else d
              val ker = MlGp.Sum (
                MlGp.Product (
                  MlGp.Constant {constantValue = 1.0, bounds = SOME (1.0e~3, 1.0e3)},
                  MlGp.Matern {
                    nu = 2.5,
                    lengthScale = Tensor.ones TensorDtype.f64 [lsDim],
                    bounds = SOME (1.0e~2, 10.0)
                  }
                ),
                MlGp.White {noiseLevel = 1.0e~4, bounds = SOME (1.0e~8, 1.0)}
              )
              val fittedOpt =
                SOME (MlGp.fitGpr {
                  kernel = ker,
                  alpha = 1.0e~6,
                  nRestartsOptimizer = 2,
                  normalizeY = true,
                  seed = seed
                } (xMat, yVec))
                handle MlError.MlError _ =>
                  (SOME (MlGp.fitGpr {
                     kernel = ker,
                     alpha = 1.0e~3,
                     nRestartsOptimizer = 0,
                     normalizeY = true,
                     seed = seed
                   } (xMat, yVec))
                   handle MlError.MlError _ => NONE)
            in
              case fittedOpt of
                NONE => SurrogateConst fBest
              | SOME gp =>
                  let
                    val info = MlGp.gprInfo gp
                    val (constVal, lsTen) =
                      case #kernel info of
                        MlGp.Sum (MlGp.Product (MlGp.Constant {constantValue, ...},
                                                MlGp.Matern {lengthScale, ...}),
                                  MlGp.White _) =>
                          (constantValue, lengthScale)
                      | _ => (1.0, Tensor.ones TensorDtype.f64 [lsDim])
                    val lsRv = Tensor.toRealVector (Tensor.contiguous lsTen)
                    val lsLen = RealVector.length lsRv
                    val invLenSq = RealVector.tabulate (d, fn j =>
                      let
                        val l = Real.max (1.0e~6, RealVector.sub (lsRv, if lsLen = 1 then 0 else j))
                      in
                        1.0 / (l * l)
                      end)
                    val kInvOpt =
                      SOME (Lapack.choleskyInv {uplo = Lapack.Lower} (#choleskyL info))
                      handle MathError.Error _ => NONE
                           | TensorError.TensorError _ => NONE
                  in
                    case kInvOpt of
                      NONE => SurrogateConst fBest
                    | SOME kInvTen =>
                        SurrogateGp {
                          xTrain = Tensor.toRealVector (Tensor.contiguous (#xTrain info)),
                          nTrain = n,
                          dim = d,
                          alpha = Tensor.toRealVector (Tensor.contiguous (#alpha info)),
                          kInv = Tensor.toRealVector (Tensor.contiguous kInvTen),
                          constVal = constVal,
                          invLenSq = invLenSq,
                          yMean = #yMean info,
                          yStd = #yStd info,
                          fBest = fBest
                        }
                  end
            end
        end
    end

  fun evalAcqAndGrad (sur : acq_surrogate, acq : acquisition, uRv : RealVector.vector)
      : real * RealVector.vector =
    case sur of
      SurrogateConst _ =>
        (0.0, RealVector.tabulate (RealVector.length uRv, fn _ => 0.0))
    | SurrogateGp {xTrain, nTrain, dim, alpha, kInv, constVal,
                   invLenSq, yMean, yStd, fBest} =>
        let
          val sqrt5 = Math.sqrt 5.0
          val kVec = RealArray.array (nTrain, 0.0)
          val gMuArr = RealArray.array (dim, 0.0)
          val dKMat = RealArray.array (nTrain * dim, 0.0)

          fun trainLp i =
            if i >= nTrain then ()
            else
              let
                val xBase = i * dim
                fun r2Lp (j, acc) =
                  if j >= dim then acc
                  else
                    let
                      val diff = RealVector.sub (uRv, j) - RealVector.sub (xTrain, xBase + j)
                    in
                      r2Lp (j + 1, acc + diff * diff * RealVector.sub (invLenSq, j))
                    end
                val r2 = r2Lp (0, 0.0)
                val r = if r2 > 0.0 then Math.sqrt r2 else 0.0
                val z = sqrt5 * r
                val ez = Math.exp (~z)
                val ki = constVal * (1.0 + z + (1.0 / 3.0) * z * z) * ez
                val fac = ~ (5.0 / 3.0) * constVal * (1.0 + z) * ez
                val ai = RealVector.sub (alpha, i)
                fun derivLp j =
                  if j >= dim then ()
                  else
                    let
                      val diff = RealVector.sub (uRv, j) - RealVector.sub (xTrain, xBase + j)
                      val dkij = fac * diff * RealVector.sub (invLenSq, j)
                    in
                      RealArray.update (dKMat, xBase + j, dkij);
                      RealArray.update (gMuArr, j, RealArray.sub (gMuArr, j) + ai * dkij);
                      derivLp (j + 1)
                    end
              in
                RealArray.update (kVec, i, ki);
                derivLp 0;
                trainLp (i + 1)
              end
          val () = trainLp 0

          (* beta = K^{-1} k_*, muNorm = alpha . k_*, varNorm = c - k_* . beta (latent f variance) *)
          val beta = RealArray.array (nTrain, 0.0)
          fun betaLp (i, muAcc, kbAcc) =
            if i >= nTrain then (muAcc, kbAcc)
            else
              let
                val rowBase = i * nTrain
                fun dotRow (j, s) =
                  if j >= nTrain then s
                  else dotRow (j + 1, s + RealVector.sub (kInv, rowBase + j) * RealArray.sub (kVec, j))
                val bi = dotRow (0, 0.0)
                val ki = RealArray.sub (kVec, i)
              in
                RealArray.update (beta, i, bi);
                betaLp (i + 1, muAcc + RealVector.sub (alpha, i) * ki, kbAcc + ki * bi)
              end
          val (muNorm, quadForm) = betaLp (0, 0.0, 0.0)
          val mu = yMean + yStd * muNorm
          val varNorm = Real.max (0.0, constVal - quadForm)
          val sigma = yStd * Math.sqrt varNorm
          val gradMu = RealVector.tabulate (dim, fn j => yStd * RealArray.sub (gMuArr, j))
        in
          if sigma <= 1.0e~12 * yStd orelse sigma <= 0.0 then
            case acq of
              AcqUcb _ => (mu, gradMu)
            | AcqEi =>
                let
                  val xi = 0.01 * yStd
                  val diff = mu - fBest - xi
                in
                  if diff > 0.0 then (diff, gradMu)
                  else (0.0, RealVector.tabulate (dim, fn _ => 0.0))
                end
            | AcqPi =>
                let
                  val xi = 0.01 * yStd
                  val diff = mu - fBest - xi
                in
                  (if diff > 0.0 then 1.0 else 0.0, RealVector.tabulate (dim, fn _ => 0.0))
                end
          else
            let
              val sigmaInvScale = ~ (yStd * yStd) / sigma
              val gradSigma = RealVector.tabulate (dim, fn j =>
                let
                  fun sumI (i, acc) =
                    if i >= nTrain then acc
                    else
                      sumI (i + 1, acc + RealArray.sub (beta, i) * RealArray.sub (dKMat, i * dim + j))
                in
                  sigmaInvScale * sumI (0, 0.0)
                end)
            in
              case acq of
                AcqUcb kappa =>
                  let
                    val valUcb = mu + kappa * sigma
                    val gUcb = RealVector.tabulate (dim, fn j =>
                      RealVector.sub (gradMu, j) + kappa * RealVector.sub (gradSigma, j))
                  in
                    (valUcb, gUcb)
                  end
              | AcqEi =>
                  let
                    val xi = 0.01 * yStd
                    val diff = mu - fBest - xi
                    val z = diff / sigma
                  in
                    if not (Real.isFinite z) then
                      if diff > 0.0 then (diff, gradMu)
                      else (0.0, RealVector.tabulate (dim, fn _ => 0.0))
                    else
                      let
                        val cdfZ = Dist.cdf stdNormal z
                        val pdfZ = Dist.pdf stdNormal z
                        val valEi = Real.max (0.0, diff * cdfZ + sigma * pdfZ)
                        val gEi = RealVector.tabulate (dim, fn j =>
                          cdfZ * RealVector.sub (gradMu, j) + pdfZ * RealVector.sub (gradSigma, j))
                      in
                        (valEi, gEi)
                      end
                  end
              | AcqPi =>
                  let
                    val xi = 0.01 * yStd
                    val diff = mu - fBest - xi
                    val z = diff / sigma
                  in
                    if not (Real.isFinite z) then
                      (if diff > 0.0 then 1.0 else 0.0, RealVector.tabulate (dim, fn _ => 0.0))
                    else
                      let
                        val cdfZ = Dist.cdf stdNormal z
                        val pdfZ = Dist.pdf stdNormal z
                        val w = pdfZ / sigma
                        val gPi = RealVector.tabulate (dim, fn j =>
                          w * (RealVector.sub (gradMu, j) - z * RealVector.sub (gradSigma, j)))
                      in
                        (cdfZ, gPi)
                      end
                  end
            end
        end

  fun proposeNextPoint (sur : acq_surrogate, acq : acquisition, space : param_space,
                        evaluated : param_row list, candGen : int -> RealVector.vector,
                        sobolStepRef : int ref, iterSeed : Word64.word) : RealVector.vector * param_row =
    let
      val d = #dim space
    in
      if d = 0 then
        let val (p, c) = decodeAndCanonicalize (space, RealVector.fromList [])
        in (c, p) end
      else
        let
          val nSobolCands = 192
          val nRandCands = 64
          val s0 = !sobolStepRef
          val sobolCands = List.tabulate (nSobolCands, fn k => candGen (s0 + k + 1))
          val () = sobolStepRef := s0 + nSobolCands
          val randCands =
            let
              val g0 = Random.fromSeed iterSeed
              fun draw (i, g, acc) =
                if i >= nRandCands then List.rev acc
                else
                  let
                    fun vec (j, gCur, vAcc) =
                      if j >= d then (RealVector.fromList (List.rev vAcc), gCur)
                      else
                        let val (u, gNext) = Random.real gCur
                        in vec (j + 1, gNext, u :: vAcc) end
                    val (rv, g') = vec (0, g, [])
                  in
                    draw (i + 1, g', rv :: acc)
                  end
            in
              draw (0, g0, [])
            end
          val allCands = sobolCands @ randCands
          (* Evaluate candidates on the canonical parameter manifold where the GP was fit
             so one-hot categorical coordinates sit on {0, 1} corners rather than off-simplex. *)
          val scoredCands = List.map (fn u =>
            let
              val (_, uc) = decodeAndCanonicalize (space, u)
              val (v, _) = evalAcqAndGrad (sur, acq, uc)
            in
              (uc, v)
            end) allCands
          val sortedCands = ListSort.sort (fn ((_, v1), (_, v2)) => compareScoreDesc (v1, v2)) scoredCands

          (* Refine top 5 starting candidates with box-constrained TensorOptimize.lbfgsB,
             pinning one-hot categorical dimensions to their canonical {0, 1} values. *)
          val isChoice = #isChoiceDim space
          val hasFreeDim = Vector.exists (fn isC => not isC) isChoice
          val nStarts = Int.min (5, List.length sortedCands)
          val topStarts = List.take (sortedCands, nStarts)

          fun refineStart (uInit : RealVector.vector, vInit : real) : RealVector.vector * real =
            if not hasFreeDim then
              (uInit, vInit)
            else
              let
                val loVec = Vector.tabulate (d, fn j =>
                  if Vector.sub (isChoice, j) then SOME (RealVector.sub (uInit, j)) else SOME 0.0)
                val hiVec = Vector.tabulate (d, fn j =>
                  if Vector.sub (isChoice, j) then SOME (RealVector.sub (uInit, j)) else SOME 1.0)
                val cacheRef : (RealVector.vector * real * RealVector.vector) option ref = ref NONE
                fun sameV (a, b) =
                  let
                    fun lp j = if j >= d then true
                      else if Real.== (RealVector.sub (a, j), RealVector.sub (b, j)) then lp (j + 1)
                      else false
                  in lp 0 end
                fun evalNeg (t : Tensor.f64) : real * RealVector.vector =
                  let
                    val rv = Tensor.toRealVector (Tensor.contiguous t)
                  in
                    case !cacheRef of
                      SOME (pr, po, pg) => if sameV (pr, rv) then (po, pg) else
                        let
                          val (v, g) = evalAcqAndGrad (sur, acq, rv)
                          val obj = ~v
                          val ng = RealVector.map ~ g
                        in cacheRef := SOME (rv, obj, ng); (obj, ng) end
                    | NONE =>
                        let
                          val (v, g) = evalAcqAndGrad (sur, acq, rv)
                          val obj = ~v
                          val ng = RealVector.map ~ g
                        in cacheRef := SOME (rv, obj, ng); (obj, ng) end
                  end
                val optRes =
                  SOME (TensorOptimize.lbfgsB {
                    objective = fn t => #1 (evalNeg t),
                    grad = fn t => Tensor.fromRealVector ([d], #2 (evalNeg t)),
                    initial = Tensor.fromRealVector ([d], uInit),
                    lower = loVec,
                    upper = hiVec,
                    historySize = 8,
                    gradTol = 1.0e~6,
                    stepTol = 1.0e~9,
                    maxIter = 40
                  })
                  handle MathError.Error _ => NONE
                       | TensorError.TensorError _ => NONE
              in
                case optRes of
                  NONE => (uInit, vInit)
                | SOME r =>
                    let
                      val uOpt = Tensor.toRealVector (Tensor.contiguous (#params r))
                      val (_, uOptC) = decodeAndCanonicalize (space, uOpt)
                      val (vOpt, _) = evalAcqAndGrad (sur, acq, uOptC)
                    in
                      if Real.isFinite vOpt andalso vOpt >= vInit then (uOptC, vOpt)
                      else (uInit, vInit)
                    end
              end

          val refined = List.map refineStart topStarts
          val pool = ListSort.sort (fn ((_, v1), (_, v2)) => compareScoreDesc (v1, v2))
                       (refined @ sortedCands)

          (* Prefer the highest-acquisition candidate not yet evaluated *)
          fun pickUnseen [] =
                let val (uBest, _) = List.hd pool
                in decodeAndCanonicalize (space, uBest) end
            | pickUnseen ((u, _) :: rest) =
                let val (row, canon) = decodeAndCanonicalize (space, u)
                in
                  if List.exists (fn prev => sameParamRow (prev, row)) evaluated then
                    pickUnseen rest
                  else
                    (row, canon)
                end
          val (chosenRow, chosenCanon) = pickUnseen pool
        in
          (chosenCanon, chosenRow)
        end
    end

  fun bayesSearchCore {
      paramDists : (string * param_dist) list,
      nIter : int,
      nInitialPoints : int,
      acq : acquisition,
      evalCand : param_row -> {params : param_row, meanScore : real, stdScore : real},
      seed : Word64.word
    } : hpo_result =
    let
      val () = validateParamDists paramDists
      val () =
        if nIter < 1 then
          MlError.fail (MlError.InvalidConfig, "nIter must be >= 1")
        else if nIter > maxSearchEvals then
          MlError.fail (MlError.LimitExceeded, "nIter exceeds search evaluation limit")
        else if nInitialPoints < 1 then
          MlError.fail (MlError.InvalidConfig, "nInitialPoints must be >= 1")
        else
          (case acq of
             AcqUcb kappa =>
               if not (Real.isFinite kappa) orelse kappa < 0.0 then
                 MlError.fail (MlError.InvalidConfig, "AcqUcb kappa must be finite and >= 0.0")
               else ()
           | _ => ())
      val space = buildParamSpace paramDists
      val d = #dim space
      val nInit = Int.min (nIter, nInitialPoints)
      val candGen = makeCandidateGenerator (d, seed)
      val sobolStepRef = ref 0

      fun filterFiniteObs (xsRev : RealVector.vector list, ysRev : real list)
          : RealVector.vector list * real list =
        let
          fun lp ([], [], fx, fy) = (fx, fy)
            | lp (x :: xr, y :: yr, fx, fy) =
                if Real.isFinite y then lp (xr, yr, x :: fx, y :: fy)
                else lp (xr, yr, fx, fy)
            | lp _ = ([], [])
        in
          lp (xsRev, ysRev, [], [])
        end

      fun stepLoop (t : int, evalsRev : {params : param_row, meanScore : real, stdScore : real} list,
                    xRowsRev : RealVector.vector list, yScoresRev : real list) =
        if t >= nIter then
          buildRankedResult (List.rev evalsRev)
        else
          let
            val (canonU, row) =
              if t < nInit then
                let
                  val s = !sobolStepRef + 1
                  val () = sobolStepRef := s
                  val uRaw = candGen s
                  val (p, c) = decodeAndCanonicalize (space, uRaw)
                in
                  (c, p)
                end
              else
                let
                  val (finXs, finYs) = filterFiniteObs (xRowsRev, yScoresRev)
                  val nObs = List.length finYs
                  val sur =
                    if nObs < 2 orelse d = 0 then
                      (case finYs of
                         [] => SurrogateConst 0.0
                       | y0 :: ys => SurrogateConst (List.foldl Real.max y0 ys))
                    else
                      let
                        val xObsMat = Tensor.fromRealVector ([nObs, d], RealVector.concat finXs)
                        val yObsVec = Tensor.fromList TensorDtype.f64 ([nObs], finYs)
                      in
                        buildSurrogate (xObsMat, yObsVec, d, seed + Word64.fromInt (t * 1009 + 31))
                      end
                  val seenRows = List.map #params evalsRev
                in
                  proposeNextPoint (sur, acq, space, seenRows, candGen, sobolStepRef,
                    seed + Word64.fromInt (t * 2027 + 7))
                end
            val ev = evalCand row
          in
            stepLoop (t + 1, ev :: evalsRev, canonU :: xRowsRev, (#meanScore ev) :: yScoresRev)
          end
    in
      stepLoop (0, [], [], [])
    end

  fun bayesSearchClass {buildEstimator, paramDists, nIter, nInitialPoints, acq,
                        x, y, sampleWeight, cv, scorer, seed} =
    let
      val _ = MlMatrix.validateDense2d {allowNaN = true} x
      val n = Tensor.dim (x, 0)
      val _ = MlMatrix.validateLabels (n, y)
    in
      bayesSearchCore {
        paramDists = paramDists,
        nIter = nIter,
        nInitialPoints = nInitialPoints,
        acq = acq,
        evalCand = evalClassCandidate (buildEstimator, x, y, sampleWeight, cv, scorer),
        seed = seed
      }
    end

  fun bayesSearchReg {buildEstimator, paramDists, nIter, nInitialPoints, acq,
                      x, y, sampleWeight, cv, scorer, seed} =
    let
      val _ = MlMatrix.validateDense2d {allowNaN = true} x
      val n = Tensor.dim (x, 0)
      val () = MlMatrix.validateTarget1d (n, y)
    in
      bayesSearchCore {
        paramDists = paramDists,
        nIter = nIter,
        nInitialPoints = nInitialPoints,
        acq = acq,
        evalCand = evalRegCandidate (buildEstimator, x, y, sampleWeight, cv, scorer),
        seed = seed
      }
    end
end
