(* Preprocessing transformers for scaling, non-linear power/quantile maps,
   polynomial/spline basis expansion, categorical/ordinal/target encoding,
   discretization, and univariate/k-NN/iterative MICE imputation.

   Implements: ML_PREPROC *)
structure MlPreproc :> ML_PREPROC =
struct
  datatype norm_type = NormL1 | NormL2 | NormMax
  datatype power_method = YeoJohnson | BoxCox
  datatype impute_strategy =
      ImputeMean
    | ImputeMedian
    | ImputeMostFrequent
    | ImputeConstant of real

  (* ---- Model Representations ---- *)

  type standard_scaler = {
    mean : Tensor.f64,
    scale : Tensor.f64,
    nFeatures : int
  }

  type min_max_scaler = {
    scale : Tensor.f64,
    minOffset : Tensor.f64,
    dataMin : Tensor.f64,
    dataMax : Tensor.f64,
    nFeatures : int
  }

  type robust_scaler = {
    center : Tensor.f64,
    scale : Tensor.f64,
    nFeatures : int
  }

  type max_abs_scaler = {
    scale : Tensor.f64,
    maxAbs : Tensor.f64,
    nFeatures : int
  }

  type normalizer = {
    norm : norm_type,
    nFeatures : int
  }

  type quantile_transformer = {
    quantiles : Tensor.f64,
    references : Tensor.f64,
    outputDistribution : string,
    nFeatures : int,
    nLandmarks : int
  }

  type power_transformer = {
    lambdas : Tensor.f64,
    mean : Tensor.f64,
    scale : Tensor.f64,
    method : power_method,
    standardize : bool,
    nFeatures : int
  }

  type binarizer = {
    threshold : real,
    nFeatures : int
  }

  type polynomial_features = {
    powers : Tensor.i64,
    nInputFeatures : int,
    nOutputFeatures : int,
    degree : int,
    interactionOnly : bool,
    includeBias : bool
  }

  type spline_transformer = {
    knots : Tensor.f64,
    degree : int,
    nKnots : int,
    extrapolation : string,
    nFeatures : int,
    nFeaturesOut : int
  }

  type label_encoder = {
    classes : string vector
  }

  type one_hot_encoder = {
    categories : Tensor.f64 vector,
    handleUnknown : string,
    nFeatures : int,
    nFeaturesOut : int
  }

  type ordinal_encoder = {
    categories : Tensor.f64 vector,
    handleUnknown : string,
    unknownValue : real option,
    nFeatures : int
  }

  type target_encoder = {
    categories : Tensor.f64 vector,
    encodings : Tensor.f64 vector,
    targetMeans : Tensor.f64,
    nFeatures : int,
    nTargets : int
  }

  type kbins_discretizer = {
    binEdges : Tensor.f64 vector,
    encode : string,
    nFeatures : int
  }

  type simple_imputer = {
    statistics : Tensor.f64,
    nFeatures : int
  }

  type knn_imputer = {
    xTrain : Tensor.f64,
    nTrain : int,
    nFeatures : int,
    nNeighbors : int,
    weights : MlNeighbors.weight_mode
  }

  type iterative_step = {
    col : int,
    otherCols : int vector,
    model : MlLinear.ridge_model
  }

  type iterative_imputer = {
    initImputer : simple_imputer,
    steps : iterative_step vector,
    nFeatures : int
  }

  (* ---- Default Configurations ---- *)

  val defaultStandardScalerConfig = {withMean = true, withStd = true}
  val defaultMinMaxScalerConfig = {featureRange = (0.0, 1.0)}
  val defaultRobustScalerConfig = {withCentering = true, withScaling = true, quantileRange = (25.0, 75.0)}
  val defaultQuantileConfig : {nQuantiles : int, outputDistribution : string, seed : Word64.word} =
    {nQuantiles = 1000, outputDistribution = "uniform", seed = 0w42}
  val defaultPowerConfig = {method = YeoJohnson, standardize = true}
  val defaultPolynomialConfig = {degree = 2, interactionOnly = false, includeBias = true}
  val defaultSplineConfig = {nKnots = 5, degree = 3, knots = "uniform", extrapolation = "constant"}
  val defaultTargetEncoderConfig : {cv : int, smooth : real option, seed : Word64.word} =
    {cv = 5, smooth = NONE, seed = 0w42}
  val defaultKBinsConfig = {nBins = 5, strategy = "quantile", encode = "onehot-dense"}
  val defaultKnnImputerConfig = {nNeighbors = 5, weights = MlNeighbors.UniformWeights}
  val defaultIterativeImputerConfig = {maxIter = 10, tol = 1.0e~3, initialStrategy = ImputeMean, alpha = 1.0e~3}

  (* ---- Internal Validation & Math Helpers ---- *)

  val sqrtTwo = Math.sqrt 2.0

  fun normZero (x : real) : real =
    if Real.== (x, 0.0) then 0.0 else x

  fun checkDenseBytes (name : string, rows : int, cols : int) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols), IntInf.fromInt 8)
    in
      if IntInf.> (bytes, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded, name ^ " exceeds maxBytes")
      else
        ()
    end

  fun colMeanStd (get : int -> real, n : int) : real * real * bool =
    let
      val v0 = get 0
      fun bounds (r, lo, hi) =
        if r >= n then (lo, hi)
        else
          let val v = get r
          in bounds (r + 1, Real.min (lo, v), Real.max (hi, v)) end
      val (lo, hi) = bounds (1, v0, v0)
      val rn = Real.fromInt n
    in
      if Real.== (lo, hi) then
        (lo, 1.0, true)
      else if Real.isFinite (hi - lo) then
        let
          fun sumDiff (r, acc) =
            if r >= n then acc else sumDiff (r + 1, acc + (get r - lo))
          val mu = lo + sumDiff (0, 0.0) / rn
          val maxDev = Real.max (Real.abs (hi - mu), Real.abs (lo - mu))
        in
          if maxDev <= 0.0 then (mu, 1.0, true)
          else
            let
              fun sqLp (r, acc) =
                if r >= n then acc
                else let val u = (get r - mu) / maxDev in sqLp (r + 1, acc + u * u) end
              val sd = maxDev * Math.sqrt (sqLp (0, 0.0) / rn)
            in
              (mu, if not (Real.isFinite sd) orelse sd <= 0.0 then 1.0 else sd, false)
            end
        end
      else
        let
          val s = Real.max (Real.abs lo, Real.abs hi)
          fun sumS (r, acc) =
            if r >= n then acc else sumS (r + 1, acc + get r / s)
          val muS = sumS (0, 0.0) / rn
          val mu = s * muS
          fun sqS (r, acc) =
            if r >= n then acc
            else let val d = get r / s - muS in sqS (r + 1, acc + d * d) end
          val sd = s * Math.sqrt (sqS (0, 0.0) / rn)
        in
          (mu, if not (Real.isFinite sd) orelse sd <= 0.0 then 1.0 else sd, false)
        end
    end

  fun validate1dVec (name : string, allowZero : bool, positive : bool, t : Tensor.f64) : RealVector.vector * int =
    let
      val n =
        case Tensor.shape t of
          [k] => k
        | s => MlError.fail (MlError.ShapeMismatch,
                 name ^ " must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if n <= 0 then
          MlError.fail (MlError.EmptyData, name ^ " must be non-empty")
        else if n > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, name ^ " exceeds maxFeatures")
        else
          ()
      val rv = Tensor.toRealVector (Tensor.contiguous t)
      fun check i =
        if i >= n then ()
        else
          let val v = RealVector.sub (rv, i)
          in
            if not (Real.isFinite v) then
              MlError.fail (MlError.NonFiniteInput, name ^ " contains non-finite value")
            else if positive andalso v <= 0.0 then
              MlError.fail (MlError.InvalidInput, name ^ " must be strictly positive")
            else if (not allowZero) andalso Real.== (v, 0.0) then
              MlError.fail (MlError.InvalidInput, name ^ " must be non-zero")
            else
              check (i + 1)
          end
      val () = check 0
    in
      (rv, n)
    end

  fun checkTransformInput (allowNaN : bool, expectedCols : int, x : Tensor.f64) : int * int * RealVector.vector =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = allowNaN} x
      val () =
        if p <> expectedCols then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString expectedCols ^ " features, got " ^ Int.toString p)
        else
          ()
    in
      (n, p, Tensor.toRealVector (Tensor.contiguous x))
    end

  fun extractSortedCol (xv : RealVector.vector, n : int, p : int, col : int) : real array =
    let
      val arr = Array.tabulate (n, fn r => normZero (RealVector.sub (xv, r * p + col)))
      val () = ArraySort.sort Real.compare arr
    in
      arr
    end

  fun linearQuantileSorted (sorted : real array, q : real) : real =
    let
      val n = Array.length sorted
    in
      if n = 1 then Array.sub (sorted, 0)
      else
        let
          val pos = q * Real.fromInt (n - 1)
          val lo = Int.max (0, Int.min (n - 1, Real.floor pos))
          val hi = Int.min (n - 1, lo + 1)
          val frac = pos - Real.fromInt lo
        in
          (1.0 - frac) * Array.sub (sorted, lo) + frac * Array.sub (sorted, hi)
        end
    end

  fun bsearchRealVec (v : RealVector.vector, x : real) : int option =
    let
      val k = normZero x
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            case Real.compare (k, RealVector.sub (v, mid)) of
              EQUAL => SOME mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, RealVector.length v - 1)
    end

  fun uniqueSortedReals (arr : real array) : RealVector.vector =
    let
      val n = Array.length arr
      val () = ArraySort.sort Real.compare arr
      fun collect (i, prevOpt, accRev) =
        if i >= n then List.rev accRev
        else
          let val v = normZero (Array.sub (arr, i))
          in
            case prevOpt of
              NONE => collect (i + 1, SOME v, v :: accRev)
            | SOME prev =>
                if Real.== (v, prev) then collect (i + 1, prevOpt, accRev)
                else collect (i + 1, SOME v, v :: accRev)
          end
    in
      RealVector.fromList (collect (0, NONE, []))
    end

  fun checkSortedCategories (name : string, cats : Tensor.f64 vector) : int * RealVector.vector vector =
    let
      val p = Vector.length cats
      val lim = MlError.defaultLimits
      val () =
        if p <= 0 then MlError.fail (MlError.EmptyData, name ^ ": categories must be non-empty")
        else if p > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, name ^ ": feature count exceeds maxFeatures")
        else ()
      val vecs =
        Vector.tabulate (p, fn j =>
          let
            val t = Vector.sub (cats, j)
            val (rv, k) = validate1dVec (name ^ " category vector", true, false, t)
            fun checkSorted i =
              if i + 1 >= k then ()
              else if RealVector.sub (rv, i) >= RealVector.sub (rv, i + 1) then
                MlError.fail (MlError.InvalidInput,
                  name ^ ": category values must be strictly ascending")
              else
                checkSorted (i + 1)
            val () = checkSorted 0
          in
            rv
          end)
    in
      (p, vecs)
    end

  (* ---- StandardScaler ---- *)

  fun fitStandardScaler ({withMean, withStd} : {withMean : bool, withStd : bool})
                        (x : Tensor.f64) : standard_scaler =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val means = RealArray.array (p, 0.0)
      val scales = RealArray.array (p, 1.0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val (mu, sd, allEq) = colMeanStd (fn r => RealVector.sub (xv, r * p + j), n)
          in
            if withMean then RealArray.update (means, j, mu) else ();
            if withStd andalso not allEq then RealArray.update (scales, j, sd)
            else RealArray.update (scales, j, 1.0);
            fitCol (j + 1)
          end
      val () = fitCol 0
    in
      {
        mean = Tensor.fromRealVector ([p], RealArray.vector means),
        scale = Tensor.fromRealVector ([p], RealArray.vector scales),
        nFeatures = p
      }
    end

  fun transformStandardScaler (m : standard_scaler) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val mv = Tensor.toRealVector (#mean m)
      val sv = Tensor.toRealVector (#scale m)
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   (RealVector.sub (xv, base + j) - RealVector.sub (mv, j)) / RealVector.sub (sv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun inverseTransformStandardScaler (m : standard_scaler) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val mv = Tensor.toRealVector (#mean m)
      val sv = Tensor.toRealVector (#scale m)
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   RealVector.sub (xv, base + j) * RealVector.sub (sv, j) + RealVector.sub (mv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun standardScalerParams (m : standard_scaler) =
    {mean = #mean m, scale = #scale m, nFeatures = #nFeatures m}

  fun fromStandardScalerSpec {mean, scale} : standard_scaler =
    let
      val (mv, p1) = validate1dVec ("StandardScaler mean", true, false, mean)
      val (sv, p2) = validate1dVec ("StandardScaler scale", false, true, scale)
      val () =
        if p1 <> p2 then
          MlError.fail (MlError.ShapeMismatch, "mean and scale lengths do not match")
        else ()
    in
      {
        mean = Tensor.fromRealVector ([p1], mv),
        scale = Tensor.fromRealVector ([p1], sv),
        nFeatures = p1
      }
    end

  (* ---- MinMaxScaler ---- *)

  fun fitMinMaxScaler ({featureRange = (fMin, fMax)} : {featureRange : real * real})
                      (x : Tensor.f64) : min_max_scaler =
    let
      val () =
        if not (Real.isFinite fMin) orelse not (Real.isFinite fMax) orelse fMin >= fMax then
          MlError.fail (MlError.InvalidConfig, "featureRange must be finite with min < max")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val dMinArr = RealArray.array (p, 0.0)
      val dMaxArr = RealArray.array (p, 0.0)
      val scArr = RealArray.array (p, 1.0)
      val offArr = RealArray.array (p, 0.0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val v0 = RealVector.sub (xv, j)
            fun lp (r, lo, hi) =
              if r >= n then (lo, hi)
              else
                let val v = RealVector.sub (xv, r * p + j)
                in lp (r + 1, Real.min (lo, v), Real.max (hi, v)) end
            val (lo, hi) = lp (1, v0, v0)
            val dr = hi - lo
            val fSpan = fMax - fMin
            val sc =
              if Real.== (lo, hi) then 1.0
              else if Real.isFinite dr andalso Real.isFinite fSpan then fSpan / dr
              else
                let
                  val halfDr = 0.5 * hi - 0.5 * lo
                  val halfSpan = 0.5 * fMax - 0.5 * fMin
                in
                  halfSpan / halfDr
                end
            val off = fMin - lo * sc
            val () =
              if not (Real.isFinite sc) orelse sc <= 0.0 orelse not (Real.isFinite off) then
                MlError.fail (MlError.InvalidInput,
                  "MinMaxScaler scale/offset overflowed for feature " ^ Int.toString j)
              else ()
          in
            RealArray.update (dMinArr, j, lo);
            RealArray.update (dMaxArr, j, hi);
            RealArray.update (scArr, j, sc);
            RealArray.update (offArr, j, off);
            fitCol (j + 1)
          end
      val () = fitCol 0
    in
      {
        scale = Tensor.fromRealVector ([p], RealArray.vector scArr),
        minOffset = Tensor.fromRealVector ([p], RealArray.vector offArr),
        dataMin = Tensor.fromRealVector ([p], RealArray.vector dMinArr),
        dataMax = Tensor.fromRealVector ([p], RealArray.vector dMaxArr),
        nFeatures = p
      }
    end

  fun transformMinMaxScaler (m : min_max_scaler) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val sv = Tensor.toRealVector (#scale m)
      val ov = Tensor.toRealVector (#minOffset m)
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   RealVector.sub (xv, base + j) * RealVector.sub (sv, j) + RealVector.sub (ov, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun inverseTransformMinMaxScaler (m : min_max_scaler) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val sv = Tensor.toRealVector (#scale m)
      val ov = Tensor.toRealVector (#minOffset m)
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   (RealVector.sub (xv, base + j) - RealVector.sub (ov, j)) / RealVector.sub (sv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun minMaxScalerParams (m : min_max_scaler) =
    {scale = #scale m, minOffset = #minOffset m, dataMin = #dataMin m, dataMax = #dataMax m}

  fun fromMinMaxScalerSpec {scale, minOffset, dataMin, dataMax} : min_max_scaler =
    let
      val (sv, p1) = validate1dVec ("MinMaxScaler scale", false, true, scale)
      val (ov, p2) = validate1dVec ("MinMaxScaler minOffset", true, false, minOffset)
      val (dlo, p3) = validate1dVec ("MinMaxScaler dataMin", true, false, dataMin)
      val (dhi, p4) = validate1dVec ("MinMaxScaler dataMax", true, false, dataMax)
      val () =
        if p1 <> p2 orelse p1 <> p3 orelse p1 <> p4 then
          MlError.fail (MlError.ShapeMismatch, "MinMaxScaler vector lengths do not match")
        else ()
      fun checkMinMax i =
        if i >= p1 then ()
        else if RealVector.sub (dlo, i) > RealVector.sub (dhi, i) then
          MlError.fail (MlError.InvalidInput, "dataMin exceeds dataMax")
        else checkMinMax (i + 1)
      val () = checkMinMax 0
    in
      {
        scale = Tensor.fromRealVector ([p1], sv),
        minOffset = Tensor.fromRealVector ([p1], ov),
        dataMin = Tensor.fromRealVector ([p1], dlo),
        dataMax = Tensor.fromRealVector ([p1], dhi),
        nFeatures = p1
      }
    end

  (* ---- RobustScaler ---- *)

  fun fitRobustScaler ({withCentering, withScaling, quantileRange = (qLo, qHi)}
                       : {withCentering : bool, withScaling : bool, quantileRange : real * real})
                      (x : Tensor.f64) : robust_scaler =
    let
      val () =
        if not (Real.isFinite qLo) orelse not (Real.isFinite qHi) orelse
           qLo < 0.0 orelse qHi > 100.0 orelse qLo >= qHi then
          MlError.fail (MlError.InvalidConfig, "quantileRange must satisfy 0 <= qLow < qHigh <= 100")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val centArr = RealArray.array (p, 0.0)
      val scArr = RealArray.array (p, 1.0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val sorted = extractSortedCol (xv, n, p, j)
            val c = if withCentering then linearQuantileSorted (sorted, 0.5) else 0.0
            val s =
              if not withScaling then 1.0
              else
                let
                  val hiV = linearQuantileSorted (sorted, qHi / 100.0)
                  val loV = linearQuantileSorted (sorted, qLo / 100.0)
                  val iqr = hiV - loV
                in
                  if not (Real.isFinite iqr) then
                    MlError.fail (MlError.InvalidInput,
                      "RobustScaler quantile range overflowed for feature " ^ Int.toString j)
                  else if iqr <= 0.0 then 1.0
                  else iqr
                end
          in
            RealArray.update (centArr, j, c);
            RealArray.update (scArr, j, s);
            fitCol (j + 1)
          end
      val () = fitCol 0
    in
      {
        center = Tensor.fromRealVector ([p], RealArray.vector centArr),
        scale = Tensor.fromRealVector ([p], RealArray.vector scArr),
        nFeatures = p
      }
    end

  fun transformRobustScaler (m : robust_scaler) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val cv = Tensor.toRealVector (#center m)
      val sv = Tensor.toRealVector (#scale m)
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   (RealVector.sub (xv, base + j) - RealVector.sub (cv, j)) / RealVector.sub (sv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun inverseTransformRobustScaler (m : robust_scaler) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val cv = Tensor.toRealVector (#center m)
      val sv = Tensor.toRealVector (#scale m)
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   RealVector.sub (xv, base + j) * RealVector.sub (sv, j) + RealVector.sub (cv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun robustScalerParams (m : robust_scaler) =
    {center = #center m, scale = #scale m, nFeatures = #nFeatures m}

  fun fromRobustScalerSpec {center, scale} : robust_scaler =
    let
      val (cv, p1) = validate1dVec ("RobustScaler center", true, false, center)
      val (sv, p2) = validate1dVec ("RobustScaler scale", false, true, scale)
      val () =
        if p1 <> p2 then
          MlError.fail (MlError.ShapeMismatch, "center and scale lengths do not match")
        else ()
    in
      {
        center = Tensor.fromRealVector ([p1], cv),
        scale = Tensor.fromRealVector ([p1], sv),
        nFeatures = p1
      }
    end

  (* ---- MaxAbsScaler (Dense + Sparse) ---- *)

  fun fitMaxAbsScaler (d : MlMatrix.design) : max_abs_scaler =
    case d of
      MlMatrix.Dense x =>
        let
          val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
          val xv = Tensor.toRealVector (Tensor.contiguous x)
          val maArr = RealArray.array (p, 0.0)
          val scArr = RealArray.array (p, 1.0)
          fun fitCol j =
            if j >= p then ()
            else
              let
                fun lp (r, mx) =
                  if r >= n then mx
                  else lp (r + 1, Real.max (mx, Real.abs (RealVector.sub (xv, r * p + j))))
                val mx = lp (0, 0.0)
              in
                RealArray.update (maArr, j, mx);
                RealArray.update (scArr, j, if mx <= 0.0 then 1.0 else mx);
                fitCol (j + 1)
              end
          val () = fitCol 0
        in
          {
            scale = Tensor.fromRealVector ([p], RealArray.vector scArr),
            maxAbs = Tensor.fromRealVector ([p], RealArray.vector maArr),
            nFeatures = p
          }
        end
    | MlMatrix.Sparse a0 =>
        let
          val (_, p) = MlMatrix.validateSparse a0
          val a = SparseMat.toCsr a0
          val cols = SparseMat.colIdx a
          val vals = SparseMat.valuesReal a
          val nnz = SparseMat.nnz a
          val maArr = RealArray.array (p, 0.0)
          fun lp k =
            if k >= nnz then ()
            else
              let
                val c = Vector.sub (cols, k)
                val v = Real.abs (RealVector.sub (vals, k))
              in
                if v > RealArray.sub (maArr, c) then RealArray.update (maArr, c, v) else ();
                lp (k + 1)
              end
          val () = lp 0
          val scVec = RealVector.tabulate (p, fn j =>
            let val mx = RealArray.sub (maArr, j)
            in if mx <= 0.0 then 1.0 else mx end)
        in
          {
            scale = Tensor.fromRealVector ([p], scVec),
            maxAbs = Tensor.fromRealVector ([p], RealArray.vector maArr),
            nFeatures = p
          }
        end

  fun scaleDesignCols (m : max_abs_scaler, invert : bool, d : MlMatrix.design) : MlMatrix.design =
    let
      val p = #nFeatures m
      val sv = Tensor.toRealVector (#scale m)
    in
      case d of
        MlMatrix.Dense x =>
          let
            val (n, px, xv) = checkTransformInput (false, p, x)
            val out = RealArray.array (n * px, 0.0)
            fun rowLp r =
              if r >= n then ()
              else
                let
                  val base = r * px
                  fun colLp j =
                    if j >= px then ()
                    else
                      let
                        val v = RealVector.sub (xv, base + j)
                        val s = RealVector.sub (sv, j)
                        val y = if invert then v * s else v / s
                      in
                        RealArray.update (out, base + j, y);
                        colLp (j + 1)
                      end
                in
                  colLp 0;
                  rowLp (r + 1)
                end
            val () = rowLp 0
          in
            MlMatrix.Dense (Tensor.fromRealVector ([n, px], RealArray.vector out))
          end
      | MlMatrix.Sparse a =>
          let
            val (_, px) = MlMatrix.validateSparse a
            val () =
              if px <> p then
                MlError.fail (MlError.ShapeMismatch,
                  "expected " ^ Int.toString p ^ " features, got " ^ Int.toString px)
              else ()
            val mult =
              if invert then #scale m
              else Tensor.fromRealVector ([p], RealVector.tabulate (p, fn j => 1.0 / RealVector.sub (sv, j)))
          in
            MlMatrix.Sparse (SparseMat.scaleCols (a, mult))
          end
    end

  fun transformMaxAbsScaler (m : max_abs_scaler) (d : MlMatrix.design) : MlMatrix.design =
    scaleDesignCols (m, false, d)

  fun inverseTransformMaxAbsScaler (m : max_abs_scaler) (d : MlMatrix.design) : MlMatrix.design =
    scaleDesignCols (m, true, d)

  fun maxAbsScalerParams (m : max_abs_scaler) =
    {scale = #scale m, maxAbs = #maxAbs m, nFeatures = #nFeatures m}

  fun fromMaxAbsScalerSpec {scale, maxAbs} : max_abs_scaler =
    let
      val (sv, p1) = validate1dVec ("MaxAbsScaler scale", false, true, scale)
      val (mv, p2) = validate1dVec ("MaxAbsScaler maxAbs", true, false, maxAbs)
      val () =
        if p1 <> p2 then
          MlError.fail (MlError.ShapeMismatch, "scale and maxAbs lengths do not match")
        else ()
      fun checkNonNeg i =
        if i >= p1 then ()
        else if RealVector.sub (mv, i) < 0.0 then
          MlError.fail (MlError.InvalidInput, "maxAbs must be non-negative")
        else checkNonNeg (i + 1)
      val () = checkNonNeg 0
    in
      {
        scale = Tensor.fromRealVector ([p1], sv),
        maxAbs = Tensor.fromRealVector ([p1], mv),
        nFeatures = p1
      }
    end

  (* ---- Normalizer (Dense + Sparse) ---- *)

  fun normalize (norm : norm_type) (d : MlMatrix.design) : MlMatrix.design =
    case d of
      MlMatrix.Dense x =>
        let
          val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
          val xv = Tensor.toRealVector (Tensor.contiguous x)
          val out = RealArray.array (n * p, 0.0)
          fun rowLp r =
            if r >= n then ()
            else
              let
                val base = r * p
                fun maxLp (j, mx) =
                  if j >= p then mx
                  else maxLp (j + 1, Real.max (mx, Real.abs (RealVector.sub (xv, base + j))))
                val mx = maxLp (0, 0.0)
              in
                if mx <= 0.0 then
                  let
                    fun zeroCol j =
                      if j >= p then ()
                      else (RealArray.update (out, base + j, 0.0); zeroCol (j + 1))
                  in
                    zeroCol 0
                  end
                else
                  let
                    val scaledNorm =
                      case norm of
                        NormL1 =>
                          let
                            fun lp (j, acc) =
                              if j >= p then acc
                              else lp (j + 1, acc + Real.abs (RealVector.sub (xv, base + j) / mx))
                          in lp (0, 0.0) end
                      | NormL2 =>
                          let
                            fun sqLp (j, acc) =
                              if j >= p then Math.sqrt acc
                              else let val u = RealVector.sub (xv, base + j) / mx in sqLp (j + 1, acc + u * u) end
                          in sqLp (0, 0.0) end
                      | NormMax => 1.0
                    fun writeCol j =
                      if j >= p then ()
                      else
                        (RealArray.update (out, base + j, (RealVector.sub (xv, base + j) / mx) / scaledNorm);
                         writeCol (j + 1))
                  in
                    writeCol 0
                  end;
                rowLp (r + 1)
              end
          val () = rowLp 0
        in
          MlMatrix.Dense (Tensor.fromRealVector ([n, p], RealArray.vector out))
        end
    | MlMatrix.Sparse a0 =>
        let
          val (n, p) = MlMatrix.validateSparse a0
          val a = SparseMat.toCsr a0
          val rp = SparseMat.rowPtr a
          val ci = SparseMat.colIdx a
          val vals = SparseMat.valuesReal a
          val nnz = SparseMat.nnz a
          val outVals = RealArray.array (nnz, 0.0)
          fun rowLp r =
            if r >= n then ()
            else
              let
                val start = Vector.sub (rp, r)
                val stop = Vector.sub (rp, r + 1)
                fun maxLp (k, mx) =
                  if k >= stop then mx
                  else maxLp (k + 1, Real.max (mx, Real.abs (RealVector.sub (vals, k))))
                val mx = maxLp (start, 0.0)
              in
                if mx <= 0.0 then
                  let
                    fun zeroK k =
                      if k >= stop then ()
                      else (RealArray.update (outVals, k, 0.0); zeroK (k + 1))
                  in
                    zeroK start
                  end
                else
                  let
                    val scaledNorm =
                      case norm of
                        NormL1 =>
                          let
                            fun lp (k, acc) =
                              if k >= stop then acc
                              else lp (k + 1, acc + Real.abs (RealVector.sub (vals, k) / mx))
                          in lp (start, 0.0) end
                      | NormL2 =>
                          let
                            fun sqLp (k, acc) =
                              if k >= stop then Math.sqrt acc
                              else let val u = RealVector.sub (vals, k) / mx in sqLp (k + 1, acc + u * u) end
                          in sqLp (start, 0.0) end
                      | NormMax => 1.0
                    fun writeK k =
                      if k >= stop then ()
                      else
                        (RealArray.update (outVals, k, (RealVector.sub (vals, k) / mx) / scaledNorm);
                         writeK (k + 1))
                  in
                    writeK start
                  end;
                rowLp (r + 1)
              end
          val () = rowLp 0
        in
          MlMatrix.Sparse (SparseMat.fromCsrReal {
            rows = n,
            cols = p,
            rowPtr = rp,
            colIdx = ci,
            values = RealArray.vector outVals
          })
        end

  fun fitNormalizer (norm : norm_type) (d : MlMatrix.design) : normalizer =
    let
      val p =
        case d of
          MlMatrix.Dense x => #2 (MlMatrix.validateDense2d {allowNaN = false} x)
        | MlMatrix.Sparse a => #2 (MlMatrix.validateSparse a)
    in
      {norm = norm, nFeatures = p}
    end

  fun transformNormalizer (m : normalizer) (d : MlMatrix.design) : MlMatrix.design =
    let
      val p =
        case d of
          MlMatrix.Dense x => #2 (MlMatrix.validateDense2d {allowNaN = false} x)
        | MlMatrix.Sparse a => #2 (MlMatrix.validateSparse a)
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
    in
      normalize (#norm m) d
    end

  (* ---- QuantileTransformer ---- *)

  fun interpAsc (x : real, xp : real array, fp : real array, m : int) : real =
    if m <= 1 then Array.sub (fp, 0)
    else if x < Array.sub (xp, 0) then Array.sub (fp, 0)
    else if x > Array.sub (xp, m - 1) then Array.sub (fp, m - 1)
    else if Real.== (x, Array.sub (xp, m - 1)) then Array.sub (fp, m - 1)
    else
      let
        (* Largest idx with xp[idx] <= x *)
        fun bsearchRight (lo, hi) =
          if lo >= hi then lo
          else
            let val mid = lo + (hi - lo + 1) div 2
            in if Array.sub (xp, mid) <= x then bsearchRight (mid, hi) else bsearchRight (lo, mid - 1) end
        val i = Int.min (m - 2, bsearchRight (0, m - 1))
        val x0 = Array.sub (xp, i)
        val x1 = Array.sub (xp, i + 1)
        val y0 = Array.sub (fp, i)
        val y1 = Array.sub (fp, i + 1)
      in
        if Real.== (x1, x0) then y0
        else y0 + ((x - x0) / (x1 - x0)) * (y1 - y0)
      end

  fun interpDesc (x : real, xp : real array, fp : real array, m : int) : real =
    (* Equivalent to -interp(-x, -rev(xp), -rev(fp)) *)
    if m <= 1 then Array.sub (fp, 0)
    else if x < Array.sub (xp, 0) then Array.sub (fp, 0)
    else if x > Array.sub (xp, m - 1) then Array.sub (fp, m - 1)
    else if Real.== (x, Array.sub (xp, 0)) then Array.sub (fp, 0)
    else
      let
        (* Smallest idx with xp[idx] >= x *)
        fun bsearchLeft (lo, hi) =
          if lo >= hi then lo
          else
            let val mid = lo + (hi - lo) div 2
            in if Array.sub (xp, mid) >= x then bsearchLeft (lo, mid) else bsearchLeft (mid + 1, hi) end
        val j = Int.max (1, bsearchLeft (0, m - 1))
        val i = j - 1
        val x0 = Array.sub (xp, i)
        val x1 = Array.sub (xp, j)
        val y0 = Array.sub (fp, i)
        val y1 = Array.sub (fp, j)
      in
        if Real.== (x1, x0) then y1
        else y0 + ((x - x0) / (x1 - x0)) * (y1 - y0)
      end

  fun fitQuantileTransformer ({nQuantiles, outputDistribution, seed}
                              : {nQuantiles : int, outputDistribution : string, seed : Word64.word})
                             (x : Tensor.f64) : quantile_transformer =
    let
      val () =
        if nQuantiles < 2 then
          MlError.fail (MlError.InvalidConfig, "nQuantiles must be >= 2")
        else if outputDistribution <> "uniform" andalso outputDistribution <> "normal" then
          MlError.fail (MlError.InvalidConfig,
            "outputDistribution must be \"uniform\" or \"normal\", got \"" ^ outputDistribution ^ "\"")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val maxSubsample = 100000
      val xSub =
        if n <= maxSubsample then x
        else
          let
            val (idx, _) = Tensor.randChoice {n = n, k = maxSubsample, replace = false, weights = NONE}
                             (Random.fromSeed seed)
          in
            MlMatrix.takeRows (x, idx)
          end
      val nSub = Tensor.dim (xSub, 0)
      val xv = Tensor.toRealVector (Tensor.contiguous xSub)
      val m = if nSub = 1 then 1 else Int.min (nQuantiles, nSub)
      val () = checkDenseBytes ("QuantileTransformer quantiles", m, p)
      val refs =
        if m = 1 then RealVector.fromList [0.5]
        else RealVector.tabulate (m, fn k => Real.fromInt k / Real.fromInt (m - 1))
      val qMat = RealArray.array (m * p, 0.0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val sorted = extractSortedCol (xv, nSub, p, j)
            fun fillK k =
              if k >= m then ()
              else
                let val qVal = linearQuantileSorted (sorted, RealVector.sub (refs, k))
                in RealArray.update (qMat, k * p + j, qVal); fillK (k + 1) end
          in
            fillK 0;
            fitCol (j + 1)
          end
      val () = fitCol 0
    in
      {
        quantiles = Tensor.fromRealVector ([m, p], RealArray.vector qMat),
        references = Tensor.fromRealVector ([m], refs),
        outputDistribution = outputDistribution,
        nFeatures = p,
        nLandmarks = m
      }
    end

  fun transformQuantileTransformer (model : quantile_transformer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures model, x)
      val m = #nLandmarks model
      val qv = Tensor.toRealVector (#quantiles model)
      val rv = Tensor.toRealVector (#references model)
      val rArr = Array.tabulate (m, fn k => RealVector.sub (rv, k))
      val isNorm = (#outputDistribution model = "normal")
      val boundsEps = 1.0e~7
      val out = RealArray.array (n * p, 0.0)
      fun doCol j =
        if j >= p then ()
        else
          let
            val colQ = Array.tabulate (m, fn k => RealVector.sub (qv, k * p + j))
            fun lp r =
              if r >= n then ()
              else
                let
                  val v = RealVector.sub (xv, r * p + j)
                  val q =
                    if m = 1 then 0.5
                    else if v <= Array.sub (colQ, 0) andalso v < Array.sub (colQ, 0) then 0.0
                    else if v >= Array.sub (colQ, m - 1) andalso v > Array.sub (colQ, m - 1) then 1.0
                    else
                      let
                        val f = interpAsc (v, colQ, rArr, m)
                        val b = interpDesc (v, colQ, rArr, m)
                        val u = 0.5 * (f + b)
                      in
                        if Real.== (v, Array.sub (colQ, 0)) andalso Real.== (Array.sub (colQ, 0), Array.sub (colQ, m - 1)) then 0.5
                        else if u < 0.0 then 0.0
                        else if u > 1.0 then 1.0
                        else u
                      end
                  val y =
                    if not isNorm then q
                    else
                      let
                        val qc = Real.max (boundsEps, Real.min (1.0 - boundsEps, q))
                      in
                        sqrtTwo * Special.erfinv (2.0 * qc - 1.0)
                      end
                in
                  RealArray.update (out, r * p + j, y);
                  lp (r + 1)
                end
          in
            lp 0;
            doCol (j + 1)
          end
      val () = doCol 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun inverseTransformQuantileTransformer (model : quantile_transformer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures model, x)
      val m = #nLandmarks model
      val qv = Tensor.toRealVector (#quantiles model)
      val rv = Tensor.toRealVector (#references model)
      val rArr = Array.tabulate (m, fn k => RealVector.sub (rv, k))
      val isNorm = (#outputDistribution model = "normal")
      val out = RealArray.array (n * p, 0.0)
      fun doCol j =
        if j >= p then ()
        else
          let
            val colQ = Array.tabulate (m, fn k => RealVector.sub (qv, k * p + j))
            fun lp r =
              if r >= n then ()
              else
                let
                  val z = RealVector.sub (xv, r * p + j)
                  val q =
                    if isNorm then 0.5 * Special.erfc (~z / sqrtTwo)
                    else Real.max (0.0, Real.min (1.0, z))
                  val orig = interpAsc (q, rArr, colQ, m)
                in
                  RealArray.update (out, r * p + j, orig);
                  lp (r + 1)
                end
          in
            lp 0;
            doCol (j + 1)
          end
      val () = doCol 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun quantileParams (model : quantile_transformer) =
    {
      quantiles = #quantiles model,
      references = #references model,
      outputDistribution = #outputDistribution model
    }

  fun fromQuantileSpec {quantiles, references, outputDistribution} : quantile_transformer =
    let
      val () =
        if outputDistribution <> "uniform" andalso outputDistribution <> "normal" then
          MlError.fail (MlError.InvalidInput,
            "outputDistribution must be \"uniform\" or \"normal\"")
        else ()
      val (m, p) = MlMatrix.validateDense2d {allowNaN = false} quantiles
      val (rv, mRef) = validate1dVec ("QuantileTransformer references", true, false, references)
      val () =
        if m <> mRef then
          MlError.fail (MlError.ShapeMismatch, "references length does not match quantiles rows")
        else ()
      fun checkRefs i =
        if i >= m then ()
        else
          let val r = RealVector.sub (rv, i)
          in
            if r < 0.0 orelse r > 1.0 then
              MlError.fail (MlError.InvalidInput, "references must lie in [0, 1]")
            else if i + 1 < m andalso r >= RealVector.sub (rv, i + 1) then
              MlError.fail (MlError.InvalidInput, "references must be strictly increasing")
            else checkRefs (i + 1)
          end
      val () = checkRefs 0
      val qv = Tensor.toRealVector (Tensor.contiguous quantiles)
      fun checkCols j =
        if j >= p then ()
        else
          let
            fun lp k =
              if k + 1 >= m then ()
              else if RealVector.sub (qv, k * p + j) > RealVector.sub (qv, (k + 1) * p + j) then
                MlError.fail (MlError.InvalidInput, "quantiles column must be non-decreasing")
              else lp (k + 1)
          in
            lp 0;
            checkCols (j + 1)
          end
      val () = checkCols 0
    in
      {
        quantiles = Tensor.contiguous quantiles,
        references = Tensor.fromRealVector ([m], rv),
        outputDistribution = outputDistribution,
        nFeatures = p,
        nLandmarks = m
      }
    end

  (* ---- PowerTransformer (Box-Cox & Yeo-Johnson MLE via Optimize.brent) ---- *)

  fun boxCoxValAndDeriv (lam : real, x : real) : real * real =
    let
      val u = Math.ln x
    in
      if Real.abs lam <= 1.0e~5 then
        let
          val lu = lam * u
          val z = u * (1.0 + lu * (0.5 + lu * (1.0 / 6.0 + lu / 24.0)))
          val dz = u * u * (0.5 + lu * (1.0 / 3.0 + lu / 8.0))
        in
          (z, dz)
        end
      else
        let
          val em1 = Special.expm1 (lam * u)
          val xl = em1 + 1.0
          val z = em1 / lam
          val dz = (lam * u * xl - em1) / (lam * lam)
        in
          (z, dz)
        end
    end

  fun yeoJohnsonValAndDeriv (lam : real, x : real) : real * real =
    if x >= 0.0 then
      let
        val u = Special.log1p x
      in
        if Real.abs lam <= 1.0e~5 then
          let
            val lu = lam * u
            val z = u * (1.0 + lu * (0.5 + lu * (1.0 / 6.0 + lu / 24.0)))
            val dz = u * u * (0.5 + lu * (1.0 / 3.0 + lu / 8.0))
          in
            (z, dz)
          end
        else
          let
            val em1 = Special.expm1 (lam * u)
            val xl = em1 + 1.0
            val z = em1 / lam
            val dz = (lam * u * xl - em1) / (lam * lam)
          in
            (z, dz)
          end
      end
    else
      let
        val v = Special.log1p (~x)
        val mu = 2.0 - lam
      in
        if Real.abs mu <= 1.0e~5 then
          let
            val mv = mu * v
            val z = ~v * (1.0 + mv * (0.5 + mv * (1.0 / 6.0 + mv / 24.0)))
            val dz = v * v * (0.5 + mv * (1.0 / 3.0 + mv / 8.0))
          in
            (z, dz)
          end
        else
          let
            val em1 = Special.expm1 (mu * v)
            val xm = em1 + 1.0
            val z = ~em1 / mu
            val dz = (mu * v * xm - em1) / (mu * mu)
          in
            (z, dz)
          end
      end

  fun powerForwardSingle (method : power_method, lam : real, x : real) : real =
    case method of
      BoxCox =>
        if Real.abs lam <= 1.0e~8 then Math.ln x
        else Special.expm1 (lam * Math.ln x) / lam
    | YeoJohnson =>
        if x >= 0.0 then
          if Real.abs lam <= 1.0e~8 then Special.log1p x
          else Special.expm1 (lam * Special.log1p x) / lam
        else
          let val mu = 2.0 - lam
          in
            if Real.abs mu <= 1.0e~8 then ~(Special.log1p (~x))
            else ~(Special.expm1 (mu * Special.log1p (~x))) / mu
          end

  fun powerInverseSingle (method : power_method, lam : real, y : real) : real =
    case method of
      BoxCox =>
        if Real.abs lam <= 1.0e~8 then Math.exp y
        else
          let val ly = lam * y
          in
            if ly <= ~1.0 then
              MlError.fail (MlError.InvalidInput, "BoxCox inverse input outside domain")
            else Math.exp (Special.log1p ly / lam)
          end
    | YeoJohnson =>
        if y >= 0.0 then
          if Real.abs lam <= 1.0e~8 then Special.expm1 y
          else
            let val ly = lam * y
            in
              if ly <= ~1.0 then
                MlError.fail (MlError.InvalidInput, "YeoJohnson inverse input outside domain")
              else Special.expm1 (Special.log1p ly / lam)
            end
        else
          let val mu = 2.0 - lam
          in
            if Real.abs mu <= 1.0e~8 then ~(Special.expm1 (~y))
            else
              let val my = ~(mu * y)
              in
                if my <= ~1.0 then
                  MlError.fail (MlError.InvalidInput, "YeoJohnson inverse input outside domain")
                else ~(Special.expm1 (Special.log1p my / mu))
              end
          end

  fun fitPowerLambdaCol (method : power_method, col : real array) : real =
    let
      val n = Array.length col
      val rn = Real.fromInt n
      val x0 = Array.sub (col, 0)
      val allConst =
        let
          fun lp i = if i >= n then true else Real.== (Array.sub (col, i), x0) andalso lp (i + 1)
        in lp 1 end
    in
      if allConst orelse n <= 1 then 1.0
      else
        let
          val jacSum =
            let
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let
                    val xi = Array.sub (col, i)
                    val term =
                      case method of
                        BoxCox => Math.ln xi
                      | YeoJohnson =>
                          if xi >= 0.0 then Special.log1p xi
                          else ~(Special.log1p (~xi))
                  in
                    lp (i + 1, acc + term)
                  end
            in
              lp (0, 0.0)
            end
          val zArr = Array.array (n, 0.0)
          val dzArr = Array.array (n, 0.0)
          fun evalLogLikAndGrad (lam : real) : real * real =
            let
              fun fill (i, loZ, hiZ, allFin) =
                if i >= n then (loZ, hiZ, allFin)
                else
                  let
                    val xi = Array.sub (col, i)
                    val (zi, dzi) =
                      case method of
                        BoxCox => boxCoxValAndDeriv (lam, xi)
                      | YeoJohnson => yeoJohnsonValAndDeriv (lam, xi)
                  in
                    Array.update (zArr, i, zi);
                    Array.update (dzArr, i, dzi);
                    if not (Real.isFinite zi) orelse not (Real.isFinite dzi) then
                      (loZ, hiZ, false)
                    else if i = 0 then
                      fill (1, zi, zi, true)
                    else
                      fill (i + 1, Real.min (loZ, zi), Real.max (hiZ, zi), allFin)
                  end
              val (loZ, hiZ, allFin) = fill (0, 0.0, 0.0, true)
            in
              if not allFin orelse Real.== (loZ, hiZ) then
                (Real.negInf, 0.0)
              else
                let
                  val meanZ =
                    if Real.isFinite (hiZ - loZ) then
                      let
                        fun sumD (i, acc) = if i >= n then loZ + acc / rn else sumD (i + 1, acc + (Array.sub (zArr, i) - loZ))
                      in sumD (0, 0.0) end
                    else
                      let
                        val s = Real.max (Real.abs loZ, Real.abs hiZ)
                        fun sumS (i, acc) = if i >= n then s * (acc / rn) else sumS (i + 1, acc + Array.sub (zArr, i) / s)
                      in sumS (0, 0.0) end
                  val maxDev = Real.max (Real.abs (hiZ - meanZ), Real.abs (loZ - meanZ))
                in
                  if not (Real.isFinite maxDev) orelse maxDev <= 1.0e~150 then
                    (Real.negInf, 0.0)
                  else
                    let
                      fun accum (i, sumSq, sumCov) =
                        if i >= n then (sumSq, sumCov)
                        else
                          let
                            val u = (Array.sub (zArr, i) - meanZ) / maxDev
                          in
                            accum (i + 1, sumSq + u * u, sumCov + u * Array.sub (dzArr, i))
                          end
                      val (sumSq, sumCov) = accum (0, 0.0, 0.0)
                      val varScaled = sumSq / rn
                    in
                      if not (Real.isFinite varScaled) orelse varScaled <= 1.0e~300 then
                        (Real.negInf, 0.0)
                      else
                        let
                          val lnVarZ = 2.0 * Math.ln maxDev + Math.ln varScaled
                          val ll = ~0.5 * rn * lnVarZ + (lam - 1.0) * jacSum
                          val grad = ~(sumCov / (maxDev * varScaled)) + jacSum
                        in
                          if Real.isFinite ll andalso Real.isFinite grad then (ll, grad)
                          else (Real.negInf, 0.0)
                        end
                    end
                end
            end
          fun gradFn lam = #2 (evalLogLikAndGrad lam)
          fun llFn lam = #1 (evalLogLikAndGrad lam)
          (* Scan a symmetric grid over [-10, 10] for best finite grid point and sign-changing bracket *)
          val nGrid = 81
          fun gridPt k = ~10.0 + 0.25 * Real.fromInt k
          val gridVals = Vector.tabulate (nGrid, fn k =>
            let
              val lam = gridPt k
              val (ll, g) = evalLogLikAndGrad lam
            in
              (lam, ll, g)
            end)
          (* Collect best bracket candidate if multiple sign changes exist *)
          fun bestBracketOpt () =
            let
              fun scan (k, bestOpt) =
                if k + 1 >= nGrid then bestOpt
                else
                  let
                    val (l1, ll1, g1) = Vector.sub (gridVals, k)
                    val (l2, ll2, g2) = Vector.sub (gridVals, k + 1)
                  in
                    if Real.isFinite ll1 andalso Real.isFinite ll2 andalso
                       Real.isFinite g1 andalso Real.isFinite g2 andalso
                       ((g1 > 0.0 andalso g2 <= 0.0) orelse (g1 >= 0.0 andalso g2 < 0.0)) then
                      let
                        val candOpt =
                          SOME (Optimize.brent {f = gradFn, a = l1, b = l2, tol = 1.0e~10, maxIter = 100})
                          handle MathError.Error _ => NONE
                      in
                        case candOpt of
                          NONE => scan (k + 1, bestOpt)
                        | SOME rr =>
                            let
                              val candL = #root rr
                              val candLl = llFn candL
                            in
                              case bestOpt of
                                NONE => scan (k + 1, SOME (candL, candLl))
                              | SOME (_, bLl) =>
                                  if Real.isFinite candLl andalso candLl > bLl then
                                    scan (k + 1, SOME (candL, candLl))
                                  else
                                    scan (k + 1, bestOpt)
                            end
                      end
                    else
                      scan (k + 1, bestOpt)
                  end
            in
              scan (0, NONE)
            end
        in
          case bestBracketOpt () of
            SOME (bestLam, _) => bestLam
          | NONE =>
              (* Fallback: best finite grid point + golden-section refinement *)
              let
                fun bestGrid (k, bIdx, bLl) =
                  if k >= nGrid then bIdx
                  else
                    let val (_, ll, _) = Vector.sub (gridVals, k)
                    in
                      if Real.isFinite ll andalso (not (Real.isFinite bLl) orelse ll > bLl) then
                        bestGrid (k + 1, k, ll)
                      else
                        bestGrid (k + 1, bIdx, bLl)
                    end
                val idx0 = bestGrid (0, 44, Real.negInf)
                val a0 = gridPt (Int.max (0, idx0 - 1))
                val b0 = gridPt (Int.min (nGrid - 1, idx0 + 1))
                val invPhi = 0.5 * (Math.sqrt 5.0 - 1.0)
                fun golden (a, b, iter) =
                  if iter >= 60 orelse b - a <= 1.0e~10 then 0.5 * (a + b)
                  else
                    let
                      val c = b - invPhi * (b - a)
                      val d = a + invPhi * (b - a)
                      val fc = llFn c
                      val fd = llFn d
                    in
                      if (not (Real.isFinite fc)) then golden (c, b, iter + 1)
                      else if (not (Real.isFinite fd)) orelse fc >= fd then golden (a, d, iter + 1)
                      else golden (c, b, iter + 1)
                    end
              in
                golden (a0, b0, 0)
              end
        end
    end

  fun fitPowerTransformer ({method, standardize} : {method : power_method, standardize : bool})
                          (x : Tensor.f64) : power_transformer =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val () =
        case method of
          BoxCox =>
            let
              val total = n * p
              fun checkPos i =
                if i >= total then ()
                else if RealVector.sub (xv, i) <= 0.0 then
                  MlError.fail (MlError.InvalidInput, "BoxCox requires strictly positive data")
                else checkPos (i + 1)
            in
              checkPos 0
            end
        | YeoJohnson => ()
      val lamArr = RealArray.array (p, 1.0)
      val meanArr = RealArray.array (p, 0.0)
      val scArr = RealArray.array (p, 1.0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val col = Array.tabulate (n, fn r => RealVector.sub (xv, r * p + j))
            val lam = fitPowerLambdaCol (method, col)
            val trans = Array.tabulate (n, fn r => powerForwardSingle (method, lam, Array.sub (col, r)))
            val () = RealArray.update (lamArr, j, lam)
          in
            if not standardize then ()
            else
              let
                val (mu, sd, allEq) = colMeanStd (fn r => Array.sub (trans, r), n)
              in
                RealArray.update (meanArr, j, mu);
                RealArray.update (scArr, j, if allEq then 1.0 else sd)
              end;
            fitCol (j + 1)
          end
      val () = fitCol 0
    in
      {
        lambdas = Tensor.fromRealVector ([p], RealArray.vector lamArr),
        mean = Tensor.fromRealVector ([p], RealArray.vector meanArr),
        scale = Tensor.fromRealVector ([p], RealArray.vector scArr),
        method = method,
        standardize = standardize,
        nFeatures = p
      }
    end

  fun transformPowerTransformer (m : power_transformer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val lv = Tensor.toRealVector (#lambdas m)
      val mv = Tensor.toRealVector (#mean m)
      val sv = Tensor.toRealVector (#scale m)
      val meth = #method m
      val stdz = #standardize m
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                let
                  val v = RealVector.sub (xv, base + j)
                  val () =
                    case meth of
                      BoxCox =>
                        if v <= 0.0 then
                          MlError.fail (MlError.InvalidInput, "BoxCox requires strictly positive inputs")
                        else ()
                    | YeoJohnson => ()
                  val z = powerForwardSingle (meth, RealVector.sub (lv, j), v)
                  val y = if stdz then (z - RealVector.sub (mv, j)) / RealVector.sub (sv, j) else z
                  val () =
                    if not (Real.isFinite y) then
                      MlError.fail (MlError.NonFiniteInput, "PowerTransformer output overflowed")
                    else ()
                in
                  RealArray.update (out, base + j, y);
                  colLp (j + 1)
                end
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun inverseTransformPowerTransformer (m : power_transformer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val lv = Tensor.toRealVector (#lambdas m)
      val mv = Tensor.toRealVector (#mean m)
      val sv = Tensor.toRealVector (#scale m)
      val meth = #method m
      val stdz = #standardize m
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                let
                  val y = RealVector.sub (xv, base + j)
                  val z = if stdz then y * RealVector.sub (sv, j) + RealVector.sub (mv, j) else y
                  val v = powerInverseSingle (meth, RealVector.sub (lv, j), z)
                  val () =
                    if not (Real.isFinite v) then
                      MlError.fail (MlError.NonFiniteInput, "PowerTransformer inverse overflowed")
                    else ()
                in
                  RealArray.update (out, base + j, v);
                  colLp (j + 1)
                end
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun powerParams (m : power_transformer) =
    {
      lambdas = #lambdas m,
      mean = #mean m,
      scale = #scale m,
      method = #method m,
      standardize = #standardize m
    }

  fun fromPowerSpec {lambdas, mean, scale, method, standardize} : power_transformer =
    let
      val (lv, p1) = validate1dVec ("PowerTransformer lambdas", true, false, lambdas)
      val (mv, p2) = validate1dVec ("PowerTransformer mean", true, false, mean)
      val (sv, p3) = validate1dVec ("PowerTransformer scale", false, true, scale)
      val () =
        if p1 <> p2 orelse p1 <> p3 then
          MlError.fail (MlError.ShapeMismatch, "PowerTransformer vector lengths do not match")
        else ()
    in
      {
        lambdas = Tensor.fromRealVector ([p1], lv),
        mean = Tensor.fromRealVector ([p1], mv),
        scale = Tensor.fromRealVector ([p1], sv),
        method = method,
        standardize = standardize,
        nFeatures = p1
      }
    end

  (* ---- Binarizer ---- *)

  fun binarize ({threshold} : {threshold : real}) (d : MlMatrix.design) : MlMatrix.design =
    let
      val () =
        if not (Real.isFinite threshold) then
          MlError.fail (MlError.InvalidConfig, "Binarizer threshold must be finite")
        else ()
    in
      case d of
        MlMatrix.Dense x =>
          let
            val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
            val xv = Tensor.toRealVector (Tensor.contiguous x)
            val total = n * p
            val out = RealVector.tabulate (total, fn i =>
              if RealVector.sub (xv, i) > threshold then 1.0 else 0.0)
          in
            MlMatrix.Dense (Tensor.fromRealVector ([n, p], out))
          end
      | MlMatrix.Sparse a =>
          if threshold < 0.0 then
            MlError.fail (MlError.UnsupportedOperation,
              "sparse Binarizer requires threshold >= 0.0 to preserve sparsity")
          else
            let
              val (n, p) = MlMatrix.validateSparse a
              val csr = SparseMat.toCsr a
              val rp = SparseMat.rowPtr csr
              val ci = SparseMat.colIdx csr
              val vs = SparseMat.valuesReal csr
              val outRp = Array.array (n + 1, 0)
              val colsRev = ref ([] : int list)
              fun rowLp (r, count) =
                if r >= n then Array.update (outRp, n, count)
                else
                  let
                    val () = Array.update (outRp, r, count)
                    val start = Vector.sub (rp, r)
                    val stop = Vector.sub (rp, r + 1)
                    fun colLp (k, cnt) =
                      if k >= stop then cnt
                      else if RealVector.sub (vs, k) > threshold then
                        (colsRev := Vector.sub (ci, k) :: !colsRev; colLp (k + 1, cnt + 1))
                      else
                        colLp (k + 1, cnt)
                    val newCnt = colLp (start, count)
                  in
                    rowLp (r + 1, newCnt)
                  end
              val () = rowLp (0, 0)
              val totalNnz = Array.sub (outRp, n)
              val outCols = Vector.fromList (List.rev (!colsRev))
              val outVals = RealVector.tabulate (totalNnz, fn _ => 1.0)
            in
              MlMatrix.Sparse (SparseMat.fromCsrReal {
                rows = n,
                cols = p,
                rowPtr = Array.vector outRp,
                colIdx = outCols,
                values = outVals
              })
            end
    end

  fun fitBinarizer ({threshold} : {threshold : real}) (x : Tensor.f64) : binarizer =
    let
      val () =
        if not (Real.isFinite threshold) then
          MlError.fail (MlError.InvalidConfig, "Binarizer threshold must be finite")
        else ()
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
    in
      {threshold = threshold, nFeatures = p}
    end

  fun transformBinarizer (m : binarizer) (d : MlMatrix.design) : MlMatrix.design =
    let
      val p = MlMatrix.nFeatures d
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
    in
      binarize {threshold = #threshold m} d
    end

  (* ---- PolynomialFeatures (with capped IntInf binomial overflow guard) ---- *)

  fun binomCappedIntInf (n : int, k : int, cap : IntInf.int) : IntInf.int =
    if k < 0 orelse k > n then IntInf.fromInt 0
    else if k = 0 orelse k = n then IntInf.fromInt 1
    else
      let
        val kk = Int.min (k, n - k)
        fun lp (i, acc) =
          if i > kk orelse IntInf.> (acc, cap) then acc
          else
            let
              val num = IntInf.* (acc, IntInf.fromInt (n - kk + i))
            in
              lp (i + 1, IntInf.div (num, IntInf.fromInt i))
            end
      in
        lp (1, IntInf.fromInt 1)
      end

  fun polyOutputCountInf (p : int, degree : int, interactionOnly : bool, includeBias : bool, cap : IntInf.int) : IntInf.int =
    let
      val capAdj = IntInf.+ (cap, IntInf.fromInt 1)
      val total =
        if interactionOnly then
          let
            val maxD = Int.min (degree, p)
            fun lp (d, acc) =
              if d > maxD orelse IntInf.> (acc, capAdj) then acc
              else lp (d + 1, IntInf.+ (acc, binomCappedIntInf (p, d, capAdj)))
          in
            lp (0, IntInf.fromInt 0)
          end
        else
          binomCappedIntInf (p + degree, degree, capAdj)
    in
      if includeBias then total else IntInf.- (total, IntInf.fromInt 1)
    end

  fun fitPolynomialFeatures ({degree, interactionOnly, includeBias}
                             : {degree : int, interactionOnly : bool, includeBias : bool})
                            (x : Tensor.f64) : polynomial_features =
    let
      val () =
        if degree < 0 then
          MlError.fail (MlError.InvalidConfig, "PolynomialFeatures degree must be >= 0")
        else if degree = 0 andalso not includeBias then
          MlError.fail (MlError.InvalidConfig,
            "PolynomialFeatures with degree=0 and includeBias=false produces 0 features")
        else ()
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val maxF = #maxFeatures MlError.defaultLimits
      val maxFInf = IntInf.fromInt maxF
      val outInf = polyOutputCountInf (p, degree, interactionOnly, includeBias, maxFInf)
      val () =
        if IntInf.> (outInf, maxFInf) then
          MlError.fail (MlError.LimitExceeded,
            "PolynomialFeatures output count exceeds maxFeatures (" ^ Int.toString maxF ^ ")")
        else ()
      val nOut = IntInf.toInt outInf
      val () =
        if IntInf.* (outInf, IntInf.fromInt p) * IntInf.fromInt 8 > #maxBytes MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "PolynomialFeatures powers matrix exceeds maxBytes")
        else ()
      val cur = Array.array (p, 0)
      val powListRev = ref ([] : Int64.int list)
      fun emitCur () =
        let
          fun lp j =
            if j >= p then ()
            else (powListRev := Int64.fromInt (Array.sub (cur, j)) :: !powListRev; lp (j + 1))
        in
          lp 0
        end
      fun genDeg (d : int, startFeat : int, rem : int) : unit =
        if rem = 0 then emitCur ()
        else if startFeat >= p then ()
        else if interactionOnly then
          (* Pick strictly increasing feature indices *)
          let
            fun lp j =
              if j >= p then ()
              else
                (Array.update (cur, j, 1);
                 genDeg (d, j + 1, rem - 1);
                 Array.update (cur, j, 0);
                 lp (j + 1))
          in
            lp startFeat
          end
        else
          let
            fun lp j =
              if j >= p then ()
              else
                (Array.update (cur, j, Array.sub (cur, j) + 1);
                 genDeg (d, j, rem - 1);
                 Array.update (cur, j, Array.sub (cur, j) - 1);
                 lp (j + 1))
          in
            lp startFeat
          end
      val startDeg = if includeBias then 0 else 1
      fun degLp d =
        if d > degree then ()
        else (genDeg (d, 0, d); degLp (d + 1))
      val () = degLp startDeg
      val powers = Tensor.fromList TensorDtype.i64 ([nOut, p], List.rev (!powListRev))
    in
      {
        powers = powers,
        nInputFeatures = p,
        nOutputFeatures = nOut,
        degree = degree,
        interactionOnly = interactionOnly,
        includeBias = includeBias
      }
    end

  fun transformPolynomialFeatures (m : polynomial_features) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nInputFeatures m, x)
      val nOut = #nOutputFeatures m
      val bytesInf = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt nOut), IntInf.fromInt 8)
      val () =
        if nOut > #maxFeatures MlError.defaultLimits orelse bytesInf > #maxBytes MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "PolynomialFeatures output exceeds resource limits")
        else ()
      val pv = Tensor.toVector (#powers m)
      val out = RealArray.array (n * nOut, 0.0)
      fun powInt (v : real, e : int) : real =
        if e = 0 then 1.0
        else if e = 1 then v
        else
          let
            fun lp (b, k, acc) =
              if k = 0 then acc
              else if k mod 2 = 1 then lp (b * b, k div 2, acc * b)
              else lp (b * b, k div 2, acc)
          in
            lp (v, e, 1.0)
          end
      fun rowLp r =
        if r >= n then ()
        else
          let
            val xBase = r * p
            val oBase = r * nOut
            fun outLp c =
              if c >= nOut then ()
              else
                let
                  val pBase = c * p
                  fun prodLp (j, acc) =
                    if j >= p then acc
                    else
                      let val e = Int64.toInt (Vector.sub (pv, pBase + j))
                      in
                        if e = 0 then prodLp (j + 1, acc)
                        else prodLp (j + 1, acc * powInt (RealVector.sub (xv, xBase + j), e))
                      end
                in
                  RealArray.update (out, oBase + c, prodLp (0, 1.0));
                  outLp (c + 1)
                end
          in
            outLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, nOut], RealArray.vector out)
    end

  fun polynomialPowers (m : polynomial_features) = #powers m

  fun polynomialParams (m : polynomial_features) =
    {
      powers = #powers m,
      nInputFeatures = #nInputFeatures m,
      degree = #degree m,
      interactionOnly = #interactionOnly m,
      includeBias = #includeBias m
    }

  fun fromPolynomialSpec {powers, nInputFeatures, degree, interactionOnly, includeBias} : polynomial_features =
    let
      val () =
        if nInputFeatures <= 0 orelse degree < 0 then
          MlError.fail (MlError.InvalidConfig, "invalid PolynomialFeatures dimensions or degree")
        else if nInputFeatures > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nInputFeatures exceeds maxFeatures")
        else ()
      val (nOut, pCols) =
        case Tensor.shape powers of
          [r, c] => (r, c)
        | s => MlError.fail (MlError.ShapeMismatch,
                 "powers must be 2-D, got rank " ^ Int.toString (List.length s))
      val () =
        if pCols <> nInputFeatures then
          MlError.fail (MlError.ShapeMismatch, "powers columns do not match nInputFeatures")
        else if nOut <= 0 orelse nOut > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "powers row count out of bounds")
        else
          checkDenseBytes ("PolynomialFeatures powers", nOut, pCols)
      val pv = Tensor.toVector powers
      fun checkExps r =
        if r >= nOut then ()
        else
          let
            val base = r * pCols
            fun colLp (j, sumD) =
              if j >= pCols then sumD
              else
                let
                  val e = Int64.toInt (Vector.sub (pv, base + j))
                    handle Overflow => MlError.fail (MlError.InvalidInput, "exponent overflows int")
                in
                  if e < 0 orelse (interactionOnly andalso e > 1) then
                    MlError.fail (MlError.InvalidInput, "invalid monomial exponent")
                  else colLp (j + 1, sumD + e)
                end
            val totalD = colLp (0, 0)
          in
            if totalD > degree orelse ((not includeBias) andalso totalD = 0) then
              MlError.fail (MlError.InvalidInput, "monomial degree violates specification")
            else checkExps (r + 1)
          end
      val () = checkExps 0
    in
      {
        powers = Tensor.contiguous powers,
        nInputFeatures = nInputFeatures,
        nOutputFeatures = nOut,
        degree = degree,
        interactionOnly = interactionOnly,
        includeBias = includeBias
      }
    end

  (* ---- SplineTransformer (Cox-de Boor B-splines via Spline) ---- *)

  fun fitSplineTransformer ({nKnots, degree, knots, extrapolation}
                            : {nKnots : int, degree : int, knots : string, extrapolation : string})
                           (x : Tensor.f64) : spline_transformer =
    let
      val () =
        if nKnots < 2 then
          MlError.fail (MlError.InvalidConfig, "SplineTransformer nKnots must be >= 2")
        else if degree < 0 then
          MlError.fail (MlError.InvalidConfig, "SplineTransformer degree must be >= 0")
        else if knots <> "uniform" andalso knots <> "quantile" then
          MlError.fail (MlError.InvalidConfig, "SplineTransformer knots must be \"uniform\" or \"quantile\"")
        else if extrapolation <> "error" andalso extrapolation <> "constant" andalso
                extrapolation <> "linear" andalso extrapolation <> "continue" then
          MlError.fail (MlError.InvalidConfig,
            "SplineTransformer extrapolation must be \"error\", \"constant\", \"linear\", or \"continue\"")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val nBasisInf = IntInf.+ (IntInf.fromInt nKnots, IntInf.fromInt (degree - 1))
      val outInf = IntInf.* (IntInf.fromInt p, nBasisInf)
      val maxF = #maxFeatures MlError.defaultLimits
      val () =
        if IntInf.> (outInf, IntInf.fromInt maxF) then
          MlError.fail (MlError.LimitExceeded, "SplineTransformer output features exceed maxFeatures")
        else ()
      val nFeaturesOut = IntInf.toInt outInf
      val () = checkDenseBytes ("SplineTransformer knots", p, nKnots)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val kArr = RealArray.array (p * nKnots, 0.0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val sorted = extractSortedCol (xv, n, p, j)
            val lo = Array.sub (sorted, 0)
            val hi = Array.sub (sorted, n - 1)
            val base = j * nKnots
            val finiteSpan = Real.isFinite (hi - lo)
            fun fill k =
              if k >= nKnots then ()
              else
                let
                  val frac = Real.fromInt k / Real.fromInt (nKnots - 1)
                  val t =
                    if knots = "uniform" then
                      if finiteSpan then lo + frac * (hi - lo)
                      else (1.0 - frac) * lo + frac * hi
                    else linearQuantileSorted (sorted, frac)
                in
                  RealArray.update (kArr, base + k, t);
                  fill (k + 1)
                end
          in
            fill 0;
            fitCol (j + 1)
          end
      val () = fitCol 0
    in
      {
        knots = Tensor.fromRealVector ([p, nKnots], RealArray.vector kArr),
        degree = degree,
        nKnots = nKnots,
        extrapolation = extrapolation,
        nFeatures = p,
        nFeaturesOut = nFeaturesOut
      }
    end

  fun transformSplineTransformer (m : spline_transformer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val d = #degree m
      val kKnots = #nKnots m
      val nBasis = kKnots + d - 1
      val nOut = #nFeaturesOut m
      val () = checkDenseBytes ("SplineTransformer output", n, nOut)
      val extrap = #extrapolation m
      val kv = Tensor.toRealVector (#knots m)
      val out = RealArray.array (n * nOut, 0.0)
      fun writeRow (oBase : int, basis : RealVector.vector) : unit =
        let
          fun wLp q =
            if q >= nBasis then ()
            else (RealArray.update (out, oBase + q, RealVector.sub (basis, q)); wLp (q + 1))
        in
          wLp 0
        end
      fun evalCol j =
        if j >= p then ()
        else
          let
            val base = j * kKnots
            val tMin = RealVector.sub (kv, base)
            val tMax = RealVector.sub (kv, base + kKnots - 1)
            val outColOff = j * nBasis
          in
            if tMax <= tMin then
              let
                fun rowLp r =
                  if r >= n then ()
                  else
                    let
                      val v = RealVector.sub (xv, r * p + j)
                      val oBase = r * nOut + outColOff
                    in
                      if (v < tMin orelse v > tMax) andalso extrap = "error" then
                        MlError.fail (MlError.InvalidInput,
                          "SplineTransformer input outside knot domain with extrapolation=\"error\"")
                      else
                        RealArray.update (out, oBase, 1.0);
                      rowLp (r + 1)
                    end
              in
                rowLp 0
              end
            else
              let
                val interior = RealVector.tabulate (kKnots - 2, fn i => RealVector.sub (kv, base + 1 + i))
                val fullKnots = Spline.clampedKnotVector {
                  interiorKnots = interior, degree = d, lo = tMin, hi = tMax
                }
              in
                case extrap of
                  "constant" =>
                    let
                      val evalFn = Spline.bsplineBasis {
                        knots = fullKnots, degree = d, extrap = Spline.ExtrapClamp
                      }
                      fun rowLp r =
                        if r >= n then ()
                        else
                          (writeRow (r * nOut + outColOff, evalFn (RealVector.sub (xv, r * p + j)));
                           rowLp (r + 1))
                    in
                      rowLp 0
                    end
                | "linear" =>
                    let
                      val evalFn = Spline.bsplineBasis {
                        knots = fullKnots, degree = d, extrap = Spline.ExtrapLinear
                      }
                      fun rowLp r =
                        if r >= n then ()
                        else
                          (writeRow (r * nOut + outColOff, evalFn (RealVector.sub (xv, r * p + j)));
                           rowLp (r + 1))
                    in
                      rowLp 0
                    end
                | "error" =>
                    let
                      val evalFn = Spline.bsplineBasis {
                        knots = fullKnots, degree = d, extrap = Spline.ExtrapClamp
                      }
                      fun rowLp r =
                        if r >= n then ()
                        else
                          let val v = RealVector.sub (xv, r * p + j)
                          in
                            if v < tMin orelse v > tMax then
                              MlError.fail (MlError.InvalidInput,
                                "SplineTransformer input outside knot domain with extrapolation=\"error\"")
                            else
                              (writeRow (r * nOut + outColOff, evalFn v);
                               rowLp (r + 1))
                          end
                    in
                      rowLp 0
                    end
                | _ =>
                    let
                      val evalVal = Spline.bsplineBasis {
                        knots = fullKnots, degree = d, extrap = Spline.ExtrapClamp
                      }
                      val evalDerivs = Spline.bsplineBasisAndDerivs {
                        knots = fullKnots, degree = d, maxDeriv = d, extrap = Spline.ExtrapClamp
                      }
                      val leftTbl = evalDerivs tMin
                      val rightTbl = evalDerivs tMax
                      fun evalTaylor (oBase : int, tbl : RealVector.vector vector, dx : real) : unit =
                        let
                          fun bLp q =
                            if q >= nBasis then ()
                            else
                              let
                                fun tLp (k, termPow, acc) =
                                  if k > d then acc
                                  else
                                    let
                                      val deriv = RealVector.sub (Vector.sub (tbl, k), q)
                                      val nextTerm =
                                        if k = d then 0.0
                                        else termPow * dx / Real.fromInt (k + 1)
                                    in
                                      tLp (k + 1, nextTerm, acc + deriv * termPow)
                                    end
                              in
                                RealArray.update (out, oBase + q, tLp (0, 1.0, 0.0));
                                bLp (q + 1)
                              end
                        in
                          bLp 0
                        end
                      fun rowLp r =
                        if r >= n then ()
                        else
                          let
                            val v = RealVector.sub (xv, r * p + j)
                            val oBase = r * nOut + outColOff
                          in
                            if v < tMin then evalTaylor (oBase, leftTbl, v - tMin)
                            else if v > tMax then evalTaylor (oBase, rightTbl, v - tMax)
                            else writeRow (oBase, evalVal v);
                            rowLp (r + 1)
                          end
                    in
                      rowLp 0
                    end
              end;
            evalCol (j + 1)
          end
      val () = evalCol 0
    in
      Tensor.fromRealVector ([n, nOut], RealArray.vector out)
    end

  fun splineParams (m : spline_transformer) =
    {
      knots = #knots m,
      degree = #degree m,
      extrapolation = #extrapolation m,
      nFeaturesOut = #nFeaturesOut m
    }

  fun fromSplineSpec {knots, degree, extrapolation} : spline_transformer =
    let
      val () =
        if degree < 0 then
          MlError.fail (MlError.InvalidConfig, "SplineTransformer degree must be >= 0")
        else if extrapolation <> "error" andalso extrapolation <> "constant" andalso
                extrapolation <> "linear" andalso extrapolation <> "continue" then
          MlError.fail (MlError.InvalidConfig, "invalid extrapolation mode")
        else ()
      val (p, kKnots) = MlMatrix.validateDense2d {allowNaN = false} knots
      val () =
        if kKnots < 2 then
          MlError.fail (MlError.InvalidInput, "knots must have at least 2 knots per feature")
        else ()
      val kv = Tensor.toRealVector (Tensor.contiguous knots)
      fun checkRow j =
        if j >= p then ()
        else
          let
            val base = j * kKnots
            fun lp i =
              if i + 1 >= kKnots then ()
              else if RealVector.sub (kv, base + i) > RealVector.sub (kv, base + i + 1) then
                MlError.fail (MlError.InvalidInput, "spline knots must be non-decreasing")
              else lp (i + 1)
          in
            lp 0;
            checkRow (j + 1)
          end
      val () = checkRow 0
      val nBasisInf = IntInf.+ (IntInf.fromInt kKnots, IntInf.fromInt (degree - 1))
      val outInf = IntInf.* (IntInf.fromInt p, nBasisInf)
      val () =
        if IntInf.> (outInf, IntInf.fromInt (#maxFeatures MlError.defaultLimits)) then
          MlError.fail (MlError.LimitExceeded, "SplineTransformer output features exceed maxFeatures")
        else ()
    in
      {
        knots = Tensor.contiguous knots,
        degree = degree,
        nKnots = kKnots,
        extrapolation = extrapolation,
        nFeatures = p,
        nFeaturesOut = IntInf.toInt outInf
      }
    end

  (* ---- LabelEncoder ---- *)

  fun fitLabelEncoder (labels : string vector) : label_encoder =
    let
      val n = Vector.length labels
      val () =
        if n <= 0 then
          MlError.fail (MlError.EmptyData, "LabelEncoder input vector is empty")
        else ()
      val arr = Array.tabulate (n, fn i => Vector.sub (labels, i))
      val () = ArraySort.sort String.compare arr
      fun dedup (i, prevOpt, accRev) =
        if i >= n then Vector.fromList (List.rev accRev)
        else
          let val s = Array.sub (arr, i)
          in
            case prevOpt of
              NONE => dedup (i + 1, SOME s, s :: accRev)
            | SOME prev =>
                if s = prev then dedup (i + 1, prevOpt, accRev)
                else dedup (i + 1, SOME s, s :: accRev)
          end
      val classes = dedup (0, NONE, [])
      val () =
        if Vector.length classes > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "LabelEncoder class count exceeds maxClasses")
        else ()
    in
      {classes = classes}
    end

  fun bsearchStr (v : string vector, s : string) : int option =
    let
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let val mid = lo + (hi - lo) div 2
          in
            case String.compare (s, Vector.sub (v, mid)) of
              EQUAL => SOME mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length v - 1)
    end

  fun encodeLabels (enc : label_encoder) (labels : string vector) : Tensor.i64 =
    let
      val n = Vector.length labels
      val () = if n <= 0 then MlError.fail (MlError.EmptyData, "labels vector is empty") else ()
      val cv = #classes enc
      val out = Vector.tabulate (n, fn i =>
        let val s = Vector.sub (labels, i)
        in
          case bsearchStr (cv, s) of
            SOME idx => Int64.fromInt idx
          | NONE => MlError.fail (MlError.InvalidLabel, "unseen label: \"" ^ s ^ "\"")
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([n], out)
    end

  fun decodeLabels (enc : label_encoder) (y : Tensor.i64) : string vector =
    let
      val n =
        case Tensor.shape y of
          [k] => k
        | s => MlError.fail (MlError.ShapeMismatch,
                 "expected 1-D label tensor, got rank " ^ Int.toString (List.length s))
      val () = if n <= 0 then MlError.fail (MlError.EmptyData, "label tensor is empty") else ()
      val cv = #classes enc
      val k = Vector.length cv
      val yv = Tensor.toVector y
    in
      Vector.tabulate (n, fn i =>
        let
          val idx = Int64.toInt (Vector.sub (yv, i))
            handle Overflow => MlError.fail (MlError.InvalidLabel, "label index overflows int")
        in
          if idx < 0 orelse idx >= k then
            MlError.fail (MlError.InvalidLabel, "label index out of [0, " ^ Int.toString k ^ ")")
          else
            Vector.sub (cv, idx)
        end)
    end

  fun labelClasses (enc : label_encoder) : string vector = #classes enc

  fun fromLabelEncoderSpec (classes : string vector) : label_encoder =
    let
      val k = Vector.length classes
      val () =
        if k <= 0 then MlError.fail (MlError.EmptyData, "LabelEncoder classes must be non-empty")
        else if k > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "LabelEncoder class count exceeds maxClasses")
        else ()
      fun checkSorted i =
        if i + 1 >= k then ()
        else if Vector.sub (classes, i) >= Vector.sub (classes, i + 1) then
          MlError.fail (MlError.InvalidInput, "LabelEncoder classes must be strictly ascending")
        else checkSorted (i + 1)
      val () = checkSorted 0
    in
      {classes = classes}
    end

  (* ---- OneHotEncoder (Dense + Sparse) ---- *)

  fun fitOneHot ({handleUnknown} : {handleUnknown : string}) (x : Tensor.f64) : one_hot_encoder =
    let
      val () =
        if handleUnknown <> "error" andalso handleUnknown <> "ignore" then
          MlError.fail (MlError.InvalidConfig,
            "OneHotEncoder handleUnknown must be \"error\" or \"ignore\"")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val catsRev = ref ([] : Tensor.f64 list)
      val totalOut = ref (IntInf.fromInt 0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val arr = Array.tabulate (n, fn r => RealVector.sub (xv, r * p + j))
            val u = uniqueSortedReals arr
            val k = RealVector.length u
          in
            totalOut := IntInf.+ (!totalOut, IntInf.fromInt k);
            catsRev := Tensor.fromRealVector ([k], u) :: !catsRev;
            fitCol (j + 1)
          end
      val () = fitCol 0
      val () =
        if !totalOut > IntInf.fromInt (#maxFeatures MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded, "OneHotEncoder output features exceed maxFeatures")
        else ()
    in
      {
        categories = Vector.fromList (List.rev (!catsRev)),
        handleUnknown = handleUnknown,
        nFeatures = p,
        nFeaturesOut = IntInf.toInt (!totalOut)
      }
    end

  fun transformOneHotDense (enc : one_hot_encoder) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures enc, x)
      val nOut = #nFeaturesOut enc
      val () = checkDenseBytes ("OneHotEncoder output", n, nOut)
      val cats = #categories enc
      val catVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (cats, j)))
      val offsets = Array.array (p, 0)
      val () =
        let
          fun lp (j, off) =
            if j >= p then ()
            else (Array.update (offsets, j, off); lp (j + 1, off + RealVector.length (Vector.sub (catVecs, j))))
        in lp (0, 0) end
      val ignoreUnk = (#handleUnknown enc = "ignore")
      val out = RealArray.array (n * nOut, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val xBase = r * p
            val oBase = r * nOut
            fun colLp j =
              if j >= p then ()
              else
                let
                  val v = RealVector.sub (xv, xBase + j)
                  val cv = Vector.sub (catVecs, j)
                in
                  (case bsearchRealVec (cv, v) of
                     SOME idx => RealArray.update (out, oBase + Array.sub (offsets, j) + idx, 1.0)
                   | NONE =>
                       if ignoreUnk then ()
                       else MlError.fail (MlError.InvalidInput,
                              "OneHotEncoder encountered unknown category in feature " ^ Int.toString j));
                  colLp (j + 1)
                end
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, nOut], RealArray.vector out)
    end

  fun transformOneHotSparse (enc : one_hot_encoder) (x : Tensor.f64) : SparseMat.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures enc, x)
      val nOut = #nFeaturesOut enc
      val cats = #categories enc
      val catVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (cats, j)))
      val offsets = Array.array (p, 0)
      val () =
        let
          fun lp (j, off) =
            if j >= p then ()
            else (Array.update (offsets, j, off); lp (j + 1, off + RealVector.length (Vector.sub (catVecs, j))))
        in lp (0, 0) end
      val ignoreUnk = (#handleUnknown enc = "ignore")
      val outRp = Array.array (n + 1, 0)
      val colsRev = ref ([] : int list)
      fun rowLp (r, count) =
        if r >= n then Array.update (outRp, n, count)
        else
          let
            val () = Array.update (outRp, r, count)
            val xBase = r * p
            fun colLp (j, cnt) =
              if j >= p then cnt
              else
                let
                  val v = RealVector.sub (xv, xBase + j)
                  val cv = Vector.sub (catVecs, j)
                in
                  case bsearchRealVec (cv, v) of
                    SOME idx =>
                      (colsRev := (Array.sub (offsets, j) + idx) :: !colsRev;
                       colLp (j + 1, cnt + 1))
                  | NONE =>
                      if ignoreUnk then colLp (j + 1, cnt)
                      else MlError.fail (MlError.InvalidInput,
                             "OneHotEncoder encountered unknown category in feature " ^ Int.toString j)
                end
            val newCnt = colLp (0, count)
          in
            rowLp (r + 1, newCnt)
          end
      val () = rowLp (0, 0)
      val totalNnz = Array.sub (outRp, n)
      val outCols = Vector.fromList (List.rev (!colsRev))
      val outVals = RealVector.tabulate (totalNnz, fn _ => 1.0)
    in
      SparseMat.fromCsrReal {
        rows = n,
        cols = nOut,
        rowPtr = Array.vector outRp,
        colIdx = outCols,
        values = outVals
      }
    end

  fun inverseTransformOneHot (enc : one_hot_encoder) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, nCols, xv) = checkTransformInput (false, #nFeaturesOut enc, x)
      val p = #nFeatures enc
      val cats = #categories enc
      val catVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (cats, j)))
      val out = RealArray.array (n * p, 0.0)
      val nanVal = 0.0 / 0.0
      fun rowLp r =
        if r >= n then ()
        else
          let
            val xBase = r * nCols
            val oBase = r * p
            fun featLp (j, off) =
              if j >= p then ()
              else
                let
                  val cv = Vector.sub (catVecs, j)
                  val k = RealVector.length cv
                  fun findActive (c, bestIdx, bestVal, onesCount) =
                    if c >= k then (bestIdx, bestVal, onesCount)
                    else
                      let val v = RealVector.sub (xv, xBase + off + c)
                      in
                        if v > 0.5 then
                          if v > bestVal then findActive (c + 1, c, v, onesCount + 1)
                          else findActive (c + 1, bestIdx, bestVal, onesCount + 1)
                        else
                          findActive (c + 1, bestIdx, bestVal, onesCount)
                      end
                  val (bestIdx, _, onesCount) = findActive (0, ~1, 0.0, 0)
                  val decoded =
                    if onesCount = 1 then RealVector.sub (cv, bestIdx)
                    else if onesCount = 0 andalso #handleUnknown enc = "ignore" then nanVal
                    else
                      MlError.fail (MlError.InvalidInput,
                        "OneHotEncoder inverseTransform found invalid indicator pattern")
                in
                  RealArray.update (out, oBase + j, decoded);
                  featLp (j + 1, off + k)
                end
          in
            featLp (0, 0);
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun oneHotCategories (enc : one_hot_encoder) : Tensor.f64 vector = #categories enc

  fun fromOneHotSpec {categories, handleUnknown} : one_hot_encoder =
    let
      val () =
        if handleUnknown <> "error" andalso handleUnknown <> "ignore" then
          MlError.fail (MlError.InvalidConfig,
            "OneHotEncoder handleUnknown must be \"error\" or \"ignore\"")
        else ()
      val (p, vecs) = checkSortedCategories ("OneHotEncoder", categories)
      val tot = Vector.foldl (fn (v, acc) => IntInf.+ (acc, IntInf.fromInt (RealVector.length v)))
                  (IntInf.fromInt 0) vecs
      val () =
        if tot > IntInf.fromInt (#maxFeatures MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded, "OneHotEncoder total output features exceed maxFeatures")
        else ()
    in
      {
        categories = Vector.tabulate (p, fn j => Tensor.fromRealVector ([RealVector.length (Vector.sub (vecs, j))], Vector.sub (vecs, j))),
        handleUnknown = handleUnknown,
        nFeatures = p,
        nFeaturesOut = IntInf.toInt tot
      }
    end

  (* ---- OrdinalEncoder ---- *)

  fun fitOrdinalEncoder ({handleUnknown, unknownValue}
                         : {handleUnknown : string, unknownValue : real option})
                        (x : Tensor.f64) : ordinal_encoder =
    let
      val () =
        if handleUnknown = "error" then ()
        else if handleUnknown = "use_encoded_value" then
          (case unknownValue of
             NONE => MlError.fail (MlError.InvalidConfig,
                       "OrdinalEncoder with \"use_encoded_value\" requires SOME unknownValue")
           | SOME v =>
               if not (Real.isFinite v) then
                 MlError.fail (MlError.InvalidConfig, "unknownValue must be finite")
               else ())
        else
          MlError.fail (MlError.InvalidConfig,
            "OrdinalEncoder handleUnknown must be \"error\" or \"use_encoded_value\"")
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val cats = Vector.tabulate (p, fn j =>
        let
          val arr = Array.tabulate (n, fn r => RealVector.sub (xv, r * p + j))
          val u = uniqueSortedReals arr
        in
          Tensor.fromRealVector ([RealVector.length u], u)
        end)
    in
      {
        categories = cats,
        handleUnknown = handleUnknown,
        unknownValue = unknownValue,
        nFeatures = p
      }
    end

  fun transformOrdinalEncoder (enc : ordinal_encoder) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures enc, x)
      val catVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (#categories enc, j)))
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                let
                  val v = RealVector.sub (xv, base + j)
                  val code =
                    case bsearchRealVec (Vector.sub (catVecs, j), v) of
                      SOME idx => Real.fromInt idx
                    | NONE =>
                        if #handleUnknown enc = "use_encoded_value" then
                          valOf (#unknownValue enc)
                        else
                          MlError.fail (MlError.InvalidInput,
                            "OrdinalEncoder encountered unknown category in feature " ^ Int.toString j)
                in
                  RealArray.update (out, base + j, code);
                  colLp (j + 1)
                end
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun inverseTransformOrdinalEncoder (enc : ordinal_encoder) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures enc, x)
      val catVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (#categories enc, j)))
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                let
                  val cv = Vector.sub (catVecs, j)
                  val k = RealVector.length cv
                  val code = RealVector.sub (xv, base + j)
                  val () =
                    if code < ~0.5 orelse code >= Real.fromInt k then
                      MlError.fail (MlError.InvalidInput,
                        "OrdinalEncoder inverseTransform index out of range")
                    else ()
                  val idx = Real.round code
                  val () =
                    if not (Real.== (Real.fromInt idx, code)) orelse idx < 0 orelse idx >= k then
                      MlError.fail (MlError.InvalidInput,
                        "OrdinalEncoder inverseTransform index out of range")
                    else ()
                in
                  RealArray.update (out, base + j, RealVector.sub (cv, idx));
                  colLp (j + 1)
                end
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun ordinalCategories (enc : ordinal_encoder) : Tensor.f64 vector = #categories enc

  fun fromOrdinalSpec {categories, handleUnknown, unknownValue} : ordinal_encoder =
    let
      val () =
        if handleUnknown = "error" then ()
        else if handleUnknown = "use_encoded_value" then
          (case unknownValue of
             NONE => MlError.fail (MlError.InvalidConfig, "missing unknownValue")
           | SOME v =>
               if not (Real.isFinite v) then
                 MlError.fail (MlError.InvalidConfig, "unknownValue must be finite")
               else ())
        else
          MlError.fail (MlError.InvalidConfig, "invalid handleUnknown")
      val (p, vecs) = checkSortedCategories ("OrdinalEncoder", categories)
    in
      {
        categories = Vector.tabulate (p, fn j => Tensor.fromRealVector ([RealVector.length (Vector.sub (vecs, j))], Vector.sub (vecs, j))),
        handleUnknown = handleUnknown,
        unknownValue = unknownValue,
        nFeatures = p
      }
    end

  (* ---- TargetEncoder (Cross-fitted Empirical-Bayes Shrinkage over MlSplit) ---- *)

  fun validateTargetEncoderConfig ({cv, smooth, seed}
                                   : {cv : int, smooth : real option, seed : Word64.word}) : unit =
    (ignore seed;
     if cv < 2 then
       MlError.fail (MlError.InvalidConfig, "TargetEncoder cv must be >= 2")
     else
       case smooth of
         NONE => ()
       | SOME s =>
           if not (Real.isFinite s) orelse s < 0.0 then
             MlError.fail (MlError.InvalidConfig, "TargetEncoder smooth must be finite and >= 0.0")
           else ())

  fun bsearchI64Vec (v : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
        let val mid = lo + (hi - lo) div 2
        in
          case Int64.compare (x, Vector.sub (v, mid)) of
            EQUAL => mid
          | LESS => go (lo, mid - 1)
          | GREATER => go (mid + 1, hi)
        end
    in
      go (0, Vector.length v - 1)
    end

  fun fitSingleFeatureTargetCol (cats : RealVector.vector, xCol : real array, yCol : real array,
                                 n : int, smoothOpt : real option) : real vector * real =
    let
      val k = RealVector.length cats
      val (yMean, _, _) = colMeanStd (fn i => Array.sub (yCol, i), n)
      val counts = Array.array (k, 0)
      val sumY = Array.array (k, 0.0)
      val catIdx = Array.array (n, ~1)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let
                val yi = Array.sub (yCol, i)
                val xi = Array.sub (xCol, i)
              in
                (case bsearchRealVec (cats, xi) of
                   SOME c =>
                     (Array.update (catIdx, i, c);
                      Array.update (counts, c, Array.sub (counts, c) + 1);
                      Array.update (sumY, c, Array.sub (sumY, c) + (yi - yMean)))
                 | NONE => ());
                lp (i + 1)
              end
        in lp 0 end
      val catMeans = Array.tabulate (k, fn c =>
        let val cnt = Array.sub (counts, c)
        in if cnt <= 0 then yMean else yMean + Array.sub (sumY, c) / Real.fromInt cnt end)
      val encs =
        case smoothOpt of
          SOME m =>
            Vector.tabulate (k, fn c =>
              let
                val nc = Real.fromInt (Array.sub (counts, c))
                val denom = nc + m
                val lam = if denom <= 0.0 then 0.0 else nc / denom
              in
                yMean + lam * (Array.sub (catMeans, c) - yMean)
              end)
        | NONE =>
            (* Empirical Bayes shrinkage: m = var_within / var_between (Micci-Barreca / sklearn auto) *)
            let
              fun sumBetween (c, acc, nNonEmpty) =
                if c >= k then (acc, nNonEmpty)
                else if Array.sub (counts, c) <= 0 then sumBetween (c + 1, acc, nNonEmpty)
                else
                  let
                    val d = Array.sub (catMeans, c) - yMean
                    val nc = Real.fromInt (Array.sub (counts, c))
                  in
                    sumBetween (c + 1, acc + nc * d * d, nNonEmpty + 1)
                  end
              val (ssBetween, _) = sumBetween (0, 0.0, 0)
              val varBetween = ssBetween / Real.fromInt n
              (* Two-pass within-category sum of squared deviations avoids catastrophic cancellation *)
              fun sumWithin (i, acc) =
                if i >= n then acc
                else
                  let
                    val c = Array.sub (catIdx, i)
                  in
                    if c < 0 orelse Array.sub (counts, c) <= 1 then sumWithin (i + 1, acc)
                    else
                      let val d = Array.sub (yCol, i) - Array.sub (catMeans, c)
                      in sumWithin (i + 1, acc + d * d) end
                  end
              val ssWithin = sumWithin (0, 0.0)
              val varWithin = ssWithin / Real.fromInt n
            in
              if varBetween <= 1.0e~12 then
                Vector.tabulate (k, fn _ => yMean)
              else
                let
                  val m = varWithin / varBetween
                in
                  Vector.tabulate (k, fn c =>
                    let
                      val nc = Real.fromInt (Array.sub (counts, c))
                      val denom = nc + m
                      val lam = if denom <= 0.0 then 0.0 else nc / denom
                    in
                      yMean + lam * (Array.sub (catMeans, c) - yMean)
                    end)
                end
            end
    in
      (encs, yMean)
    end

  fun fitTargetEncoderCore (cfg as {cv, smooth, seed} : {cv : int, smooth : real option, seed : Word64.word},
                            x : Tensor.f64, yTargets : Tensor.f64, isClass : bool, yClsOpt : Tensor.i64 option,
                            wantCrossFitOut : bool) : target_encoder * Tensor.f64 option =
    let
      val () = validateTargetEncoderConfig cfg
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val nTargets =
        case Tensor.shape yTargets of
          [r, t] => if r <> n then MlError.fail (MlError.ShapeMismatch, "target rows mismatch") else t
        | _ => MlError.fail (MlError.ShapeMismatch, "internal target matrix shape error")
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val yv = Tensor.toRealVector (Tensor.contiguous yTargets)
      val cats = Vector.tabulate (p, fn j =>
        let val arr = Array.tabulate (n, fn r => RealVector.sub (xv, r * p + j))
        in uniqueSortedReals arr end)
      val nOutInf = IntInf.* (IntInf.fromInt p, IntInf.fromInt nTargets)
      val () =
        if IntInf.> (nOutInf, IntInf.fromInt (#maxFeatures MlError.defaultLimits)) then
          MlError.fail (MlError.LimitExceeded, "TargetEncoder output features exceed maxFeatures")
        else ()
      val nOut = IntInf.toInt nOutInf
      val () = if wantCrossFitOut then checkDenseBytes ("TargetEncoder output", n, nOut) else ()
      val fullMeans = RealArray.array (nTargets, 0.0)
      val fullEncs = Vector.tabulate (p, fn j =>
        let
          val cvJ = Vector.sub (cats, j)
          val k = RealVector.length cvJ
          val xCol = Array.tabulate (n, fn r => RealVector.sub (xv, r * p + j))
          val encMat = RealArray.array (k * nTargets, 0.0)
          fun tLp t =
            if t >= nTargets then ()
            else
              let
                val yCol = Array.tabulate (n, fn r => RealVector.sub (yv, r * nTargets + t))
                val (encsT, ym) = fitSingleFeatureTargetCol (cvJ, xCol, yCol, n, smooth)
                val () = if j = 0 then RealArray.update (fullMeans, t, ym) else ()
                fun fillC c =
                  if c >= k then ()
                  else (RealArray.update (encMat, c * nTargets + t, Vector.sub (encsT, c)); fillC (c + 1))
              in
                fillC 0;
                tLp (t + 1)
              end
          val () = tLp 0
        in
          Tensor.fromRealVector ([k, nTargets], RealArray.vector encMat)
        end)
      val enc : target_encoder = {
        categories = Vector.tabulate (p, fn j =>
          let val cvJ = Vector.sub (cats, j)
          in Tensor.fromRealVector ([RealVector.length cvJ], cvJ) end),
        encodings = fullEncs,
        targetMeans = Tensor.fromRealVector ([nTargets], RealArray.vector fullMeans),
        nFeatures = p,
        nTargets = nTargets
      }
      val outOpt =
        if not wantCrossFitOut then NONE
        else
          let
            val folds =
              case (isClass, yClsOpt) of
                (true, SOME yc) => MlSplit.stratifiedKFold {y = yc, nSplits = cv, shuffle = true, seed = seed}
              | _ => MlSplit.kFold {nSamples = n, nSplits = cv, shuffle = true, seed = seed}
            val outArr = RealArray.array (n * nOut, 0.0)
            fun runFold f =
              if f >= Vector.length folds then ()
              else
                let
                  val {train, test} = Vector.sub (folds, f)
                  val trV = Tensor.toVector train
                  val teV = Tensor.toVector test
                  val nTr = Vector.length trV
                  val nTe = Vector.length teV
                  val trIdx = Vector.tabulate (nTr, fn i => Int64.toInt (Vector.sub (trV, i)))
                  val teIdx = Vector.tabulate (nTe, fn i => Int64.toInt (Vector.sub (teV, i)))
                  fun featLp j =
                    if j >= p then ()
                    else
                      let
                        val xTrCol = Array.tabulate (nTr, fn i => RealVector.sub (xv, Vector.sub (trIdx, i) * p + j))
                        val trCats = uniqueSortedReals (Array.tabulate (nTr, fn i => Array.sub (xTrCol, i)))
                        fun tLp t =
                          if t >= nTargets then ()
                          else
                            let
                              val yTrCol = Array.tabulate (nTr, fn i => RealVector.sub (yv, Vector.sub (trIdx, i) * nTargets + t))
                              val (encsT, ym) = fitSingleFeatureTargetCol (trCats, xTrCol, yTrCol, nTr, smooth)
                              fun writeTest i =
                                if i >= nTe then ()
                                else
                                  let
                                    val row = Vector.sub (teIdx, i)
                                    val v = RealVector.sub (xv, row * p + j)
                                    val eVal =
                                      case bsearchRealVec (trCats, v) of
                                        SOME c => Vector.sub (encsT, c)
                                      | NONE => ym
                                  in
                                    RealArray.update (outArr, row * nOut + j * nTargets + t, eVal);
                                    writeTest (i + 1)
                                  end
                            in
                              writeTest 0;
                              tLp (t + 1)
                            end
                      in
                        tLp 0;
                        featLp (j + 1)
                      end
                in
                  featLp 0;
                  runFold (f + 1)
                end
            val () = runFold 0
          in
            SOME (Tensor.fromRealVector ([n, nOut], RealArray.vector outArr))
          end
    in
      (enc, outOpt)
    end

  fun buildClassTargets (n : int, y : Tensor.i64) : Tensor.f64 =
    let
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "TargetEncoder classification requires >= 2 classes")
        else ()
      val cv = Tensor.toVector classes
      val yv = Tensor.toVector y
      val nT = if k = 2 then 1 else k
      val out = RealArray.array (n * nT, 0.0)
      fun lp i =
        if i >= n then ()
        else
          let
            val yi = Vector.sub (yv, i)
          in
            if k = 2 then
              RealArray.update (out, i, if yi = Vector.sub (cv, 1) then 1.0 else 0.0)
            else
              let
                val cIdx = bsearchI64Vec (cv, yi)
              in
                RealArray.update (out, i * nT + cIdx, 1.0)
              end;
            lp (i + 1)
          end
      val () = lp 0
    in
      Tensor.fromRealVector ([n, nT], RealArray.vector out)
    end

  fun fitTransformTargetEncoderClass cfg (x, y) : target_encoder * Tensor.f64 =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val yMat = buildClassTargets (n, y)
      val (enc, outOpt) = fitTargetEncoderCore (cfg, x, yMat, true, SOME y, true)
    in
      (enc, valOf outOpt)
    end

  fun fitTargetEncoderClass cfg (x, y) : target_encoder =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val yMat = buildClassTargets (n, y)
      val (enc, _) = fitTargetEncoderCore (cfg, x, yMat, true, SOME y, false)
    in
      enc
    end

  fun fitTransformTargetEncoderReg cfg (x, y) : target_encoder * Tensor.f64 =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val yMat = Tensor.reshape (y, [n, 1])
      val (enc, outOpt) = fitTargetEncoderCore (cfg, x, yMat, false, NONE, true)
    in
      (enc, valOf outOpt)
    end

  fun fitTargetEncoderReg cfg (x, y) : target_encoder =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val yMat = Tensor.reshape (y, [n, 1])
      val (enc, _) = fitTargetEncoderCore (cfg, x, yMat, false, NONE, false)
    in
      enc
    end

  fun transformTargetEncoder (enc : target_encoder) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures enc, x)
      val nT = #nTargets enc
      val nOut = p * nT
      val () = checkDenseBytes ("TargetEncoder output", n, nOut)
      val catVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (#categories enc, j)))
      val encVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (#encodings enc, j)))
      val tMeans = Tensor.toRealVector (#targetMeans enc)
      val out = RealArray.array (n * nOut, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val xBase = r * p
            val oBase = r * nOut
            fun featLp j =
              if j >= p then ()
              else
                let
                  val v = RealVector.sub (xv, xBase + j)
                  val cv = Vector.sub (catVecs, j)
                  val ev = Vector.sub (encVecs, j)
                  val fOff = oBase + j * nT
                in
                  (case bsearchRealVec (cv, v) of
                     SOME c =>
                       let
                         val eBase = c * nT
                         fun tLp t =
                           if t >= nT then ()
                           else (RealArray.update (out, fOff + t, RealVector.sub (ev, eBase + t)); tLp (t + 1))
                       in tLp 0 end
                   | NONE =>
                       let
                         fun tLp t =
                           if t >= nT then ()
                           else (RealArray.update (out, fOff + t, RealVector.sub (tMeans, t)); tLp (t + 1))
                       in tLp 0 end);
                  featLp (j + 1)
                end
          in
            featLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, nOut], RealArray.vector out)
    end

  fun targetEncoderParams (enc : target_encoder) =
    {
      categories = #categories enc,
      encodings = #encodings enc,
      targetMeans = #targetMeans enc,
      nFeatures = #nFeatures enc,
      nTargets = #nTargets enc
    }

  fun fromTargetEncoderSpec {categories, encodings, targetMeans, nFeatures, nTargets} : target_encoder =
    let
      val () =
        if nFeatures <= 0 orelse nTargets <= 0 then
          MlError.fail (MlError.InvalidConfig, "nFeatures and nTargets must be positive")
        else if Vector.length categories <> nFeatures orelse Vector.length encodings <> nFeatures then
          MlError.fail (MlError.ShapeMismatch, "categories and encodings vector lengths must match nFeatures")
        else ()
      val (p, catVecs) = checkSortedCategories ("TargetEncoder", categories)
      val (tmv, nt) = validate1dVec ("TargetEncoder targetMeans", true, false, targetMeans)
      val () =
        if nt <> nTargets then
          MlError.fail (MlError.ShapeMismatch, "targetMeans length does not match nTargets")
        else ()
      val encChecked = Vector.tabulate (p, fn j =>
        let
          val k = RealVector.length (Vector.sub (catVecs, j))
          val e = Vector.sub (encodings, j)
          val (er, ec) = MlMatrix.validateDense2d {allowNaN = false} e
        in
          if er <> k orelse ec <> nTargets then
            MlError.fail (MlError.ShapeMismatch, "TargetEncoder encodings table shape mismatch")
          else
            Tensor.contiguous e
        end)
      val outInf = IntInf.* (IntInf.fromInt nFeatures, IntInf.fromInt nTargets)
      val () =
        if outInf > IntInf.fromInt (#maxFeatures MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded, "TargetEncoder output features exceed maxFeatures")
        else ()
    in
      {
        categories = Vector.tabulate (p, fn j =>
          let val cvJ = Vector.sub (catVecs, j)
          in Tensor.fromRealVector ([RealVector.length cvJ], cvJ) end),
        encodings = encChecked,
        targetMeans = Tensor.fromRealVector ([nTargets], tmv),
        nFeatures = p,
        nTargets = nTargets
      }
    end

  (* ---- KBinsDiscretizer ---- *)

  fun kmeans1dCenters (sorted : real array, nBins : int) : real array =
    let
      val n = Array.length sorted
      val lo = Array.sub (sorted, 0)
      val hi = Array.sub (sorted, n - 1)
    in
      if hi <= lo then Array.tabulate (nBins, fn _ => lo)
      else
        let
          val centers = Array.tabulate (nBins, fn b =>
            lo + (Real.fromInt b + 0.5) * (hi - lo) / Real.fromInt nBins)
          val sums = Array.array (nBins, 0.0)
          val cnts = Array.array (nBins, 0)
          fun iter it =
            if it >= 25 then ()
            else
              let
                fun clear b =
                  if b >= nBins then ()
                  else (Array.update (sums, b, 0.0); Array.update (cnts, b, 0); clear (b + 1))
                val () = clear 0
                fun assign i =
                  if i >= n then ()
                  else
                    let
                      val v = Array.sub (sorted, i)
                      fun bestB (b, curB, curD) =
                        if b >= nBins then curB
                        else
                          let val d = Real.abs (v - Array.sub (centers, b))
                          in if d < curD then bestB (b + 1, b, d) else bestB (b + 1, curB, curD) end
                      val b = bestB (1, 0, Real.abs (v - Array.sub (centers, 0)))
                    in
                      Array.update (sums, b, Array.sub (sums, b) + v);
                      Array.update (cnts, b, Array.sub (cnts, b) + 1);
                      assign (i + 1)
                    end
                val () = assign 0
                fun updateB (b, maxShift) =
                  if b >= nBins then maxShift
                  else
                    let val cnt = Array.sub (cnts, b)
                    in
                      if cnt <= 0 then updateB (b + 1, maxShift)
                      else
                        let
                          val nc = Array.sub (sums, b) / Real.fromInt cnt
                          val sh = Real.abs (nc - Array.sub (centers, b))
                        in
                          Array.update (centers, b, nc);
                          updateB (b + 1, Real.max (maxShift, sh))
                        end
                    end
                val maxSh = updateB (0, 0.0)
              in
                if maxSh <= 1.0e~12 then () else iter (it + 1)
              end
          val () = iter 0
          val () = ArraySort.sort Real.compare centers
        in
          centers
        end
    end

  fun dedupEdges (edges : real array, span : real) : RealVector.vector =
    let
      val m = Array.length edges
      val tol = if Real.isFinite span andalso span > 0.0 then 1.0e~12 * span else 0.0
      fun lp (i, prevOpt, accRev) =
        if i >= m then RealVector.fromList (List.rev accRev)
        else
          let val v = Array.sub (edges, i)
          in
            case prevOpt of
              NONE => lp (i + 1, SOME v, v :: accRev)
            | SOME p =>
                if v <= p + tol then lp (i + 1, prevOpt, accRev)
                else lp (i + 1, SOME v, v :: accRev)
          end
      val v = lp (0, NONE, [])
    in
      if RealVector.length v >= 2 then v
      else
        let val x0 = Array.sub (edges, 0)
        in RealVector.fromList [x0 - 0.5, x0 + 0.5] end
    end

  fun fitKBinsDiscretizer ({nBins, strategy, encode}
                           : {nBins : int, strategy : string, encode : string})
                          (x : Tensor.f64) : kbins_discretizer =
    let
      val () =
        if nBins < 2 then
          MlError.fail (MlError.InvalidConfig, "KBinsDiscretizer nBins must be >= 2")
        else if nBins > #maxBins MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "KBinsDiscretizer nBins exceeds maxBins")
        else if strategy <> "uniform" andalso strategy <> "quantile" andalso strategy <> "kmeans" then
          MlError.fail (MlError.InvalidConfig,
            "KBinsDiscretizer strategy must be \"uniform\", \"quantile\", or \"kmeans\"")
        else if encode <> "ordinal" andalso encode <> "onehot-dense" then
          MlError.fail (MlError.InvalidConfig,
            "KBinsDiscretizer encode must be \"ordinal\" or \"onehot-dense\"")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val edgesVec = Vector.tabulate (p, fn j =>
        let
          val sorted = extractSortedCol (xv, n, p, j)
          val lo = Array.sub (sorted, 0)
          val hi = Array.sub (sorted, n - 1)
          val span = hi - lo
          val finiteSpan = Real.isFinite span
          val rawEdges =
            if hi <= lo then Array.fromList [lo - 0.5, lo + 0.5]
            else if strategy = "uniform" then
              Array.tabulate (nBins + 1, fn b =>
                let val frac = Real.fromInt b / Real.fromInt nBins
                in if finiteSpan then lo + frac * span else (1.0 - frac) * lo + frac * hi end)
            else if strategy = "quantile" then
              Array.tabulate (nBins + 1, fn b =>
                linearQuantileSorted (sorted, Real.fromInt b / Real.fromInt nBins))
            else
              let
                val c = kmeans1dCenters (sorted, nBins)
              in
                Array.tabulate (nBins + 1, fn b =>
                  if b = 0 then lo
                  else if b = nBins then hi
                  else 0.5 * (Array.sub (c, b - 1) + Array.sub (c, b)))
              end
          val clean = dedupEdges (rawEdges, if finiteSpan then span else 0.0)
        in
          Tensor.fromRealVector ([RealVector.length clean], clean)
        end)
      val () =
        if encode = "onehot-dense" then
          let
            val totOut = Vector.foldl (fn (t, acc) =>
              IntInf.+ (acc, IntInf.fromInt (Tensor.size t - 1))) (IntInf.fromInt 0) edgesVec
          in
            if IntInf.> (totOut, IntInf.fromInt (#maxFeatures MlError.defaultLimits)) then
              MlError.fail (MlError.LimitExceeded, "KBinsDiscretizer one-hot output exceeds maxFeatures")
            else ()
          end
        else ()
    in
      {binEdges = edgesVec, encode = encode, nFeatures = p}
    end

  fun findBinIndex (edges : RealVector.vector, v : real) : int =
    let
      val nb = RealVector.length edges - 1
    in
      if nb <= 1 orelse v < RealVector.sub (edges, 1) then 0
      else if v >= RealVector.sub (edges, nb - 1) then nb - 1
      else
        let
          (* Smallest idx in [1, nb - 1] with v < edges[idx] *)
          fun go (lo, hi) =
            if lo >= hi then lo - 1
            else
              let val mid = lo + (hi - lo) div 2
              in if v < RealVector.sub (edges, mid) then go (lo, mid) else go (mid + 1, hi) end
        in
          go (1, nb - 1)
        end
    end

  fun transformKBinsDiscretizer (m : kbins_discretizer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (false, #nFeatures m, x)
      val edgeVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (#binEdges m, j)))
    in
      if #encode m = "ordinal" then
        let
          val out = RealArray.array (n * p, 0.0)
          fun rowLp r =
            if r >= n then ()
            else
              let
                val base = r * p
                fun colLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (out, base + j,
                       Real.fromInt (findBinIndex (Vector.sub (edgeVecs, j), RealVector.sub (xv, base + j))));
                     colLp (j + 1))
              in
                colLp 0;
                rowLp (r + 1)
              end
          val () = rowLp 0
        in
          Tensor.fromRealVector ([n, p], RealArray.vector out)
        end
      else
        let
          val offsets = Array.array (p, 0)
          val nOut =
            let
              fun lp (j, acc) =
                if j >= p then acc
                else
                  let val nb = RealVector.length (Vector.sub (edgeVecs, j)) - 1
                  in Array.update (offsets, j, acc); lp (j + 1, acc + nb) end
            in lp (0, 0) end
          val () = checkDenseBytes ("KBinsDiscretizer output", n, nOut)
          val out = RealArray.array (n * nOut, 0.0)
          fun rowLp r =
            if r >= n then ()
            else
              let
                val xBase = r * p
                val oBase = r * nOut
                fun colLp j =
                  if j >= p then ()
                  else
                    let val b = findBinIndex (Vector.sub (edgeVecs, j), RealVector.sub (xv, xBase + j))
                    in
                      RealArray.update (out, oBase + Array.sub (offsets, j) + b, 1.0);
                      colLp (j + 1)
                    end
              in
                colLp 0;
                rowLp (r + 1)
              end
          val () = rowLp 0
        in
          Tensor.fromRealVector ([n, nOut], RealArray.vector out)
        end
    end

  fun inverseTransformKBinsDiscretizer (m : kbins_discretizer) (x : Tensor.f64) : Tensor.f64 =
    let
      val p = #nFeatures m
      val edgeVecs = Vector.tabulate (p, fn j => Tensor.toRealVector (Vector.sub (#binEdges m, j)))
      fun midPoint (ev, b) = 0.5 * (RealVector.sub (ev, b) + RealVector.sub (ev, b + 1))
    in
      if #encode m = "ordinal" then
        let
          val (n, px, xv) = checkTransformInput (false, p, x)
          val out = RealArray.array (n * px, 0.0)
          fun rowLp r =
            if r >= n then ()
            else
              let
                val base = r * px
                fun colLp j =
                  if j >= px then ()
                  else
                    let
                      val ev = Vector.sub (edgeVecs, j)
                      val nb = RealVector.length ev - 1
                      val code = RealVector.sub (xv, base + j)
                      val () =
                        if code < ~0.5 orelse code >= Real.fromInt nb then
                          MlError.fail (MlError.InvalidInput, "KBinsDiscretizer bin index out of range")
                        else ()
                      val b = Real.round code
                      val () =
                        if not (Real.== (Real.fromInt b, code)) orelse b < 0 orelse b >= nb then
                          MlError.fail (MlError.InvalidInput, "KBinsDiscretizer bin index out of range")
                        else ()
                    in
                      RealArray.update (out, base + j, midPoint (ev, b));
                      colLp (j + 1)
                    end
              in
                colLp 0;
                rowLp (r + 1)
              end
          val () = rowLp 0
        in
          Tensor.fromRealVector ([n, px], RealArray.vector out)
        end
      else
        let
          val expectedCols =
            Vector.foldl (fn (ev, acc) => acc + (RealVector.length ev - 1)) 0 edgeVecs
          val (n, _, xv) = checkTransformInput (false, expectedCols, x)
          val out = RealArray.array (n * p, 0.0)
          fun rowLp r =
            if r >= n then ()
            else
              let
                val xBase = r * expectedCols
                val oBase = r * p
                fun colLp (j, off) =
                  if j >= p then ()
                  else
                    let
                      val ev = Vector.sub (edgeVecs, j)
                      val nb = RealVector.length ev - 1
                      fun bestBin (b, bestB, bestV) =
                        if b >= nb then bestB
                        else
                          let val v = RealVector.sub (xv, xBase + off + b)
                          in if v > bestV then bestBin (b + 1, b, v) else bestBin (b + 1, bestB, bestV) end
                      val b = bestBin (1, 0, RealVector.sub (xv, xBase + off))
                    in
                      RealArray.update (out, oBase + j, midPoint (ev, b));
                      colLp (j + 1, off + nb)
                    end
              in
                colLp (0, 0);
                rowLp (r + 1)
              end
          val () = rowLp 0
        in
          Tensor.fromRealVector ([n, p], RealArray.vector out)
        end
    end

  fun kbinsParams (m : kbins_discretizer) =
    {binEdges = #binEdges m, encode = #encode m, nFeatures = #nFeatures m}

  fun fromKBinsSpec {binEdges, encode} : kbins_discretizer =
    let
      val () =
        if encode <> "ordinal" andalso encode <> "onehot-dense" then
          MlError.fail (MlError.InvalidConfig, "invalid KBinsDiscretizer encode mode")
        else ()
      val p = Vector.length binEdges
      val () =
        if p <= 0 then MlError.fail (MlError.EmptyData, "binEdges is empty")
        else if p > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "binEdges exceeds maxFeatures")
        else ()
      val checked = Vector.tabulate (p, fn j =>
        let
          val (ev, k) = validate1dVec ("KBinsDiscretizer binEdges", true, false, Vector.sub (binEdges, j))
          val () =
            if k < 2 then MlError.fail (MlError.InvalidInput, "binEdges must have >= 2 edges")
            else ()
          fun chk i =
            if i + 1 >= k then ()
            else if RealVector.sub (ev, i) >= RealVector.sub (ev, i + 1) then
              MlError.fail (MlError.InvalidInput, "binEdges must be strictly increasing")
            else chk (i + 1)
          val () = chk 0
        in
          Tensor.fromRealVector ([k], ev)
        end)
    in
      {binEdges = checked, encode = encode, nFeatures = p}
    end

  (* ---- SimpleImputer ---- *)

  fun fitSimpleImputer ({strategy} : {strategy : impute_strategy}) (x : Tensor.f64) : simple_imputer =
    let
      val () =
        case strategy of
          ImputeConstant c =>
            if not (Real.isFinite c) then
              MlError.fail (MlError.InvalidConfig, "ImputeConstant value must be finite")
            else ()
        | _ => ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val stats = RealArray.array (p, 0.0)
      fun fitCol j =
        if j >= p then ()
        else
          let
            val stat =
              case strategy of
                ImputeConstant c => c
              | _ =>
                  let
                    fun collect (r, acc) =
                      if r >= n then List.rev acc
                      else
                        let val v = RealVector.sub (xv, r * p + j)
                        in if Real.isNan v then collect (r + 1, acc) else collect (r + 1, normZero v :: acc) end
                    val obs = collect (0, [])
                    val m = List.length obs
                  in
                    if m = 0 then
                      MlError.fail (MlError.InvalidInput,
                        "SimpleImputer encountered all-NaN feature " ^ Int.toString j)
                    else
                      case strategy of
                        ImputeMean =>
                          let
                            val obsArr = Array.fromList obs
                            val (mu, _, _) = colMeanStd (fn i => Array.sub (obsArr, i), m)
                          in mu end
                      | ImputeMedian =>
                          let
                            val arr = Array.fromList obs
                            val () = ArraySort.sort Real.compare arr
                          in
                            linearQuantileSorted (arr, 0.5)
                          end
                      | ImputeMostFrequent =>
                          let
                            val arr = Array.fromList obs
                            val () = ArraySort.sort Real.compare arr
                            fun modeLp (i, curVal, curCnt, bestVal, bestCnt) =
                              if i >= m then
                                if curCnt > bestCnt then curVal else bestVal
                              else
                                let val v = Array.sub (arr, i)
                                in
                                  if Real.== (v, curVal) then
                                    modeLp (i + 1, curVal, curCnt + 1, bestVal, bestCnt)
                                  else if curCnt > bestCnt then
                                    modeLp (i + 1, v, 1, curVal, curCnt)
                                  else
                                    modeLp (i + 1, v, 1, bestVal, bestCnt)
                                end
                          in
                            modeLp (1, Array.sub (arr, 0), 1, Array.sub (arr, 0), 0)
                          end
                      | ImputeConstant c => c
                  end
          in
            RealArray.update (stats, j, stat);
            fitCol (j + 1)
          end
      val () = fitCol 0
    in
      {
        statistics = Tensor.fromRealVector ([p], RealArray.vector stats),
        nFeatures = p
      }
    end

  fun transformSimpleImputer (m : simple_imputer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (true, #nFeatures m, x)
      val sv = Tensor.toRealVector (#statistics m)
      val out = RealArray.array (n * p, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val base = r * p
            fun colLp j =
              if j >= p then ()
              else
                let
                  val v = RealVector.sub (xv, base + j)
                  val fillV = if Real.isNan v then RealVector.sub (sv, j) else v
                in
                  RealArray.update (out, base + j, fillV);
                  colLp (j + 1)
                end
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun simpleImputerStats (m : simple_imputer) =
    {statistics = #statistics m, nFeatures = #nFeatures m}

  fun fromSimpleImputerSpec {statistics} : simple_imputer =
    let
      val (sv, p) = validate1dVec ("SimpleImputer statistics", true, false, statistics)
    in
      {statistics = Tensor.fromRealVector ([p], sv), nFeatures = p}
    end

  (* ---- KnnImputer (nan-Euclidean + MlNeighbors) ---- *)

  fun fitKnnImputer ({nNeighbors, weights} : {nNeighbors : int, weights : MlNeighbors.weight_mode})
                    (x : Tensor.f64) : knn_imputer =
    let
      val () =
        if nNeighbors < 1 then
          MlError.fail (MlError.InvalidConfig, "KnnImputer nNeighbors must be >= 1")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val xc = Tensor.contiguous x
      val xv = Tensor.toRealVector xc
      fun checkCol j =
        if j >= p then ()
        else
          let
            fun hasFinite r =
              if r >= n then false
              else if Real.isFinite (RealVector.sub (xv, r * p + j)) then true
              else hasFinite (r + 1)
          in
            if hasFinite 0 then checkCol (j + 1)
            else MlError.fail (MlError.InvalidInput,
                   "KnnImputer encountered all-NaN column " ^ Int.toString j)
          end
      val () = checkCol 0
    in
      {
        xTrain = xc,
        nTrain = n,
        nFeatures = p,
        nNeighbors = nNeighbors,
        weights = weights
      }
    end

  fun nanEuclidDist (u : RealVector.vector, uOff : int, v : RealVector.vector, vOff : int, p : int) : real option =
    let
      fun findMax (j, mx, shared) =
        if j >= p then (mx, shared)
        else
          let
            val a = RealVector.sub (u, uOff + j)
            val b = RealVector.sub (v, vOff + j)
          in
            if Real.isNan a orelse Real.isNan b then findMax (j + 1, mx, shared)
            else findMax (j + 1, Real.max (mx, Real.abs (a - b)), shared + 1)
          end
      val (mx, shared) = findMax (0, 0.0, 0)
    in
      if shared = 0 then NONE
      else if mx <= 0.0 then SOME 0.0
      else if not (Real.isFinite mx) then
        let
          fun findAbs (j, ma) =
            if j >= p then ma
            else
              let
                val a = RealVector.sub (u, uOff + j)
                val b = RealVector.sub (v, vOff + j)
              in
                if Real.isNan a orelse Real.isNan b then findAbs (j + 1, ma)
                else findAbs (j + 1, Real.max (ma, Real.max (Real.abs a, Real.abs b)))
              end
          val ma = Real.max (1.0, findAbs (0, 0.0))
          fun lp (j, sumSq) =
            if j >= p then SOME (ma * Math.sqrt (Real.fromInt p / Real.fromInt shared * sumSq))
            else
              let
                val a = RealVector.sub (u, uOff + j)
                val b = RealVector.sub (v, vOff + j)
              in
                if Real.isNan a orelse Real.isNan b then lp (j + 1, sumSq)
                else let val d = (a / ma) - (b / ma) in lp (j + 1, sumSq + d * d) end
              end
        in
          lp (0, 0.0)
        end
      else
        let
          fun lp (j, sumSq) =
            if j >= p then SOME (mx * Math.sqrt (Real.fromInt p / Real.fromInt shared * sumSq))
            else
              let
                val a = RealVector.sub (u, uOff + j)
                val b = RealVector.sub (v, vOff + j)
              in
                if Real.isNan a orelse Real.isNan b then lp (j + 1, sumSq)
                else let val d = (a - b) / mx in lp (j + 1, sumSq + d * d) end
              end
        in
          lp (0, 0.0)
        end
    end

  fun transformKnnImputer (m : knn_imputer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xv) = checkTransformInput (true, #nFeatures m, x)
      val nTr = #nTrain m
      val trv = Tensor.toRealVector (#xTrain m)
      val k = #nNeighbors m
      val colMeans = RealVector.tabulate (p, fn j =>
        let
          fun lp (r, acc) =
            if r >= nTr then acc
            else
              let val v = RealVector.sub (trv, r * p + j)
              in if Real.isNan v then lp (r + 1, acc) else lp (r + 1, v :: acc) end
          val obs = lp (0, [])
          val cnt = List.length obs
        in
          if cnt = 0 then 0.0
          else
            let
              val arr = Array.fromList obs
              val (mu, _, _) = colMeanStd (fn i => Array.sub (arr, i), cnt)
            in mu end
        end)
      val trainComplete =
        let
          val tot = nTr * p
          fun lp i = if i >= tot then true else (not (Real.isNan (RealVector.sub (trv, i)))) andalso lp (i + 1)
        in lp 0 end
      val out = RealArray.array (n * p, 0.0)
      fun weightedImpute (distsVals : (real * real) list) : real =
        let
          val arr = Array.fromList distsVals
          val () = ArraySort.sort (fn ((d1, _), (d2, _)) => Real.compare (d1, d2)) arr
          val mUse = Int.min (k, Array.length arr)
        in
          case #weights m of
            MlNeighbors.UniformWeights =>
              let
                fun lp (i, acc) = if i >= mUse then acc / Real.fromInt mUse else lp (i + 1, acc + #2 (Array.sub (arr, i)))
              in lp (0, 0.0) end
          | MlNeighbors.DistanceWeights =>
              let
                fun checkZero (i, zSum, zCnt) =
                  if i >= mUse then (zSum, zCnt)
                  else
                    let val (d, v) = Array.sub (arr, i)
                    in if d <= 0.0 then checkZero (i + 1, zSum + v, zCnt + 1)
                       else checkZero (i + 1, zSum, zCnt) end
                val (zSum, zCnt) = checkZero (0, 0.0, 0)
              in
                if zCnt > 0 then zSum / Real.fromInt zCnt
                else
                  let
                    val dMin = #1 (Array.sub (arr, 0))
                    fun lp (i, wSum, wValSum) =
                      if i >= mUse then wValSum / wSum
                      else
                        let
                          val (d, v) = Array.sub (arr, i)
                          val w = dMin / d
                        in
                          lp (i + 1, wSum + w, wValSum + w * v)
                        end
                  in
                    lp (0, 0.0, 0.0)
                  end
              end
        end
      fun imputeRowDirect (r : int, missCols : int list) : unit =
        let
          val rBase = r * p
          val dists = Vector.tabulate (nTr, fn trR =>
            nanEuclidDist (xv, rBase, trv, trR * p, p))
        in
          List.app (fn mj =>
            let
              fun collect (trR, acc) =
                if trR >= nTr then acc
                else
                  let val tv = RealVector.sub (trv, trR * p + mj)
                  in
                    if Real.isNan tv then collect (trR + 1, acc)
                    else
                      case Vector.sub (dists, trR) of
                        NONE => collect (trR + 1, acc)
                      | SOME d => collect (trR + 1, (d, tv) :: acc)
                  end
              val cands = collect (0, [])
              val fillVal =
                case cands of
                  [] => RealVector.sub (colMeans, mj)
                | _ => weightedImpute cands
            in
              RealArray.update (out, rBase + mj, fillVal)
            end) missCols
        end
      (* Group missing rows by observed-column pattern so large shared-pattern batches build one KD-tree *)
      val groupsMap = ref (StringMap.empty : (int list * int list * int list) StringMap.map)
      fun scanRows r =
        if r >= n then ()
        else
          let
            val rBase = r * p
            fun splitCols (j, missRev, obsRev) =
              if j >= p then (List.rev missRev, List.rev obsRev)
              else
                let val v = RealVector.sub (xv, rBase + j)
                in
                  if Real.isNan v then splitCols (j + 1, j :: missRev, obsRev)
                  else (RealArray.update (out, rBase + j, v); splitCols (j + 1, missRev, j :: obsRev))
                end
            val (missCols, obsCols) = splitCols (0, [], [])
          in
            case missCols of
              [] => ()
            | _ =>
                if (not trainComplete) orelse List.null obsCols orelse nTr < k then
                  imputeRowDirect (r, missCols)
                else
                  let
                    val key = String.concatWith "," (List.map Int.toString obsCols)
                  in
                    case StringMap.find (!groupsMap, key) of
                      NONE => groupsMap := StringMap.insert (!groupsMap, key, ([r], missCols, obsCols))
                    | SOME (rs, mc, oc) => groupsMap := StringMap.insert (!groupsMap, key, (r :: rs, mc, oc))
                  end;
            scanRows (r + 1)
          end
      val () = scanRows 0
      val () =
        StringMap.app (fn (rowsRev, missCols, obsCols) =>
          let
            val rows = List.rev rowsRev
            val gSize = List.length rows
          in
            if gSize < 8 then
              List.app (fn r => imputeRowDirect (r, missCols)) rows
            else
              let
                val rowsVec = Vector.fromList rows
                val obsVec = Vector.fromList obsCols
                val nObs = Vector.length obsVec
                val subTr = Tensor.fromRealVector ([nTr, nObs],
                  RealVector.tabulate (nTr * nObs, fn idx =>
                    let
                      val trR = idx div nObs
                      val c = Vector.sub (obsVec, idx mod nObs)
                    in
                      RealVector.sub (trv, trR * p + c)
                    end))
                val subQ = Tensor.fromRealVector ([gSize, nObs],
                  RealVector.tabulate (gSize * nObs, fn idx =>
                    let
                      val qRow = Vector.sub (rowsVec, idx div nObs)
                      val c = Vector.sub (obsVec, idx mod nObs)
                    in
                      RealVector.sub (xv, qRow * p + c)
                    end))
                val idx = MlNeighbors.fitIndex {
                  algo = MlNeighbors.AutoAlgo,
                  metric = MlNeighbors.MetricEuclidean,
                  leafSize = 30
                } (MlMatrix.Dense subTr)
                val kEff = Int.min (k, nTr)
                val {distances, indices} = MlNeighbors.kneighbors idx {
                  x = MlMatrix.Dense subQ,
                  nNeighbors = kEff
                }
                val dv = Tensor.toRealVector distances
                val iv = Tensor.toVector indices
                fun fillQ qi =
                  if qi >= gSize then ()
                  else
                    let
                      val qRow = Vector.sub (rowsVec, qi)
                      val rBase = qRow * p
                      val qOff = qi * kEff
                    in
                      List.app (fn mj =>
                        let
                          val pairs = List.tabulate (kEff, fn i =>
                            let
                              val trR = Int64.toInt (Vector.sub (iv, qOff + i))
                              val d = RealVector.sub (dv, qOff + i)
                            in
                              (d, RealVector.sub (trv, trR * p + mj))
                            end)
                        in
                          RealArray.update (out, rBase + mj, weightedImpute pairs)
                        end) missCols;
                      fillQ (qi + 1)
                    end
              in
                fillQ 0
              end
          end) (!groupsMap)
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  (* ---- IterativeImputer (MICE round-robin via MlLinear.fitRidge) ---- *)

  fun sliceColsWithout (xArr : real array, n : int, p : int, rows : int vector, otherCols : int vector) : Tensor.f64 =
    let
      val nr = Vector.length rows
      val nc = Vector.length otherCols
      val out = RealVector.tabulate (nr * nc, fn idx =>
        let
          val r = Vector.sub (rows, idx div nc)
          val c = Vector.sub (otherCols, idx mod nc)
        in
          Array.sub (xArr, r * p + c)
        end)
    in
      Tensor.fromRealVector ([nr, nc], out)
    end

  fun fitIterativeImputer ({maxIter, tol, initialStrategy, alpha}
                           : {maxIter : int, tol : real, initialStrategy : impute_strategy, alpha : real})
                          (x : Tensor.f64) : iterative_imputer =
    let
      val () =
        if maxIter < 1 then
          MlError.fail (MlError.InvalidConfig, "IterativeImputer maxIter must be >= 1")
        else if maxIter > #maxIter MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "IterativeImputer maxIter exceeds maxIter limit")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          MlError.fail (MlError.InvalidConfig, "IterativeImputer tol must be finite and >= 0.0")
        else if not (Real.isFinite alpha) orelse alpha < 0.0 then
          MlError.fail (MlError.InvalidConfig, "IterativeImputer alpha must be finite and >= 0.0")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val initImp = fitSimpleImputer {strategy = initialStrategy} x
      val xInit = transformSimpleImputer initImp x
      val xvRaw = Tensor.toRealVector (Tensor.contiguous x)
      val xInitV = Tensor.toRealVector xInit
      val missMask = Vector.tabulate (n * p, fn i => Real.isNan (RealVector.sub (xvRaw, i)))
      val hasAnyMissing = Vector.exists (fn b => b) missMask
      val stepsRev = ref ([] : iterative_step list)
    in
      if p <= 1 orelse (not hasAnyMissing) then
        {initImputer = initImp, steps = Vector.fromList [], nFeatures = p}
      else
        let
          val cur = Array.tabulate (n * p, fn i => RealVector.sub (xInitV, i))
          val prev = Array.tabulate (n * p, fn i => RealVector.sub (xInitV, i))
          val maxAbsInit =
            let
              fun lp (i, mx) = if i >= n * p then mx else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (xInitV, i))))
            in Real.max (1.0, lp (0, 0.0)) end
          fun roundLp iter =
            if iter >= maxIter then ()
            else
              let
                fun savePrev i =
                  if i >= n * p then () else (Array.update (prev, i, Array.sub (cur, i)); savePrev (i + 1))
                val () = savePrev 0
                fun colLp j =
                  if j >= p then ()
                  else
                    let
                      fun partitionRows (r, obsRev, missRev) =
                        if r >= n then (Vector.fromList (List.rev obsRev), Vector.fromList (List.rev missRev))
                        else if Vector.sub (missMask, r * p + j) then
                          partitionRows (r + 1, obsRev, r :: missRev)
                        else
                          partitionRows (r + 1, r :: obsRev, missRev)
                      val (obsRows, missRows) = partitionRows (0, [], [])
                    in
                      if Vector.length missRows > 0 andalso Vector.length obsRows >= 1 then
                        let
                          val otherCols = Vector.tabulate (p - 1, fn c => if c < j then c else c + 1)
                          val xObs = sliceColsWithout (cur, n, p, obsRows, otherCols)
                          val yObs = Tensor.fromRealVector ([Vector.length obsRows],
                            RealVector.tabulate (Vector.length obsRows, fn i =>
                              Array.sub (cur, Vector.sub (obsRows, i) * p + j)))
                          val ridge = MlLinear.fitRidge {
                            alpha = alpha,
                            fitIntercept = true,
                            tol = 1.0e~6,
                            maxIter = 1000
                          } (MlMatrix.Dense xObs, yObs)
                          val xMiss = sliceColsWithout (cur, n, p, missRows, otherCols)
                          val preds = Tensor.toRealVector (MlLinear.predictRidge ridge (MlMatrix.Dense xMiss))
                          fun writeMiss i =
                            if i >= Vector.length missRows then ()
                            else
                              (Array.update (cur, Vector.sub (missRows, i) * p + j, RealVector.sub (preds, i));
                               writeMiss (i + 1))
                        in
                          writeMiss 0;
                          stepsRev := {col = j, otherCols = otherCols, model = ridge} :: !stepsRev
                        end
                      else ();
                      colLp (j + 1)
                    end
                val () = colLp 0
                fun maxDiff (i, mx) =
                  if i >= n * p then mx
                  else maxDiff (i + 1, Real.max (mx, Real.abs (Array.sub (cur, i) - Array.sub (prev, i))))
                val infDiff = maxDiff (0, 0.0)
              in
                if infDiff / maxAbsInit <= tol then ()
                else roundLp (iter + 1)
              end
          val () = roundLp 0
        in
          {
            initImputer = initImp,
            steps = Vector.fromList (List.rev (!stepsRev)),
            nFeatures = p
          }
        end
    end

  fun transformIterativeImputer (m : iterative_imputer) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xvRaw) = checkTransformInput (true, #nFeatures m, x)
      val xInit = transformSimpleImputer (#initImputer m) x
      val nSteps = Vector.length (#steps m)
    in
      if nSteps = 0 then xInit
      else
        let
          val xInitV = Tensor.toRealVector xInit
          val missMask = Vector.tabulate (n * p, fn i => Real.isNan (RealVector.sub (xvRaw, i)))
          val cur = Array.tabulate (n * p, fn i => RealVector.sub (xInitV, i))
          fun stepLp s =
            if s >= nSteps then ()
            else
              let
                val {col, otherCols, model} = Vector.sub (#steps m, s)
                fun collectMiss (r, accRev) =
                  if r >= n then Vector.fromList (List.rev accRev)
                  else if Vector.sub (missMask, r * p + col) then collectMiss (r + 1, r :: accRev)
                  else collectMiss (r + 1, accRev)
                val missRows = collectMiss (0, [])
              in
                if Vector.length missRows > 0 then
                  let
                    val xMiss = sliceColsWithout (cur, n, p, missRows, otherCols)
                    val preds = Tensor.toRealVector (MlLinear.predictRidge model (MlMatrix.Dense xMiss))
                    fun writeMiss i =
                      if i >= Vector.length missRows then ()
                      else
                        (Array.update (cur, Vector.sub (missRows, i) * p + col, RealVector.sub (preds, i));
                         writeMiss (i + 1))
                  in
                    writeMiss 0
                  end
                else ();
                stepLp (s + 1)
              end
          val () = stepLp 0
        in
          Tensor.fromRealVector ([n, p], RealVector.tabulate (n * p, fn i => Array.sub (cur, i)))
        end
    end

  (* ---- MlPipe Adapters ---- *)

  fun asStandardScaler cfg : MlPipe.transformer_spec =
    {
      name = "StandardScaler",
      fit = fn (x, _, _) =>
        let val m = fitStandardScaler cfg x
        in {
          name = "StandardScaler",
          transform = transformStandardScaler m,
          inverseTransform = SOME (inverseTransformStandardScaler m)
        } end
    }

  fun asMinMaxScaler cfg : MlPipe.transformer_spec =
    {
      name = "MinMaxScaler",
      fit = fn (x, _, _) =>
        let val m = fitMinMaxScaler cfg x
        in {
          name = "MinMaxScaler",
          transform = transformMinMaxScaler m,
          inverseTransform = SOME (inverseTransformMinMaxScaler m)
        } end
    }

  fun asRobustScaler cfg : MlPipe.transformer_spec =
    {
      name = "RobustScaler",
      fit = fn (x, _, _) =>
        let val m = fitRobustScaler cfg x
        in {
          name = "RobustScaler",
          transform = transformRobustScaler m,
          inverseTransform = SOME (inverseTransformRobustScaler m)
        } end
    }

  fun asMaxAbsScaler () : MlPipe.transformer_spec =
    {
      name = "MaxAbsScaler",
      fit = fn (x, _, _) =>
        let val m = fitMaxAbsScaler (MlMatrix.Dense x)
        in {
          name = "MaxAbsScaler",
          transform = fn z => MlMatrix.toDense (transformMaxAbsScaler m (MlMatrix.Dense z)),
          inverseTransform = SOME (fn z => MlMatrix.toDense (inverseTransformMaxAbsScaler m (MlMatrix.Dense z)))
        } end
    }

  fun asNormalizer norm : MlPipe.transformer_spec =
    {
      name = "Normalizer",
      fit = fn (x, _, _) =>
        let val m = fitNormalizer norm (MlMatrix.Dense x)
        in {
          name = "Normalizer",
          transform = fn z => MlMatrix.toDense (transformNormalizer m (MlMatrix.Dense z)),
          inverseTransform = NONE
        } end
    }

  fun asQuantileTransformer cfg : MlPipe.transformer_spec =
    {
      name = "QuantileTransformer",
      fit = fn (x, _, _) =>
        let val m = fitQuantileTransformer cfg x
        in {
          name = "QuantileTransformer",
          transform = transformQuantileTransformer m,
          inverseTransform = SOME (inverseTransformQuantileTransformer m)
        } end
    }

  fun asPowerTransformer cfg : MlPipe.transformer_spec =
    {
      name = "PowerTransformer",
      fit = fn (x, _, _) =>
        let val m = fitPowerTransformer cfg x
        in {
          name = "PowerTransformer",
          transform = transformPowerTransformer m,
          inverseTransform = SOME (inverseTransformPowerTransformer m)
        } end
    }

  fun asBinarizer cfg : MlPipe.transformer_spec =
    {
      name = "Binarizer",
      fit = fn (x, _, _) =>
        let val m = fitBinarizer cfg x
        in {
          name = "Binarizer",
          transform = fn z => MlMatrix.toDense (transformBinarizer m (MlMatrix.Dense z)),
          inverseTransform = NONE
        } end
    }

  fun asPolynomialFeatures cfg : MlPipe.transformer_spec =
    {
      name = "PolynomialFeatures",
      fit = fn (x, _, _) =>
        let val m = fitPolynomialFeatures cfg x
        in {
          name = "PolynomialFeatures",
          transform = transformPolynomialFeatures m,
          inverseTransform = NONE
        } end
    }

  fun asSplineTransformer cfg : MlPipe.transformer_spec =
    {
      name = "SplineTransformer",
      fit = fn (x, _, _) =>
        let val m = fitSplineTransformer cfg x
        in {
          name = "SplineTransformer",
          transform = transformSplineTransformer m,
          inverseTransform = NONE
        } end
    }

  fun asOneHotEncoder cfg : MlPipe.transformer_spec =
    {
      name = "OneHotEncoder",
      fit = fn (x, _, _) =>
        let val m = fitOneHot cfg x
        in {
          name = "OneHotEncoder",
          transform = transformOneHotDense m,
          inverseTransform = SOME (inverseTransformOneHot m)
        } end
    }

  fun asOrdinalEncoder cfg : MlPipe.transformer_spec =
    {
      name = "OrdinalEncoder",
      fit = fn (x, _, _) =>
        let val m = fitOrdinalEncoder cfg x
        in {
          name = "OrdinalEncoder",
          transform = transformOrdinalEncoder m,
          inverseTransform = SOME (inverseTransformOrdinalEncoder m)
        } end
    }

  fun asTargetEncoderClass cfg : MlPipe.transformer_spec =
    {
      name = "TargetEncoder",
      fit = fn (x, yOpt, _) =>
        case yOpt of
          NONE => MlError.fail (MlError.InvalidInput, "TargetEncoderClass requires classification labels")
        | SOME y =>
            let
              val m = fitTargetEncoderClass cfg (x, y)
            in
              {
                name = "TargetEncoder",
                transform = transformTargetEncoder m,
                inverseTransform = NONE
              }
            end
    }

  fun asTargetEncoderReg cfg : MlPipe.transformer_spec =
    {
      name = "TargetEncoderReg",
      fit = fn (x, _, yRegOpt) =>
        case yRegOpt of
          NONE => MlError.fail (MlError.InvalidInput, "TargetEncoderReg requires regression targets")
        | SOME y =>
            let
              val m = fitTargetEncoderReg cfg (x, y)
            in
              {
                name = "TargetEncoderReg",
                transform = transformTargetEncoder m,
                inverseTransform = NONE
              }
            end
    }

  fun asKBinsDiscretizer cfg : MlPipe.transformer_spec =
    {
      name = "KBinsDiscretizer",
      fit = fn (x, _, _) =>
        let val m = fitKBinsDiscretizer cfg x
        in {
          name = "KBinsDiscretizer",
          transform = transformKBinsDiscretizer m,
          inverseTransform = SOME (inverseTransformKBinsDiscretizer m)
        } end
    }

  fun asSimpleImputer cfg : MlPipe.transformer_spec =
    {
      name = "SimpleImputer",
      fit = fn (x, _, _) =>
        let val m = fitSimpleImputer cfg x
        in {
          name = "SimpleImputer",
          transform = transformSimpleImputer m,
          inverseTransform = NONE
        } end
    }

  fun asKnnImputer cfg : MlPipe.transformer_spec =
    {
      name = "KnnImputer",
      fit = fn (x, _, _) =>
        let val m = fitKnnImputer cfg x
        in {
          name = "KnnImputer",
          transform = transformKnnImputer m,
          inverseTransform = NONE
        } end
    }

  fun asIterativeImputer cfg : MlPipe.transformer_spec =
    {
      name = "IterativeImputer",
      fit = fn (x, _, _) =>
        let val m = fitIterativeImputer cfg x
        in {
          name = "IterativeImputer",
          transform = transformIterativeImputer m,
          inverseTransform = NONE
        } end
    }
end
