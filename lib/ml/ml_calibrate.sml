(* Probability calibration (exact O(n) PAVA isotonic regression, Lin-Lin-Weng
   Platt sigmoid scaling, temperature scaling, cross-validated calibrators, and
   threshold tuning) and distribution-free split/CQR conformal prediction.

   Implements: ML_CALIBRATE *)
structure MlCalibrate :> ML_CALIBRATE =
struct
  (* ---- Types ---- *)

  datatype conformal_class_score =
      Lac
    | Aps of {randomized : bool, seed : Word64.word}
    | Raps of {kReg : int, lamReg : real, randomized : bool, seed : Word64.word}

  type isotonic_model = {
    xThresholds : Tensor.f64,
    yThresholds : Tensor.f64,
    increasing : bool,
    yMin : real option,
    yMax : real option,
    outOfBounds : string
  }

  type platt_model = {
    a : real,
    b : real,
    classes : Tensor.i64
  }

  type temperature_model = {
    temperature : real,
    classes : Tensor.i64
  }

  datatype binary_calibrator =
      CalPlatt of platt_model
    | CalIsotonic of isotonic_model
    | CalConstant of real

  type fold_calibrator = {
    base : MlPipe.fitted_classifier,
    useDecisionFn : bool,
    calibrators : binary_calibrator vector
  }

  type calibrated_classifier = {
    classes : Tensor.i64,
    nFeatures : int,
    method : string,
    folds : fold_calibrator vector
  }

  type tuned_threshold_classifier = {
    base : MlPipe.fitted_classifier,
    classes : Tensor.i64,
    nFeatures : int,
    threshold : real,
    bestScore : real
  }

  type split_conformal_classifier = {
    estimator : MlPipe.fitted_classifier,
    classes : Tensor.i64,
    score : conformal_class_score,
    alpha : real,
    qHat : real
  }

  type split_conformal_regressor = {
    estimator : MlPipe.fitted_regressor,
    alpha : real,
    qHat : real
  }

  type cqr_conformal_regressor = {
    lowerEstimator : MlPipe.fitted_regressor,
    upperEstimator : MlPipe.fitted_regressor,
    alpha : real,
    qHat : real
  }

  (* ---- Shared Helpers ---- *)

  fun isSortedI64 (v : Int64.int vector) : bool =
    let
      val k = Vector.length v
      fun lp i =
        if i >= k then true
        else if Int64.< (Vector.sub (v, i - 1), Vector.sub (v, i)) then lp (i + 1)
        else false
    in
      lp 1
    end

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

  fun findClassI64 (v : Int64.int vector, sorted : bool, x : Int64.int) : int option =
    if sorted then bsearchI64 (v, x)
    else
      let
        val k = Vector.length v
        fun lp i =
          if i >= k then NONE
          else if Vector.sub (v, i) = x then SOME i
          else lp (i + 1)
      in
        lp 0
      end

  fun checkFiniteRv (name : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun chk i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then chk (i + 1)
        else MlError.fail (MlError.NonFiniteInput, name ^ " contains non-finite values")
    in
      chk 0
    end

  fun checkFinite1d (name : string, t : Tensor.f64) : int * RealVector.vector =
    let
      val n =
        case Tensor.shape t of
          [m] =>
            if m <= 0 then MlError.fail (MlError.EmptyData, name ^ " must be non-empty")
            else if m > #maxSamples MlError.defaultLimits then
              MlError.fail (MlError.LimitExceeded, name ^ " length exceeds maxSamples")
            else m
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              name ^ " must be 1-D, got rank " ^ Int.toString (List.length s))
      val rv = Tensor.toRealVector (Tensor.contiguous t)
      val () = checkFiniteRv (name, rv)
    in
      (n, rv)
    end

  (* Platt sigmoid: 1 / (1 + exp(+z)). *)
  fun plattSigmoid (z : real) : real =
    if z >= 0.0 then
      let val e = Math.exp (~z)
      in e / (1.0 + e) end
    else
      1.0 / (1.0 + Math.exp z)

  (* Standard logistic sigmoid: 1 / (1 + exp(-z)). *)
  fun logisticSigmoid (z : real) : real =
    if z >= 0.0 then
      1.0 / (1.0 + Math.exp (~z))
    else
      let val e = Math.exp z
      in e / (1.0 + e) end

  fun clampOpt (yMin : real option, yMax : real option, v : real) : real =
    let
      val v1 =
        case yMin of
          NONE => v
        | SOME mn => Real.max (mn, v)
    in
      case yMax of
        NONE => v1
      | SOME mx => Real.min (mx, v1)
    end

  fun checkOutOfBoundsMode (oob : string) : unit =
    if oob = "clip" orelse oob = "nan" orelse oob = "raise" then ()
    else
      MlError.fail (MlError.InvalidConfig,
        "outOfBounds must be \"clip\", \"nan\", or \"raise\"")

  fun checkYBounds (yMin : real option, yMax : real option) : unit =
    let
      val () =
        case yMin of
          NONE => ()
        | SOME mn =>
            if not (Real.isFinite mn) then
              MlError.fail (MlError.InvalidConfig, "yMin must be finite")
            else ()
      val () =
        case yMax of
          NONE => ()
        | SOME mx =>
            if not (Real.isFinite mx) then
              MlError.fail (MlError.InvalidConfig, "yMax must be finite")
            else ()
    in
      case (yMin, yMax) of
        (SOME mn, SOME mx) =>
          if mn > mx then
            MlError.fail (MlError.InvalidConfig, "yMin must be <= yMax")
          else ()
      | _ => ()
    end

  (* ---- Isotonic Regression (Exact O(n) PAVA) ---- *)

  fun fitIsotonic {increasing : bool, yMin : real option, yMax : real option, outOfBounds : string}
                  {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option}
      : isotonic_model =
    let
      val () = checkOutOfBoundsMode outOfBounds
      val () = checkYBounds (yMin, yMax)
      val (n, xv) = checkFinite1d ("x", x)
      val (ny, yv) = checkFinite1d ("y", y)
      val () =
        if n <> ny then
          MlError.fail (MlError.ShapeMismatch, "x and y lengths do not match")
        else ()
      val wTen = MlMatrix.validateWeights (n, sampleWeight)
      val wv = Tensor.toRealVector (Tensor.contiguous wTen)

      (* Collect strictly positive-weight entries *)
      val posList =
        let
          fun collect (i, acc) =
            if i < 0 then acc
            else
              let val w = RealVector.sub (wv, i)
              in
                if w > 0.0 then
                  collect (i - 1, (RealVector.sub (xv, i), RealVector.sub (yv, i), w) :: acc)
                else
                  collect (i - 1, acc)
              end
        in
          collect (n - 1, [])
        end
      val pts = Array.fromList posList
      val m = Array.length pts
      val () =
        if m = 0 then
          MlError.fail (MlError.EmptyData, "all sample weights are zero")
        else ()

      (* Check if already sorted in O(m) so pre-sorted inputs run in pure O(m) *)
      val alreadySorted =
        let
          fun chk i =
            if i >= m then true
            else if #1 (Array.sub (pts, i - 1)) <= #1 (Array.sub (pts, i)) then chk (i + 1)
            else false
        in
          chk 1
        end
      val () =
        if not alreadySorted then
          ArraySort.sort (fn ((x1, _, _), (x2, _, _)) => Real.compare (x1, x2)) pts
        else ()

      (* Merge ties in x and run O(m) PAVA stack *)
      val sgn = if increasing then 1.0 else ~1.0
      fun mergeTies (i : int, acc : {sumW : real, sumWY : real, xLo : real, xHi : real} list) =
        if i >= m then List.rev acc
        else
          let
            val (xi, yi, wi) = Array.sub (pts, i)
            fun group (j, sw, swy) =
              if j >= m then (j, sw, swy)
              else
                let val (xj, yj, wj) = Array.sub (pts, j)
                in
                  if Real.== (xj, xi) then
                    group (j + 1, sw + wj, swy + wj * (sgn * yj))
                  else
                    (j, sw, swy)
                end
            val (nextI, sw, swy) = group (i + 1, wi, wi * (sgn * yi))
            val blk = {sumW = sw, sumWY = swy, xLo = xi, xHi = xi}
          in
            mergeTies (nextI, blk :: acc)
          end

      val tieBlocks = mergeTies (0, [])

      fun pushBlock (b as {sumW, sumWY, xLo, xHi}, stack) =
        case stack of
          [] => [b]
        | (top as {sumW = swT, sumWY = swyT, xLo = xLoT, xHi = _}) :: rest =>
            let
              val mTop = swyT / swT
              val mCur = sumWY / sumW
            in
              if mTop >= mCur then
                pushBlock ({
                  sumW = swT + sumW,
                  sumWY = swyT + sumWY,
                  xLo = xLoT,
                  xHi = xHi
                }, rest)
              else
                b :: stack
            end

      val pavaStack = List.foldl pushBlock [] tieBlocks
      val blocks = List.rev pavaStack

      (* Convert blocks to threshold knots *)
      fun buildKnots ([], xsRev, ysRev) =
            (List.rev xsRev, List.rev ysRev)
        | buildKnots ({sumW, sumWY, xLo, xHi} :: rest, xsRev, ysRev) =
            let
              val rawVal = sgn * (sumWY / sumW)
              val valClamped = clampOpt (yMin, yMax, rawVal)
            in
              if Real.== (xLo, xHi) then
                buildKnots (rest, xLo :: xsRev, valClamped :: ysRev)
              else
                buildKnots (rest, xHi :: xLo :: xsRev, valClamped :: valClamped :: ysRev)
            end

      val (xKnots, yKnots) = buildKnots (blocks, [], [])
      val kLen = List.length xKnots
    in
      {
        xThresholds = Tensor.fromList TensorDtype.f64 ([kLen], xKnots),
        yThresholds = Tensor.fromList TensorDtype.f64 ([kLen], yKnots),
        increasing = increasing,
        yMin = yMin,
        yMax = yMax,
        outOfBounds = outOfBounds
      }
    end

  fun predictIsotonic (m : isotonic_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, xv) = checkFinite1d ("x", x)
      val xs = Tensor.toRealVector (#xThresholds m)
      val ys = Tensor.toRealVector (#yThresholds m)
      val k = RealVector.length xs
      val xMin = RealVector.sub (xs, 0)
      val xMax = RealVector.sub (xs, k - 1)
      val yFirst = RealVector.sub (ys, 0)
      val yLast = RealVector.sub (ys, k - 1)
      val oob = #outOfBounds m
      val nanVal = 0.0 / 0.0

      fun interp (xq : real) : real =
        if xq < xMin then
          if oob = "clip" then yFirst
          else if oob = "nan" then nanVal
          else MlError.fail (MlError.InvalidInput, "isotonic input below minimum threshold")
        else if xq > xMax then
          if oob = "clip" then yLast
          else if oob = "nan" then nanVal
          else MlError.fail (MlError.InvalidInput, "isotonic input above maximum threshold")
        else if k = 1 orelse Real.== (xq, xMin) then
          yFirst
        else if Real.== (xq, xMax) then
          yLast
        else
          let
            fun bsearch (lo, hi) =
              if lo + 1 >= hi then lo
              else
                let val mid = lo + (hi - lo) div 2
                in
                  if RealVector.sub (xs, mid) <= xq then bsearch (mid, hi)
                  else bsearch (lo, mid)
                end
            val j = bsearch (0, k - 1)
            val x0 = RealVector.sub (xs, j)
            val x1 = RealVector.sub (xs, j + 1)
            val y0 = RealVector.sub (ys, j)
            val y1 = RealVector.sub (ys, j + 1)
            val dx = x1 - x0
          in
            if Real.== (y0, y1) then y0
            else if dx <= 0.0 then y0
            else
              let
                val frac =
                  if Real.isFinite dx then (xq - x0) / dx
                  else (0.5 * xq - 0.5 * x0) / (0.5 * x1 - 0.5 * x0)
              in
                y0 + frac * (y1 - y0)
              end
          end

      val out = RealVector.tabulate (n, fn i => interp (RealVector.sub (xv, i)))
    in
      Tensor.fromRealVector ([n], out)
    end

  fun isotonicThresholds (m : isotonic_model) = m

  fun fromIsotonicSpec {xThresholds, yThresholds, increasing, yMin, yMax, outOfBounds}
      : isotonic_model =
    let
      val () = checkOutOfBoundsMode outOfBounds
      val () = checkYBounds (yMin, yMax)
      val (kx, xv) = checkFinite1d ("xThresholds", xThresholds)
      val (ky, yv) = checkFinite1d ("yThresholds", yThresholds)
      val () =
        if kx <> ky then
          MlError.fail (MlError.ShapeMismatch, "xThresholds and yThresholds lengths must match")
        else ()
      fun chk i =
        if i >= kx then ()
        else
          let
            val xi = RealVector.sub (xv, i)
            val yi = RealVector.sub (yv, i)
            val () =
              case yMin of
                SOME mn =>
                  if yi < mn - 1.0e~12 then
                    MlError.fail (MlError.InvalidInput, "yThresholds below yMin")
                  else ()
              | NONE => ()
            val () =
              case yMax of
                SOME mx =>
                  if yi > mx + 1.0e~12 then
                    MlError.fail (MlError.InvalidInput, "yThresholds above yMax")
                  else ()
              | NONE => ()
            val () =
              if i > 0 then
                let
                  val xp = RealVector.sub (xv, i - 1)
                  val yp = RealVector.sub (yv, i - 1)
                in
                  if xi < xp then
                    MlError.fail (MlError.InvalidInput, "xThresholds must be non-decreasing")
                  else if Real.== (xi, xp) andalso Real.abs (yi - yp) > 1.0e~12 then
                    MlError.fail (MlError.InvalidInput, "duplicate xThresholds must have equal y")
                  else if increasing andalso yi < yp - 1.0e~12 then
                    MlError.fail (MlError.InvalidInput, "yThresholds violate increasing monotonicity")
                  else if (not increasing) andalso yi > yp + 1.0e~12 then
                    MlError.fail (MlError.InvalidInput, "yThresholds violate decreasing monotonicity")
                  else ()
                end
              else ()
          in
            chk (i + 1)
          end
      val () = chk 0
    in
      {
        xThresholds = Tensor.contiguous xThresholds,
        yThresholds = Tensor.contiguous yThresholds,
        increasing = increasing,
        yMin = yMin,
        yMax = yMax,
        outOfBounds = outOfBounds
      }
    end

  (* ---- Platt Sigmoid Calibration (Lin-Lin-Weng 2007) ---- *)

  fun fitPlattCore (scoresVec : RealVector.vector, y01 : int vector) : real * real =
    let
      val m = RealVector.length scoresVec
      val (nPos, nNeg) =
        let
          fun count (i, np, nn) =
            if i >= m then (np, nn)
            else if Vector.sub (y01, i) > 0 then count (i + 1, np + 1, nn)
            else count (i + 1, np, nn + 1)
        in
          count (0, 0, 0)
        end
    in
      if nPos = 0 then (0.0, 20.0)
      else if nNeg = 0 then (0.0, ~20.0)
      else
        let
          val hiTarget = Real.fromInt (nPos + 1) / Real.fromInt (nPos + 2)
          val loTarget = 1.0 / Real.fromInt (nNeg + 2)
          val t = RealVector.tabulate (m, fn i =>
            if Vector.sub (y01, i) > 0 then hiTarget else loTarget)
          val maxIter = 100
          val minStep = 1.0e~10
          val eps = 1.0e~5
          val bInit = Math.ln (Real.fromInt (nNeg + 1) / Real.fromInt (nPos + 1))

          fun evalObj (a : real, b : real) : real =
            let
              fun lp (i, acc) =
                if i >= m then acc
                else
                  let
                    val fApB = RealVector.sub (scoresVec, i) * a + b
                    val ti = RealVector.sub (t, i)
                    val term =
                      if fApB >= 0.0 then
                        ti * fApB + Math.ln (1.0 + Math.exp (~fApB))
                      else
                        (ti - 1.0) * fApB + Math.ln (1.0 + Math.exp fApB)
                  in
                    lp (i + 1, acc + term)
                  end
            in
              lp (0, 0.0)
            end

          fun newtonLoop (iter : int, a : real, b : real, fval : real, sigma : real) : real * real =
            if iter >= maxIter then (a, b)
            else
              let
                fun accum (i, h11, h22, h21, g1, g2) =
                  if i >= m then (h11, h22, h21, g1, g2)
                  else
                    let
                      val fi = RealVector.sub (scoresVec, i)
                      val fApB = fi * a + b
                      val (p, q) =
                        if fApB >= 0.0 then
                          let val e = Math.exp (~fApB)
                          in (e / (1.0 + e), 1.0 / (1.0 + e)) end
                        else
                          let val e = Math.exp fApB
                          in (1.0 / (1.0 + e), e / (1.0 + e)) end
                      val d2 = p * q
                      val d1 = RealVector.sub (t, i) - p
                    in
                      accum (i + 1,
                             h11 + fi * fi * d2,
                             h22 + d2,
                             h21 + fi * d2,
                             g1 + fi * d1,
                             g2 + d1)
                    end
                val (h11Base, h22Base, h21, g1, g2) = accum (0, sigma, sigma, 0.0, 0.0, 0.0)
              in
                if Real.abs g1 < eps andalso Real.abs g2 < eps then (a, b)
                else
                  let
                    fun findDampedDir (damp : real) : (real * real * real) option =
                      if damp > 1.0e6 then NONE
                      else
                        let
                          val h11 = h11Base + damp
                          val h22 = h22Base + damp
                          val det = h11 * h22 - h21 * h21
                        in
                          if not (Real.isFinite det) orelse det <= 1.0e~30 then
                            findDampedDir (if damp <= 0.0 then 1.0e~12 else damp * 10.0)
                          else
                            let
                              val dA = ~(h22 * g1 - h21 * g2) / det
                              val dB = ~(~h21 * g1 + h11 * g2) / det
                              val gd = g1 * dA + g2 * dB
                            in
                              if Real.isFinite gd andalso gd < 0.0 then SOME (dA, dB, gd)
                              else findDampedDir (if damp <= 0.0 then 1.0e~12 else damp * 10.0)
                            end
                        end
                  in
                    case findDampedDir 0.0 of
                      NONE => (a, b)
                    | SOME (dA, dB, gd) =>
                        let
                          fun ls stepSize =
                            if stepSize < minStep then (a, b, fval, false)
                            else
                              let
                                val newA = a + stepSize * dA
                                val newB = b + stepSize * dB
                                val newf = evalObj (newA, newB)
                              in
                                if Real.isFinite newf andalso newf <= fval + 1.0e~4 * stepSize * gd then
                                  (newA, newB, newf, true)
                                else
                                  ls (stepSize / 2.0)
                              end
                          val (na, nb, nf, ok) = ls 1.0
                        in
                          if ok then newtonLoop (iter + 1, na, nb, nf, sigma)
                          else (a, b)
                        end
                  end
              end
        in
          newtonLoop (0, 0.0, bInit, evalObj (0.0, bInit), 1.0e~12)
        end
    end

  fun fitPlatt {scores : Tensor.f64, y : Tensor.i64} : platt_model =
    let
      val (n, sv) = checkFinite1d ("scores", scores)
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val () =
        if Tensor.size classes <> 2 then
          MlError.fail (MlError.InvalidLabel,
            "Platt calibration requires binary labels (2 classes)")
        else ()
      val cPos = Tensor.get (classes, [1])
      val yv = Tensor.toVector y
      val y01 = Vector.tabulate (n, fn i => if Vector.sub (yv, i) = cPos then 1 else 0)
      val (a, b) = fitPlattCore (sv, y01)
    in
      {a = a, b = b, classes = classes}
    end

  fun predictPlatt (m : platt_model) (scores : Tensor.f64) : Tensor.f64 =
    let
      val (n, sv) = checkFinite1d ("scores", scores)
      val a = #a m
      val b = #b m
      val out = RealVector.tabulate (n, fn i =>
        plattSigmoid (a * RealVector.sub (sv, i) + b))
    in
      Tensor.fromRealVector ([n], out)
    end

  fun plattParams (m : platt_model) = m

  fun validateBinaryClasses (classes : Tensor.i64) : Tensor.i64 =
    let
      val () =
        case Tensor.shape classes of
          [2] => ()
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "binary classes must have shape [2], got rank " ^ Int.toString (List.length s))
      val c0 = Tensor.get (classes, [0])
      val c1 = Tensor.get (classes, [1])
    in
      if Int64.< (c0, c1) then Tensor.contiguous classes
      else MlError.fail (MlError.InvalidLabel, "classes must be strictly ascending")
    end

  fun fromPlattSpec {a : real, b : real, classes : Tensor.i64} : platt_model =
    if not (Real.isFinite a) orelse not (Real.isFinite b) then
      MlError.fail (MlError.NonFiniteInput, "Platt parameters a and b must be finite")
    else
      {a = a, b = b, classes = validateBinaryClasses classes}

  (* ---- Temperature Scaling ---- *)

  fun fitTemperature {logits : Tensor.f64, y : Tensor.i64} : temperature_model =
    let
      val (n, k, lv, classes) =
        case Tensor.shape logits of
          [nRows] =>
            let
              val (m, rv) = checkFinite1d ("logits", logits)
              val {classes = cls, ...} = MlMatrix.validateLabels (m, y)
              val () =
                if Tensor.size cls <> 2 then
                  MlError.fail (MlError.InvalidLabel,
                    "1-D logits temperature scaling requires 2 classes")
                else ()
            in
              (m, 2, rv, cls)
            end
        | [nRows, nCls] =>
            let
              val (m, cols) = MlMatrix.validateDense2d {allowNaN = false} logits
              val () =
                if cols < 2 then
                  MlError.fail (MlError.ShapeMismatch,
                    "2-D logits must have >= 2 columns, got " ^ Int.toString cols)
                else if cols > #maxClasses MlError.defaultLimits then
                  MlError.fail (MlError.LimitExceeded, "class count exceeds maxClasses")
                else ()
              val {classes = uniqY, ...} = MlMatrix.validateLabels (m, y)
              val uLen = Tensor.size uniqY
              val uMin = Tensor.get (uniqY, [0])
              val uMax = Tensor.get (uniqY, [uLen - 1])
              val cls =
                if uMin >= Int64.fromInt 0 andalso uMax < Int64.fromInt cols then
                  Tensor.tabulate TensorDtype.i64 ([cols], fn [c] => Int64.fromInt c | _ => Int64.fromInt 0)
                else if uLen = cols then
                  uniqY
                else
                  MlError.fail (MlError.InvalidLabel,
                    "labels do not match logit column count")
              val _ = nRows
              val _ = nCls
            in
              (m, cols, Tensor.toRealVector (Tensor.contiguous logits), cls)
            end
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "logits must be 1-D or 2-D, got rank " ^ Int.toString (List.length s))

      val cv = Tensor.toVector classes
      val yv = Tensor.toVector y
      val yIdx = Vector.tabulate (n, fn i =>
        case bsearchI64 (cv, Vector.sub (yv, i)) of
          SOME ci => ci
        | NONE => MlError.fail (MlError.InvalidLabel, "label not in classes"))

      val isBinary1d = (Tensor.rank logits = 1)
      val dn = Real.fromInt n

      fun nllAndGradBeta (beta : real) : real * real =
        if isBinary1d then
          let
            fun lp (i, nllAcc, gAcc) =
              if i >= n then (nllAcc / dn, gAcc / dn)
              else
                let
                  val zi = RealVector.sub (lv, i)
                  val bz = beta * zi
                  val isPos = (Vector.sub (yIdx, i) = 1)
                  val yi = if isPos then 1.0 else 0.0
                  val lossI =
                    if bz >= 0.0 then
                      let val log1pExp = Math.ln (1.0 + Math.exp (~bz))
                      in if isPos then log1pExp else bz + log1pExp end
                    else
                      let val log1pExp = Math.ln (1.0 + Math.exp bz)
                      in if isPos then ~bz + log1pExp else log1pExp end
                  val p = logisticSigmoid bz
                in
                  lp (i + 1, nllAcc + lossI, gAcc + (p - yi) * zi)
                end
          in
            lp (0, 0.0, 0.0)
          end
        else
          let
            fun lp (i, nllAcc, gAcc) =
              if i >= n then (nllAcc / dn, gAcc / dn)
              else
                let
                  val rowBase = i * k
                  val yi = Vector.sub (yIdx, i)
                  fun maxRawLogit (c, mx) =
                    if c >= k then mx
                    else maxRawLogit (c + 1, Real.max (mx, RealVector.sub (lv, rowBase + c)))
                  val zMax = maxRawLogit (1, RealVector.sub (lv, rowBase))
                  fun sumExp (c, s) =
                    if c >= k then s
                    else sumExp (c + 1, s + Math.exp (beta * (RealVector.sub (lv, rowBase + c) - zMax)))
                  val zSum = sumExp (0, 0.0)
                  val zy = RealVector.sub (lv, rowBase + yi)
                  val lossI = beta * (zMax - zy) + Math.ln zSum
                  fun gradRow (c, acc) =
                    if c >= k then acc
                    else
                      let
                        val zc = RealVector.sub (lv, rowBase + c)
                        val pc = Math.exp (beta * (zc - zMax)) / zSum
                      in
                        gradRow (c + 1, acc + pc * (zc - zy))
                      end
                in
                  lp (i + 1, nllAcc + lossI, gAcc + gradRow (0, 0.0))
                end
          in
            lp (0, 0.0, 0.0)
          end

      val betaLo = 1.0e~4
      val betaHi = 1.0e3
      val (_, gLo) = nllAndGradBeta betaLo
      val (_, gHi) = nllAndGradBeta betaHi
      val bestBeta =
        if Real.isFinite gLo andalso Real.isFinite gHi andalso gLo < 0.0 andalso gHi > 0.0 then
          let
            val res = Optimize.brent {
              f = fn b => #2 (nllAndGradBeta b),
              a = betaLo,
              b = betaHi,
              tol = 1.0e~11,
              maxIter = 100
            }
          in
            #root res
          end
        else if Real.== (gLo, 0.0) andalso Real.== (gHi, 0.0) then
          1.0
        else if Real.isFinite gLo andalso gLo >= 0.0 then
          betaLo
        else if Real.isFinite gHi andalso gHi <= 0.0 then
          betaHi
        else
          let
            val res = TensorOptimize.lbfgsB {
              objective = fn t => #1 (nllAndGradBeta (Tensor.get (t, [0]))),
              grad = fn t =>
                Tensor.fromList TensorDtype.f64 ([1], [#2 (nllAndGradBeta (Tensor.get (t, [0])))]),
              initial = Tensor.fromList TensorDtype.f64 ([1], [1.0]),
              lower = Vector.fromList [SOME betaLo],
              upper = Vector.fromList [SOME betaHi],
              historySize = 5,
              gradTol = 1.0e~10,
              stepTol = 1.0e~12,
              maxIter = 100
            }
          in
            Tensor.get (#params res, [0])
          end
    in
      {temperature = 1.0 / bestBeta, classes = classes}
    end

  fun predictTemperature (m : temperature_model) (logits : Tensor.f64) : Tensor.f64 =
    let
      val temp = #temperature m
      val invT = 1.0 / temp
      val kExpected = Tensor.size (#classes m)
    in
      case Tensor.shape logits of
        [_] =>
          let
            val (n, lv) = checkFinite1d ("logits", logits)
            val () =
              if kExpected <> 2 then
                MlError.fail (MlError.ShapeMismatch,
                  "1-D logits require 2-class temperature model")
              else ()
            val out = RealVector.tabulate (n, fn i => logisticSigmoid (RealVector.sub (lv, i) * invT))
          in
            Tensor.fromRealVector ([n], out)
          end
      | [_, k] =>
          let
            val (n, cols) = MlMatrix.validateDense2d {allowNaN = false} logits
            val () =
              if cols <> kExpected then
                MlError.fail (MlError.ShapeMismatch,
                  "logits column count " ^ Int.toString cols ^
                  " does not match fitted class count " ^ Int.toString kExpected)
              else ()
            val lv = Tensor.toRealVector (Tensor.contiguous logits)
            val out = RealArray.array (n * k, 0.0)
            fun rowLp i =
              if i >= n then ()
              else
                let
                  val base = i * k
                  fun mxLp (c, mx) =
                    if c >= k then mx
                    else mxLp (c + 1, Real.max (mx, RealVector.sub (lv, base + c)))
                  val zMax = mxLp (1, RealVector.sub (lv, base))
                  fun sumLp (c, acc) =
                    if c >= k then acc
                    else
                      let val e = Math.exp ((RealVector.sub (lv, base + c) - zMax) * invT)
                      in
                        RealArray.update (out, base + c, e);
                        sumLp (c + 1, acc + e)
                      end
                  val denom = sumLp (0, 0.0)
                  fun normLp c =
                    if c >= k then ()
                    else
                      (RealArray.update (out, base + c, RealArray.sub (out, base + c) / denom);
                       normLp (c + 1))
                in
                  normLp 0;
                  rowLp (i + 1)
                end
            val () = rowLp 0
          in
            Tensor.fromRealVector ([n, k], RealArray.vector out)
          end
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "logits must be 1-D or 2-D, got rank " ^ Int.toString (List.length s))
    end

  fun temperatureParam (m : temperature_model) = m

  fun fromTemperatureSpec {temperature : real, classes : Tensor.i64} : temperature_model =
    let
      val () =
        if not (Real.isFinite temperature) orelse temperature <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "temperature must be finite and > 0")
        else ()
      val k =
        case Tensor.shape classes of
          [len] =>
            if len < 2 then MlError.fail (MlError.InvalidLabel, "classes must have >= 2 elements")
            else if len > #maxClasses MlError.defaultLimits then
              MlError.fail (MlError.LimitExceeded, "class count exceeds maxClasses")
            else len
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "classes must be 1-D, got rank " ^ Int.toString (List.length s))
      val cv = Tensor.toVector classes
      fun chk i =
        if i >= k then ()
        else if Int64.< (Vector.sub (cv, i - 1), Vector.sub (cv, i)) then chk (i + 1)
        else MlError.fail (MlError.InvalidLabel, "classes must be strictly ascending")
      val () = chk 1
    in
      {temperature = temperature, classes = Tensor.contiguous classes}
    end

  (* ---- Score Extraction & Class Alignment Helpers ---- *)

  fun alignScoreMatrix (raw : Tensor.f64, fittedClasses : Tensor.i64,
                        globalClasses : Int64.int vector, fillMissing : real) : Tensor.f64 =
    let
      val k = Vector.length globalClasses
      val fcCv = Tensor.toVector fittedClasses
      val fcK = Vector.length fcCv
      val cRaw = Tensor.contiguous raw
    in
      case Tensor.shape cRaw of
        [m] =>
          if k = 2 then
            let
              val rv = Tensor.toRealVector cRaw
              val out = RealArray.array (m * 2, 0.0)
              val isFlipped = (fcK = 2 andalso Vector.sub (fcCv, 0) = Vector.sub (globalClasses, 1))
              fun lp i =
                if i >= m then ()
                else
                  let
                    val s = RealVector.sub (rv, i)
                    val (s0, s1) = if isFlipped then (s, ~s) else (~s, s)
                  in
                    RealArray.update (out, i * 2, s0);
                    RealArray.update (out, i * 2 + 1, s1);
                    lp (i + 1)
                  end
            in
              lp 0;
              Tensor.fromRealVector ([m, 2], RealArray.vector out)
            end
          else
            MlError.fail (MlError.ShapeMismatch,
              "1-D score matrix returned for " ^ Int.toString k ^ "-class problem")
      | [m, cols] =>
          if cols = 1 andalso k = 2 then
            alignScoreMatrix (Tensor.reshape (cRaw, [m]), fittedClasses, globalClasses, fillMissing)
          else if cols <> fcK then
            MlError.fail (MlError.ShapeMismatch,
              "score column count does not match fitted classes")
          else
            let
              val sameOrder =
                k = fcK andalso
                let
                  fun chk c =
                    if c >= k then true
                    else if Vector.sub (globalClasses, c) = Vector.sub (fcCv, c) then chk (c + 1)
                    else false
                in
                  chk 0
                end
            in
              if sameOrder then cRaw
              else
                let
                  val rv = Tensor.toRealVector cRaw
                  val out = RealArray.array (m * k, fillMissing)
                  val colMap = Vector.tabulate (fcK, fn ec =>
                    case bsearchI64 (globalClasses, Vector.sub (fcCv, ec)) of
                      SOME gc => gc
                    | NONE =>
                        MlError.fail (MlError.InvalidLabel,
                          "fitted class missing from global classes"))
                  fun lpR i =
                    if i >= m then ()
                    else
                      let
                        val rBase = i * fcK
                        val oBase = i * k
                        fun lpC ec =
                          if ec >= fcK then ()
                          else
                            (RealArray.update (out, oBase + Vector.sub (colMap, ec),
                               RealVector.sub (rv, rBase + ec));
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
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "score output must be 1-D or 2-D, got rank " ^ Int.toString (List.length s))
    end

  fun extractScoresForMethod (fitted : MlPipe.fitted_classifier, x : Tensor.f64,
                              method : string, globalClasses : Int64.int vector)
      : bool * Tensor.f64 =
    let
      val hasDf = isSome (#decisionFunction fitted)
      val hasPp = isSome (#predictProba fitted)
    in
      if method = "sigmoid" then
        if hasDf then
          let
            val df = valOf (#decisionFunction fitted)
            val raw = df x
          in
            (true, alignScoreMatrix (raw, #classes fitted, globalClasses, ~1.0e6))
          end
        else if hasPp then
          let
            val pp = valOf (#predictProba fitted)
            val raw = pp x
          in
            (false, alignScoreMatrix (raw, #classes fitted, globalClasses, 0.0))
          end
        else
          MlError.fail (MlError.UnsupportedOperation,
            "estimator '" ^ #name fitted ^ "' provides neither decisionFunction nor predictProba")
      else
        if hasPp then
          let
            val pp = valOf (#predictProba fitted)
            val raw = pp x
          in
            (false, alignScoreMatrix (raw, #classes fitted, globalClasses, 0.0))
          end
        else if hasDf then
          let
            val df = valOf (#decisionFunction fitted)
            val raw = df x
          in
            (true, alignScoreMatrix (raw, #classes fitted, globalClasses, ~1.0e6))
          end
        else
          MlError.fail (MlError.UnsupportedOperation,
            "estimator '" ^ #name fitted ^ "' provides neither predictProba nor decisionFunction")
    end

  fun evalBinaryCalibrator (cal : binary_calibrator, colScores : Tensor.f64) : RealVector.vector =
    case cal of
      CalPlatt pm => Tensor.toRealVector (predictPlatt pm colScores)
    | CalIsotonic im => Tensor.toRealVector (predictIsotonic im colScores)
    | CalConstant p =>
        let val n = Tensor.size colScores
        in RealVector.tabulate (n, fn _ => p) end

  (* ---- CalibratedClassifierCV ---- *)

  fun fitCalibratedClassifier {estimator : MlPipe.classifier_spec, method : string,
                               cv : int, seed : Word64.word}
                              (x : Tensor.f64, y : Tensor.i64) : calibrated_classifier =
    let
      val () =
        if method <> "sigmoid" andalso method <> "isotonic" then
          MlError.fail (MlError.InvalidConfig, "method must be \"sigmoid\" or \"isotonic\"")
        else if cv < 2 then
          MlError.fail (MlError.InvalidConfig, "cv must be >= 2")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then
          MlError.fail (MlError.InvalidLabel,
            "CalibratedClassifierCV requires at least 2 classes")
        else ()
      val globalClasses = Tensor.toVector classes
      val folds = MlSplit.stratifiedKFold {y = y, nSplits = cv, shuffle = true, seed = seed}

      val foldCals =
        Vector.map (fn {train, test} =>
          let
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeLabels (y, train)
            val xTe = MlMatrix.takeRows (x, test)
            val yTe = MlMatrix.takeLabels (y, test)
            val fittedBase = #fit estimator (xTr, yTr, NONE)
            val (usedDf, scoreMat) = extractScoresForMethod (fittedBase, xTe, method, globalClasses)
            val nTe = Tensor.size yTe
            val yTeVec = Tensor.toVector yTe
            val sv = Tensor.toRealVector scoreMat

            fun fitBinaryForClass (cIdx : int) : binary_calibrator =
              let
                val tgtLabel = Vector.sub (globalClasses, cIdx)
                val colVec = RealVector.tabulate (nTe, fn i => RealVector.sub (sv, i * k + cIdx))
                val y01 = Vector.tabulate (nTe, fn i =>
                  if Vector.sub (yTeVec, i) = tgtLabel then 1 else 0)
                val nPos = Vector.foldl (fn (v, a) => a + v) 0 y01
              in
                if nPos = 0 then CalConstant 0.0
                else if nPos = nTe then CalConstant 1.0
                else if method = "sigmoid" then
                  let val (a, b) = fitPlattCore (colVec, y01)
                  in
                    CalPlatt {
                      a = a,
                      b = b,
                      classes = Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])
                    }
                  end
                else
                  let
                    val xIso = Tensor.fromRealVector ([nTe], colVec)
                    val yIso = Tensor.fromVector TensorDtype.f64 ([nTe], Vector.map Real.fromInt y01)
                  in
                    CalIsotonic (fitIsotonic {
                      increasing = true,
                      yMin = SOME 0.0,
                      yMax = SOME 1.0,
                      outOfBounds = "clip"
                    } {x = xIso, y = yIso, sampleWeight = NONE})
                  end
              end

            val cals =
              if k = 2 then
                Vector.fromList [fitBinaryForClass 1]
              else
                Vector.tabulate (k, fitBinaryForClass)
          in
            {base = fittedBase, useDecisionFn = usedDf, calibrators = cals}
          end) folds
    in
      {
        classes = classes,
        nFeatures = p,
        method = method,
        folds = foldCals
      }
    end

  fun predictProbaCalibratedClassifier (m : calibrated_classifier) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "feature count " ^ Int.toString p ^ " does not match fitted " ^
            Int.toString (#nFeatures m))
        else ()
      val globalClasses = Tensor.toVector (#classes m)
      val k = Vector.length globalClasses
      val nFolds = Vector.length (#folds m)
      val accProba = RealArray.array (n * k, 0.0)
      val () =
        Vector.app (fn {base, useDecisionFn, calibrators} =>
          let
            val raw =
              if useDecisionFn then
                (case #decisionFunction base of
                   SOME df => df x
                 | NONE => MlError.fail (MlError.UnsupportedOperation, "missing decisionFunction"))
              else
                (case #predictProba base of
                   SOME pp => pp x
                 | NONE => MlError.fail (MlError.UnsupportedOperation, "missing predictProba"))
            val fillVal = if useDecisionFn then ~1.0e6 else 0.0
            val scoreMat = alignScoreMatrix (raw, #classes base, globalClasses, fillVal)
            val sv = Tensor.toRealVector scoreMat
          in
            if k = 2 then
              let
                val col1 = Tensor.fromRealVector ([n],
                  RealVector.tabulate (n, fn i => RealVector.sub (sv, i * 2 + 1)))
                val p1 = evalBinaryCalibrator (Vector.sub (calibrators, 0), col1)
                fun lp i =
                  if i >= n then ()
                  else
                    let
                      val pv = RealVector.sub (p1, i)
                      val idx0 = i * 2
                      val idx1 = idx0 + 1
                    in
                      RealArray.update (accProba, idx0, RealArray.sub (accProba, idx0) + (1.0 - pv));
                      RealArray.update (accProba, idx1, RealArray.sub (accProba, idx1) + pv);
                      lp (i + 1)
                    end
              in
                lp 0
              end
            else
              let
                val foldCols = Vector.tabulate (k, fn c =>
                  let
                    val col = Tensor.fromRealVector ([n],
                      RealVector.tabulate (n, fn i => RealVector.sub (sv, i * k + c)))
                  in
                    evalBinaryCalibrator (Vector.sub (calibrators, c), col)
                  end)
                fun lp i =
                  if i >= n then ()
                  else
                    let
                      fun sumRow (c, s) =
                        if c >= k then s
                        else sumRow (c + 1, s + RealVector.sub (Vector.sub (foldCols, c), i))
                      val rowSum = sumRow (0, 0.0)
                      val baseIdx = i * k
                      fun addRow c =
                        if c >= k then ()
                        else
                          let
                            val pc =
                              if rowSum > 0.0 then
                                RealVector.sub (Vector.sub (foldCols, c), i) / rowSum
                              else
                                1.0 / Real.fromInt k
                          in
                            RealArray.update (accProba, baseIdx + c,
                              RealArray.sub (accProba, baseIdx + c) + pc);
                            addRow (c + 1)
                          end
                    in
                      addRow 0;
                      lp (i + 1)
                    end
              in
                lp 0
              end
          end) (#folds m)
      val invFolds = 1.0 / Real.fromInt nFolds
      val out = RealVector.tabulate (n * k, fn idx => RealArray.sub (accProba, idx) * invFolds)
    in
      Tensor.fromRealVector ([n, k], out)
    end

  fun predictCalibratedClassifier (m : calibrated_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val proba = predictProbaCalibratedClassifier m x
      val n = Tensor.dim (proba, 0)
      val k = Tensor.dim (proba, 1)
      val pv = Tensor.toRealVector proba
      val cv = Tensor.toVector (#classes m)
      val out = Vector.tabulate (n, fn i =>
        let
          val base = i * k
          fun argmax (c, bestC, bestV) =
            if c >= k then Vector.sub (cv, bestC)
            else
              let val v = RealVector.sub (pv, base + c)
              in if v > bestV then argmax (c + 1, c, v) else argmax (c + 1, bestC, bestV) end
        in
          argmax (1, 0, RealVector.sub (pv, base))
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([n], out)
    end

  fun asCalibratedClassifier spec : MlPipe.classifier_spec =
    {
      name = "Calibrated(" ^ #name (#estimator spec) ^ ")",
      fit = fn (x, y, _) =>
        let val model = fitCalibratedClassifier spec (x, y)
        in
          {
            name = "Calibrated(" ^ #name (#estimator spec) ^ ")",
            classes = #classes model,
            predict = predictCalibratedClassifier model,
            predictProba = SOME (predictProbaCalibratedClassifier model),
            decisionFunction = NONE
          }
        end
    }

  (* ---- TunedThresholdClassifier ---- *)

  fun fitTunedThreshold {estimator : MlPipe.classifier_spec, scorer : MlMetrics.class_scorer,
                         cv : int, nThresholds : int, seed : Word64.word}
                        (x : Tensor.f64, y : Tensor.i64) : tuned_threshold_classifier =
    let
      val () =
        if cv < 2 then MlError.fail (MlError.InvalidConfig, "cv must be >= 2")
        else if nThresholds < 2 then
          MlError.fail (MlError.InvalidConfig, "nThresholds must be >= 2")
        else if nThresholds > #maxIter MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nThresholds exceeds defaultLimits.maxIter")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val () =
        if Tensor.size classes <> 2 then
          MlError.fail (MlError.InvalidLabel,
            "TunedThresholdClassifier requires binary labels (2 classes)")
        else ()
      val globalClasses = Tensor.toVector classes
      val c0 = Vector.sub (globalClasses, 0)
      val c1 = Vector.sub (globalClasses, 1)
      val folds = MlSplit.stratifiedKFold {y = y, nSplits = cv, shuffle = true, seed = seed}

      (* Compute out-of-fold probabilities *)
      val oofProbaArr = RealArray.array (n * 2, 0.0)
      val () =
        Vector.app (fn {train, test} =>
          let
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeLabels (y, train)
            val xTe = MlMatrix.takeRows (x, test)
            val fitted = #fit estimator (xTr, yTr, NONE)
            val pp =
              case #predictProba fitted of
                SOME f => f
              | NONE =>
                  MlError.fail (MlError.UnsupportedOperation,
                    "TunedThresholdClassifier requires base estimator with predictProba")
            val raw = pp xTe
            val aligned = alignScoreMatrix (raw, #classes fitted, globalClasses, 0.0)
            val pv = Tensor.toRealVector aligned
            val teVec = Tensor.toVector test
            val mTe = Vector.length teVec
            fun writeLp i =
              if i >= mTe then ()
              else
                let
                  val idx = Int64.toInt (Vector.sub (teVec, i))
                in
                  RealArray.update (oofProbaArr, idx * 2, RealVector.sub (pv, i * 2));
                  RealArray.update (oofProbaArr, idx * 2 + 1, RealVector.sub (pv, i * 2 + 1));
                  writeLp (i + 1)
                end
          in
            writeLp 0
          end) folds
      val oofProba = Tensor.fromRealVector ([n, 2], RealArray.vector oofProbaArr)
      val oofOpt = if #needsProba scorer then SOME oofProba else NONE

      val denom = Real.fromInt (nThresholds - 1)
      fun evalThreshold (kIdx : int, bestThresh : real, bestSc : real, hasBest : bool) : real * real =
        if kIdx >= nThresholds then (bestThresh, bestSc)
        else
          let
            val t = Real.fromInt kIdx / denom
            val yPred =
              Tensor.fromVector TensorDtype.i64 ([n],
                Vector.tabulate (n, fn i =>
                  if RealArray.sub (oofProbaArr, i * 2 + 1) >= t then c1 else c0))
            val sc = #score scorer {yTrue = y, yPred = yPred, yProba = oofOpt}
          in
            if not (Real.isFinite sc) then
              evalThreshold (kIdx + 1, bestThresh, bestSc, hasBest)
            else
              let
                val better =
                  if not hasBest then true
                  else if sc > bestSc + 1.0e~12 then true
                  else if Real.abs (sc - bestSc) <= 1.0e~12 andalso
                          Real.abs (t - 0.5) < Real.abs (bestThresh - 0.5) then true
                  else false
              in
                if better then evalThreshold (kIdx + 1, t, sc, true)
                else evalThreshold (kIdx + 1, bestThresh, bestSc, hasBest)
              end
          end
      val (bestThresh, bestSc) = evalThreshold (0, 0.5, Real.negInf, false)
      val finalFitted = #fit estimator (x, y, NONE)
      val () =
        case #predictProba finalFitted of
          SOME _ => ()
        | NONE =>
            MlError.fail (MlError.UnsupportedOperation,
              "TunedThresholdClassifier requires base estimator with predictProba")
    in
      {
        base = finalFitted,
        classes = classes,
        nFeatures = p,
        threshold = bestThresh,
        bestScore = bestSc
      }
    end

  fun predictTunedThreshold (m : tuned_threshold_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "feature count " ^ Int.toString p ^ " does not match fitted " ^
            Int.toString (#nFeatures m))
        else ()
      val base = #base m
      val pp = valOf (#predictProba base)
      val globalClasses = Tensor.toVector (#classes m)
      val aligned = alignScoreMatrix (pp x, #classes base, globalClasses, 0.0)
      val pv = Tensor.toRealVector aligned
      val c0 = Vector.sub (globalClasses, 0)
      val c1 = Vector.sub (globalClasses, 1)
      val thresh = #threshold m
    in
      Tensor.fromVector TensorDtype.i64 ([n],
        Vector.tabulate (n, fn i =>
          if RealVector.sub (pv, i * 2 + 1) >= thresh then c1 else c0))
    end

  fun tunedThresholdInfo (m : tuned_threshold_classifier) =
    {threshold = #threshold m, bestScore = #bestScore m, classes = #classes m}

  fun asTunedThreshold spec : MlPipe.classifier_spec =
    {
      name = "TunedThreshold(" ^ #name (#estimator spec) ^ ")",
      fit = fn (x, y, _) =>
        let val model = fitTunedThreshold spec (x, y)
        in
          {
            name = "TunedThreshold(" ^ #name (#estimator spec) ^ ")",
            classes = #classes model,
            predict = predictTunedThreshold model,
            predictProba = #predictProba (#base model),
            decisionFunction = #decisionFunction (#base model)
          }
        end
    }

  (* ---- Distribution-Free Conformal Prediction ---- *)

  fun checkAlpha (alpha : real) : unit =
    if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse alpha >= 1.0 then
      MlError.fail (MlError.InvalidConfig, "alpha must be finite in (0, 1)")
    else ()

  fun conformalQuantile (scores : real array, alpha : real) : real =
    let
      val m = Array.length scores
      val () = ArraySort.sort Real.compare scores
      val kReal = Real.fromInt (m + 1) * (1.0 - alpha)
      val k = Int.max (1, Real.ceil (kReal - 1.0e~12 * Real.max (1.0, kReal)))
    in
      if k > m then Real.posInf
      else Array.sub (scores, k - 1)
    end

  fun sortProbsDesc (probs : RealVector.vector, rowBase : int, k : int) : int array =
    let
      val order = Array.tabulate (k, fn c => c)
      val () =
        ArraySort.sort (fn (c1, c2) =>
          let
            val p1 = RealVector.sub (probs, rowBase + c1)
            val p2 = RealVector.sub (probs, rowBase + c2)
          in
            case Real.compare (p2, p1) of
              EQUAL => Int.compare (c1, c2)
            | ord => ord
          end) order
    in
      order
    end

  fun fitConformalClassifier {estimator : MlPipe.fitted_classifier,
                              score : conformal_class_score, alpha : real}
                             (xCal : Tensor.f64, yCal : Tensor.i64)
      : split_conformal_classifier =
    let
      val () = checkAlpha alpha
      val () =
        case score of
          Raps {kReg, lamReg, ...} =>
            if kReg < 0 then
              MlError.fail (MlError.InvalidConfig, "RAPS kReg must be >= 0")
            else if not (Real.isFinite lamReg) orelse lamReg < 0.0 then
              MlError.fail (MlError.InvalidConfig, "RAPS lamReg must be finite and >= 0")
            else ()
        | _ => ()
      val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xCal
      val _ = MlMatrix.validateLabels (m, yCal)
      val pp =
        case #predictProba estimator of
          SOME f => f
        | NONE =>
            MlError.fail (MlError.UnsupportedOperation,
              "SplitConformalClassifier requires estimator with predictProba")
      val classes = #classes estimator
      val cv = Tensor.toVector classes
      val k = Vector.length cv
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "estimator must have >= 2 classes")
        else ()
      val probs = Tensor.contiguous (pp xCal)
      val () =
        case Tensor.shape probs of
          [r, c] =>
            if r <> m orelse c <> k then
              MlError.fail (MlError.ShapeMismatch, "predictProba shape mismatch")
            else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "predictProba must return 2-D [n, K]")
      val pv = Tensor.toRealVector probs
      val () = checkFiniteRv ("predictProba", pv)
      val cvSorted = isSortedI64 cv
      val yv = Tensor.toVector yCal
      val yCols = Vector.tabulate (m, fn i =>
        case findClassI64 (cv, cvSorted, Vector.sub (yv, i)) of
          SOME ci => ci
        | NONE =>
            MlError.fail (MlError.InvalidLabel,
              "calibration label missing from fitted estimator classes"))

      val g0 =
        case score of
          Lac => Random.fromSeed 0w0
        | Aps {seed, ...} => Random.fromSeed seed
        | Raps {seed, ...} => Random.fromSeed seed

      val calScores = Array.array (m, 0.0)
      fun computeScore (i : int, g : Random.gen) : unit =
        if i >= m then ()
        else
          let
            val rowBase = i * k
            val yi = Vector.sub (yCols, i)
            val (s, g') =
              case score of
                Lac => (1.0 - RealVector.sub (pv, rowBase + yi), g)
              | Aps {randomized, ...} =>
                  let
                    val order = sortProbsDesc (pv, rowBase, k)
                    fun accum (r, cumBefore) =
                      let
                        val c = Array.sub (order, r)
                        val pc = RealVector.sub (pv, rowBase + c)
                      in
                        if c = yi then (cumBefore, pc)
                        else accum (r + 1, cumBefore + pc)
                      end
                    val (cumBefore, pTrue) = accum (0, 0.0)
                  in
                    if randomized then
                      let val (u, gNext) = Random.real g
                      in (cumBefore + u * pTrue, gNext) end
                    else
                      (cumBefore + pTrue, g)
                  end
              | Raps {kReg, lamReg, randomized, ...} =>
                  let
                    val order = sortProbsDesc (pv, rowBase, k)
                    fun accum (r, cumBefore) =
                      let
                        val c = Array.sub (order, r)
                        val pc = RealVector.sub (pv, rowBase + c)
                        val regPen = if r + 1 > kReg then lamReg else 0.0
                        val mass = pc + regPen
                      in
                        if c = yi then (cumBefore, mass)
                        else accum (r + 1, cumBefore + mass)
                      end
                    val (cumBefore, massTrue) = accum (0, 0.0)
                  in
                    if randomized then
                      let val (u, gNext) = Random.real g
                      in (cumBefore + u * massTrue, gNext) end
                    else
                      (cumBefore + massTrue, g)
                  end
          in
            Array.update (calScores, i, s);
            computeScore (i + 1, g')
          end
      val () = computeScore (0, g0)
      val qHat = conformalQuantile (calScores, alpha)
    in
      {
        estimator = estimator,
        classes = classes,
        score = score,
        alpha = alpha,
        qHat = qHat
      }
    end

  fun predictSetConformal (m : split_conformal_classifier) (x : Tensor.f64) : Tensor.mask =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val pp = valOf (#predictProba (#estimator m))
      val probs = Tensor.contiguous (pp x)
      val k = Tensor.size (#classes m)
      val () =
        case Tensor.shape probs of
          [r, c] =>
            if r <> n orelse c <> k then
              MlError.fail (MlError.ShapeMismatch, "predictProba shape mismatch")
            else ()
        | _ => MlError.fail (MlError.ShapeMismatch, "predictProba must return 2-D [n, K]")
      val pv = Tensor.toRealVector probs
      val () = checkFiniteRv ("predictProba", pv)
      val qHat = #qHat m
      val out = Array.array (n * k, false)

      val g0 =
        case #score m of
          Lac => Random.fromSeed 0w0
        | Aps {seed, ...} => #2 (Random.split (Random.fromSeed seed))
        | Raps {seed, ...} => #2 (Random.split (Random.fromSeed seed))

      fun fillRow (i : int, g : Random.gen) : unit =
        if i >= n then ()
        else
          let
            val rowBase = i * k
            val g' =
              case #score m of
                Lac =>
                  let
                    fun lp c =
                      if c >= k then ()
                      else
                        (if 1.0 - RealVector.sub (pv, rowBase + c) <= qHat then
                           Array.update (out, rowBase + c, true)
                         else ();
                         lp (c + 1))
                  in
                    lp 0; g
                  end
              | Aps {randomized, ...} =>
                  let
                    val order = sortProbsDesc (pv, rowBase, k)
                  in
                    if randomized then
                      let
                        val (u, gNext) = Random.real g
                        fun lp (r, cumBefore) =
                          if r >= k then ()
                          else
                            let
                              val c = Array.sub (order, r)
                              val pc = RealVector.sub (pv, rowBase + c)
                            in
                              if cumBefore + u * pc <= qHat then
                                (Array.update (out, rowBase + c, true);
                                 lp (r + 1, cumBefore + pc))
                              else
                                ()
                            end
                      in
                        lp (0, 0.0); gNext
                      end
                    else
                      let
                        fun lp (r, cumBefore) =
                          if r >= k then ()
                          else
                            let
                              val c = Array.sub (order, r)
                              val pc = RealVector.sub (pv, rowBase + c)
                            in
                              if cumBefore < qHat orelse cumBefore + pc <= qHat then
                                (Array.update (out, rowBase + c, true);
                                 lp (r + 1, cumBefore + pc))
                              else
                                ()
                            end
                      in
                        lp (0, 0.0); g
                      end
                  end
              | Raps {kReg, lamReg, randomized, ...} =>
                  let
                    val order = sortProbsDesc (pv, rowBase, k)
                  in
                    if randomized then
                      let
                        val (u, gNext) = Random.real g
                        fun lp (r, cumBefore) =
                          if r >= k then ()
                          else
                            let
                              val c = Array.sub (order, r)
                              val pc = RealVector.sub (pv, rowBase + c)
                              val regPen = if r + 1 > kReg then lamReg else 0.0
                              val mass = pc + regPen
                            in
                              if cumBefore + u * mass <= qHat then
                                (Array.update (out, rowBase + c, true);
                                 lp (r + 1, cumBefore + mass))
                              else
                                ()
                            end
                      in
                        lp (0, 0.0); gNext
                      end
                    else
                      let
                        fun lp (r, cumBefore) =
                          if r >= k then ()
                          else
                            let
                              val c = Array.sub (order, r)
                              val pc = RealVector.sub (pv, rowBase + c)
                              val regPen = if r + 1 > kReg then lamReg else 0.0
                              val mass = pc + regPen
                            in
                              if cumBefore < qHat orelse cumBefore + mass <= qHat then
                                (Array.update (out, rowBase + c, true);
                                 lp (r + 1, cumBefore + mass))
                              else
                                ()
                            end
                      in
                        lp (0, 0.0); g
                      end
                  end
          in
            fillRow (i + 1, g')
          end
      val () = fillRow (0, g0)
    in
      Tensor.fromVector TensorDtype.bool ([n, k], Array.vector out)
    end

  fun conformalClassifierCoverage (m : split_conformal_classifier)
                                  (xTest : Tensor.f64, yTest : Tensor.i64) =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} xTest
      val _ = MlMatrix.validateLabels (n, yTest)
      val masks = Tensor.contiguous (predictSetConformal m xTest)
      val cv = Tensor.toVector (#classes m)
      val cvSorted = isSortedI64 cv
      val k = Vector.length cv
      val yv = Tensor.toVector yTest
      val mv = Tensor.toVector masks
      fun lp (i, covAcc, sizeAcc) =
        if i >= n then
          let val dn = Real.fromInt n
          in
            {
              coverage = Real.fromInt covAcc / dn,
              avgSetSize = Real.fromInt sizeAcc / dn,
              qHat = #qHat m
            }
          end
        else
          let
            val colIdx =
              case findClassI64 (cv, cvSorted, Vector.sub (yv, i)) of
                SOME c => c
              | NONE =>
                  MlError.fail (MlError.InvalidLabel,
                    "test label missing from fitted estimator classes")
            val rowBase = i * k
            val covered = if Vector.sub (mv, rowBase + colIdx) then 1 else 0
            fun cntRow (c, s) =
              if c >= k then s
              else cntRow (c + 1, s + (if Vector.sub (mv, rowBase + c) then 1 else 0))
          in
            lp (i + 1, covAcc + covered, sizeAcc + cntRow (0, 0))
          end
    in
      lp (0, 0, 0)
    end

  (* ---- Split Conformal Regressor & CQR ---- *)

  fun fitConformalRegressor {estimator : MlPipe.fitted_regressor, alpha : real}
                            (xCal : Tensor.f64, yCal : Tensor.f64)
      : split_conformal_regressor =
    let
      val () = checkAlpha alpha
      val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xCal
      val () = MlMatrix.validateTarget1d (m, yCal)
      val yHat = #predict estimator xCal
      val (my, hv) = checkFinite1d ("predictions", yHat)
      val () =
        if my <> m then MlError.fail (MlError.ShapeMismatch, "prediction length mismatch")
        else ()
      val yv = Tensor.toRealVector (Tensor.contiguous yCal)
      val scores = Array.tabulate (m, fn i =>
        Real.abs (RealVector.sub (yv, i) - RealVector.sub (hv, i)))
      val qHat = conformalQuantile (scores, alpha)
    in
      {estimator = estimator, alpha = alpha, qHat = qHat}
    end

  fun predictIntervalConformal (m : split_conformal_regressor) (x : Tensor.f64) =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val yHat = #predict (#estimator m) x
      val (ny, hv) = checkFinite1d ("predictions", yHat)
      val () =
        if ny <> n then MlError.fail (MlError.ShapeMismatch, "prediction length mismatch")
        else ()
      val qHat = #qHat m
      val lo = RealVector.tabulate (n, fn i => RealVector.sub (hv, i) - qHat)
      val hi = RealVector.tabulate (n, fn i => RealVector.sub (hv, i) + qHat)
    in
      {
        pred = Tensor.fromRealVector ([n], hv),
        lower = Tensor.fromRealVector ([n], lo),
        upper = Tensor.fromRealVector ([n], hi)
      }
    end

  fun fitCqrRegressor {lowerEstimator : MlPipe.fitted_regressor,
                       upperEstimator : MlPipe.fitted_regressor,
                       alpha : real}
                      (xCal : Tensor.f64, yCal : Tensor.f64)
      : cqr_conformal_regressor =
    let
      val () = checkAlpha alpha
      val (m, _) = MlMatrix.validateDense2d {allowNaN = true} xCal
      val () = MlMatrix.validateTarget1d (m, yCal)
      val qLo = #predict lowerEstimator xCal
      val qHi = #predict upperEstimator xCal
      val (ml, loV) = checkFinite1d ("lower predictions", qLo)
      val (mh, hiV) = checkFinite1d ("upper predictions", qHi)
      val () =
        if ml <> m orelse mh <> m then
          MlError.fail (MlError.ShapeMismatch, "quantile prediction length mismatch")
        else ()
      val yv = Tensor.toRealVector (Tensor.contiguous yCal)
      val scores = Array.tabulate (m, fn i =>
        let
          val yi = RealVector.sub (yv, i)
          val l = RealVector.sub (loV, i)
          val h = RealVector.sub (hiV, i)
        in
          Real.max (l - yi, yi - h)
        end)
      val qHat = conformalQuantile (scores, alpha)
    in
      {
        lowerEstimator = lowerEstimator,
        upperEstimator = upperEstimator,
        alpha = alpha,
        qHat = qHat
      }
    end

  fun predictIntervalCqr (m : cqr_conformal_regressor) (x : Tensor.f64) =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = true} x
      val qLo = #predict (#lowerEstimator m) x
      val qHi = #predict (#upperEstimator m) x
      val (nl, loV) = checkFinite1d ("lower predictions", qLo)
      val (nh, hiV) = checkFinite1d ("upper predictions", qHi)
      val () =
        if nl <> n orelse nh <> n then
          MlError.fail (MlError.ShapeMismatch, "quantile prediction length mismatch")
        else ()
      val qHat = #qHat m
      val lo = RealVector.tabulate (n, fn i => RealVector.sub (loV, i) - qHat)
      val hi = RealVector.tabulate (n, fn i => RealVector.sub (hiV, i) + qHat)
      val mid = RealVector.tabulate (n, fn i =>
        0.5 * (RealVector.sub (loV, i) + RealVector.sub (hiV, i)))
    in
      {
        pred = Tensor.fromRealVector ([n], mid),
        lower = Tensor.fromRealVector ([n], lo),
        upper = Tensor.fromRealVector ([n], hi)
      }
    end
end
