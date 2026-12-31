(* FITPACK-style 1D B-spline curve and 2D tensor-product B-spline surface
   fitting: fixed-knot weighted least squares via banded Givens QR with SVD
   fallback, Dierckx automatic-knot smoothing splines, exact evaluation,
   arbitrary-order partial derivatives, definite integrals, and
   shape-constrained B-spline fitting via Goldfarb-Idnani dual active-set QP.

   Implements: BSPLINE_FIT *)
structure BSplineFit :> BSPLINE_FIT =
struct
  datatype shape_constraint =
      NonNegative
    | MonotoneIncreasing
    | MonotoneDecreasing
    | Convex
    | Concave
    | ClampLeft of {value : real, deriv : real option}
    | ClampRight of {value : real, deriv : real option}
    | Bounds of {lower : real option, upper : real option}

  type curve = {
    knots : RealVector.vector,
    coeffs : RealVector.vector,
    degree : int,
    lo : real,
    hi : real,
    residualSumSq : real,
    extrap : Spline.extrap_mode
  }

  type surface = {
    knotsX : RealVector.vector,
    knotsY : RealVector.vector,
    coeffs : Tensor.f64, (* shape [nx, ny] *)
    degreeX : int,
    degreeY : int,
    xLo : real, xHi : real,
    yLo : real, yHi : real,
    residualSumSq : real,
    extrap : Spline.extrap_mode
  }

  (* ---- Validation Helpers ---- *)

  fun resolveLimits (limOpt : InterpLimits.t option) : InterpLimits.t =
    let
      val lim = Option.getOpt (limOpt, InterpLimits.default)
      val () = InterpLimits.validate lim
    in
      lim
    end

  fun checkFiniteVec (whereName : string, label : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite value in " ^ label)

  fun validateWeights (whereName : string, n : int, wOpt : RealVector.vector option) : RealVector.vector =
    case wOpt of
      NONE => RealVector.tabulate (n, fn _ => 1.0)
    | SOME w =>
        let
          val () =
            if RealVector.length w <> n then
              InterpError.fail (InterpError.InvalidInput, whereName ^ ": weights length mismatch")
            else ()
          val () = checkFiniteVec (whereName, "weights", w)
          val () =
            if RealVector.all (fn x => x > 0.0) w then ()
            else InterpError.fail (InterpError.InvalidInput, whereName ^ ": weights must be strictly positive")
        in
          w
        end

  fun minMaxVec (v : RealVector.vector) : real * real =
    let
      val n = RealVector.length v
      fun loop (i, mn, mx) =
        if i >= n then (mn, mx)
        else
          let val x = RealVector.sub (v, i)
          in loop (i + 1, Real.min (mn, x), Real.max (mx, x)) end
    in
      loop (1, RealVector.sub (v, 0), RealVector.sub (v, 0))
    end

  fun buildClampedKnots (whereName : string, interiorKnots : RealVector.vector,
                         degree : int, lo : real, hi : real, lim : InterpLimits.t) : RealVector.vector =
    let
      val () =
        if degree < 0 then
          InterpError.fail (InterpError.InvalidConfig, whereName ^ ": degree must be non-negative")
        else if degree > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, whereName ^ ": degree exceeds maxDegree")
        else if not (Real.isFinite lo) orelse not (Real.isFinite hi) then
          InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite domain bounds")
        else if lo >= hi then
          InterpError.fail (InterpError.InvalidConfig, whereName ^ ": require lo < hi")
        else ()
      val () = checkFiniteVec (whereName, "interiorKnots", interiorKnots)
      val nInt = RealVector.length interiorKnots
      val totalK = 2 * (degree + 1) + nInt
      val () =
        if totalK > #maxKnots lim then
          InterpError.fail (InterpError.LimitExceeded, whereName ^ ": total knot count exceeds maxKnots")
        else ()
      fun chk i =
        if i >= nInt then ()
        else
          let val ti = RealVector.sub (interiorKnots, i)
          in
            if ti <= lo orelse ti >= hi then
              InterpError.fail (InterpError.InvalidInput, whereName ^ ": interior knots must lie strictly inside (lo, hi)")
            else if i > 0 andalso ti < RealVector.sub (interiorKnots, i - 1) then
              InterpError.fail (InterpError.UnsortedNodes, whereName ^ ": interior knots must be non-decreasing")
            else chk (i + 1)
          end
      val () = chk 0
    in
      Spline.clampedKnotVector {interiorKnots = interiorKnots, degree = degree, lo = lo, hi = hi}
      handle MathError.Error {msg, ...} => InterpError.fail (InterpError.InvalidInput, whereName ^ ": " ^ msg)
    end

  (* ---- Exact Banded Givens QR with SVD Fallback ---- *)

  fun givens (a : real, b : real) : real * real * real =
    if Real.== (b, 0.0) then (1.0, 0.0, a)
    else if Real.== (a, 0.0) then (0.0, if b >= 0.0 then 1.0 else ~1.0, Real.abs b)
    else if Real.abs b > Real.abs a then
      let
        val t = a / b
        val r = Math.sqrt (1.0 + t * t)
        val s = (if b >= 0.0 then 1.0 else ~1.0) / r
      in
        (s * t, s, Real.abs b * r)
      end
    else
      let
        val t = b / a
        val r = Math.sqrt (1.0 + t * t)
        val c = (if a >= 0.0 then 1.0 else ~1.0) / r
      in
        (c, c * t, Real.abs a * r)
      end

  (* Sparse row representation: (startCol, denseRowSlice of length <= bw, rhs). *)
  type band_row = int * RealVector.vector * real

  (* Solves min ||A c - b||_2 via banded Givens QR; falls back to dense SVD if rank-deficient. *)
  fun solveBandedLS (nBasis : int, bw : int, rows : band_row list) : RealVector.vector =
    let
      val rArr = RealArray.array (nBasis * bw, 0.0)
      val zArr = RealArray.array (nBasis, 0.0)
      val buf = RealArray.array (bw, 0.0)

      fun reduceRow (startCol : int, vals : RealVector.vector, rhs0 : real) : unit =
        let
          val len = RealVector.length vals
          fun initBuf j =
            if j >= bw then ()
            else (RealArray.update (buf, j, if j < len then RealVector.sub (vals, j) else 0.0);
                  initBuf (j + 1))
          val () = initBuf 0
          fun elim (col : int, rhs : real) : unit =
            if col >= nBasis then ()
            else
              let
                val b0 = RealArray.sub (buf, 0)
              in
                if Real.== (b0, 0.0) then
                  let
                    fun shift j =
                      if j >= bw - 1 then RealArray.update (buf, bw - 1, 0.0)
                      else (RealArray.update (buf, j, RealArray.sub (buf, j + 1)); shift (j + 1))
                    fun anyNz j =
                      if j >= bw then false
                      else if not (Real.== (RealArray.sub (buf, j), 0.0)) then true
                      else anyNz (j + 1)
                  in
                    shift 0;
                    if anyNz 0 then elim (col + 1, rhs) else ()
                  end
                else
                  let
                    val rDiag = RealArray.sub (rArr, col * bw)
                    val (c, s, rNew) = givens (rDiag, b0)
                    val () = RealArray.update (rArr, col * bw, rNew)
                    val maxD = Int.min (bw - 1, nBasis - 1 - col)
                    fun rotCols d =
                      if d > maxD then ()
                      else
                        let
                          val rVal = RealArray.sub (rArr, col * bw + d)
                          val bVal = RealArray.sub (buf, d)
                        in
                          RealArray.update (rArr, col * bw + d, c * rVal + s * bVal);
                          RealArray.update (buf, d - 1, ~s * rVal + c * bVal);
                          rotCols (d + 1)
                        end
                    val () = rotCols 1
                    val () = RealArray.update (buf, bw - 1, 0.0)
                    val zVal = RealArray.sub (zArr, col)
                    val () = RealArray.update (zArr, col, c * zVal + s * rhs)
                    val rhsNext = ~s * zVal + c * rhs
                  in
                    elim (col + 1, rhsNext)
                  end
              end
        in
          elim (startCol, rhs0)
        end

      val () = List.app reduceRow rows

      (* Check diagonal conditioning of R. *)
      fun scanDiag (i, mn, mx) =
        if i >= nBasis then (mn, mx)
        else
          let val d = Real.abs (RealArray.sub (rArr, i * bw))
          in scanDiag (i + 1, Real.min (mn, d), Real.max (mx, d)) end
      val (minD, maxD) = scanDiag (0, Real.posInf, 0.0)
    in
      if maxD > 0.0 andalso minD > 1.0e~12 * maxD then
        let
          val xArr = RealArray.array (nBasis, 0.0)
          fun backSub i =
            if i < 0 then ()
            else
              let
                val maxD = Int.min (bw - 1, nBasis - 1 - i)
                fun sumOff (d, acc) =
                  if d > maxD then acc
                  else sumOff (d + 1, acc + RealArray.sub (rArr, i * bw + d) * RealArray.sub (xArr, i + d))
                val xi = (RealArray.sub (zArr, i) - sumOff (1, 0.0)) / RealArray.sub (rArr, i * bw)
              in
                RealArray.update (xArr, i, xi);
                backSub (i - 1)
              end
          val () = backSub (nBasis - 1)
        in
          RealArray.vector xArr
        end
      else
        (* Rank-deficient fallback: dense SVD least squares over R and z (or original rows). *)
        let
          val nRows = List.length rows
          val aArr = RealArray.array (nRows * nBasis, 0.0)
          val bArr = RealArray.array (nRows, 0.0)
          fun fill (rIdx, []) = ()
            | fill (rIdx, (sc, rv, rhs) :: rest) =
                let
                  val len = RealVector.length rv
                  fun cp j =
                    if j >= len then ()
                    else (if sc + j < nBasis then
                            RealArray.update (aArr, rIdx * nBasis + (sc + j), RealVector.sub (rv, j))
                          else ();
                          cp (j + 1))
                in
                  cp 0;
                  RealArray.update (bArr, rIdx, rhs);
                  fill (rIdx + 1, rest)
                end
          val () = fill (0, rows)
          val {solution, ...} =
            Lapack.lstsq {rcond = SOME 1.0e~12}
              (Tensor.fromRealVector ([nRows, nBasis], RealArray.vector aArr),
               Tensor.fromRealVector ([nRows], RealArray.vector bArr))
            handle TensorError.Error _ =>
                     InterpError.fail (InterpError.SingularSystem, "BSplineFit: SVD fallback failed")
        in
          Tensor.toRealVector solution
        end
    end

  (* Extract the contiguous nonzero slice of a B-spline basis vector as (startCol, slice). *)
  fun extractBandSlice (row : RealVector.vector, maxLen : int) : int * RealVector.vector =
    let
      val n = RealVector.length row
      fun findFirst i =
        if i >= n then n
        else if not (Real.== (RealVector.sub (row, i), 0.0)) then i
        else findFirst (i + 1)
      val s = findFirst 0
    in
      if s >= n then (0, RealVector.fromList [0.0])
      else
        let
          val len = Int.min (maxLen, n - s)
        in
          (s, RealVector.tabulate (len, fn j => RealVector.sub (row, s + j)))
        end
    end

  fun evalCurveRaw (knots : RealVector.vector, coeffs : RealVector.vector,
                    degree : int, extrap : Spline.extrap_mode, x : real) : real =
    let
      val row = Spline.bsplineBasis {knots = knots, degree = degree, extrap = extrap} x
      val n = RealVector.length coeffs
      fun dot (j, acc) =
        if j >= n then acc else dot (j + 1, acc + RealVector.sub (coeffs, j) * RealVector.sub (row, j))
    in
      dot (0, 0.0)
    end

  fun weightedResidual1d (knots : RealVector.vector, coeffs : RealVector.vector, degree : int,
                          xs : RealVector.vector, ys : RealVector.vector, ws : RealVector.vector) : real =
    let
      val basisFn = Spline.bsplineBasis {knots = knots, degree = degree, extrap = Spline.ExtrapClamp}
      val m = RealVector.length xs
      val nB = RealVector.length coeffs
      fun loop (i, acc) =
        if i >= m then acc
        else
          let
            val row = basisFn (RealVector.sub (xs, i))
            fun dot (j, s) = if j >= nB then s else dot (j + 1, s + RealVector.sub (coeffs, j) * RealVector.sub (row, j))
            val r = RealVector.sub (ws, i) * (RealVector.sub (ys, i) - dot (0, 0.0))
          in
            loop (i + 1, acc + r * r)
          end
    in
      loop (0, 0.0)
    end

  (* ---- 1D Curve Constructors ---- *)

  fun fromKnotsCoeffs {knots : RealVector.vector, coeffs : RealVector.vector,
                       degree : int, extrap : Spline.extrap_mode} : curve =
    let
      val () =
        if degree < 0 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fromKnotsCoeffs: degree must be non-negative")
        else ()
      val () = checkFiniteVec ("BSplineFit.fromKnotsCoeffs", "knots", knots)
      val () = checkFiniteVec ("BSplineFit.fromKnotsCoeffs", "coeffs", coeffs)
      val m = RealVector.length knots
      val nBasis = m - degree - 1
      val () =
        if m < 2 * degree + 2 then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fromKnotsCoeffs: knot vector too short for degree")
        else if RealVector.length coeffs <> nBasis then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fromKnotsCoeffs: coeffs length must equal length knots - degree - 1")
        else ()
      fun chk i =
        if i >= m then ()
        else if RealVector.sub (knots, i) < RealVector.sub (knots, i - 1) then
          InterpError.fail (InterpError.UnsortedNodes, "BSplineFit.fromKnotsCoeffs: knots must be non-decreasing")
        else chk (i + 1)
      val () = chk 1
      val lo = RealVector.sub (knots, degree)
      val hi = RealVector.sub (knots, m - degree - 1)
      val () =
        if lo >= hi then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fromKnotsCoeffs: boundary knot interval must have positive width")
        else ()
    in
      {knots = knots, coeffs = coeffs, degree = degree, lo = lo, hi = hi, residualSumSq = 0.0, extrap = extrap}
    end

  fun fitCurveLS {xs : RealVector.vector, ys : RealVector.vector,
                  weights : RealVector.vector option, interiorKnots : RealVector.vector,
                  degree : int, lo : real option, hi : real option,
                  extrap : Spline.extrap_mode option, limits : InterpLimits.t option} : curve =
    let
      val lim = resolveLimits limits
      val m = RealVector.length xs
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitCurveLS: empty data")
        else if RealVector.length ys <> m then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitCurveLS: xs and ys length mismatch")
        else if m > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitCurveLS: data size exceeds maxNodes")
        else ()
      val () = checkFiniteVec ("BSplineFit.fitCurveLS", "xs", xs)
      val () = checkFiniteVec ("BSplineFit.fitCurveLS", "ys", ys)
      val ws = validateWeights ("BSplineFit.fitCurveLS", m, weights)
      val (xMin, xMax) = minMaxVec xs
      val domLo = Option.getOpt (lo, xMin)
      val domHi = Option.getOpt (hi, xMax)
      val () =
        if xMin < domLo - 1.0e~12 orelse xMax > domHi + 1.0e~12 then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitCurveLS: data points lie outside [lo, hi]")
        else ()
      val knots = buildClampedKnots ("BSplineFit.fitCurveLS", interiorKnots, degree, domLo, domHi, lim)
      val nBasis = RealVector.length knots - degree - 1
      val () =
        if m < nBasis then
          InterpError.fail (InterpError.InsufficientData,
            "BSplineFit.fitCurveLS: need at least " ^ Int.toString nBasis ^ " data points for " ^ Int.toString nBasis ^ " basis functions")
        else ()
      val basisFn = Spline.bsplineBasis {knots = knots, degree = degree, extrap = Spline.ExtrapClamp}
      val rows = List.tabulate (m, fn i =>
        let
          val wi = RealVector.sub (ws, i)
          val xi = Real.max (domLo, Real.min (domHi, RealVector.sub (xs, i)))
          val (sc, sl) = extractBandSlice (basisFn xi, degree + 1)
          val scaled = RealVector.map (fn v => wi * v) sl
        in
          (sc, scaled, wi * RealVector.sub (ys, i))
        end)
      val coeffs = solveBandedLS (nBasis, degree + 1, rows)
      val fp = weightedResidual1d (knots, coeffs, degree, xs, ys, ws)
      val effExtrap = Option.getOpt (extrap, Spline.ExtrapLinear)
    in
      {knots = knots, coeffs = coeffs, degree = degree, lo = domLo, hi = domHi,
       residualSumSq = fp, extrap = effExtrap}
    end

  (* ---- Dierckx FITPACK Automatic-Knot Smoothing 1D Curve (`e02be`) ---- *)

  (* Build exact k-th derivative jump rows at every interior knot of clamped `knots`. *)
  fun buildJumpRows1d (knots : RealVector.vector, degree : int) : band_row list =
    let
      val mK = RealVector.length knots
      val nInt = mK - 2 * (degree + 1)
    in
      if nInt <= 0 then []
      else
        let
          val bdFn = Spline.bsplineBasisAndDerivs
            {knots = knots, degree = degree, maxDeriv = degree, extrap = Spline.ExtrapClamp}
          val nBasis = mK - degree - 1
          fun mkRow l =
            let
              val tPrev = RealVector.sub (knots, degree + l)
              val tCurr = RealVector.sub (knots, degree + 1 + l)
              val tNext = RealVector.sub (knots, degree + 2 + l)
              val xL = 0.5 * (tPrev + tCurr)
              val xR = 0.5 * (tCurr + tNext)
              val dL = Vector.sub (bdFn xL, degree)
              val dR = Vector.sub (bdFn xR, degree)
              val len = Int.min (degree + 2, nBasis - l)
              val sl = RealVector.tabulate (len, fn j => RealVector.sub (dR, l + j) - RealVector.sub (dL, l + j))
            in
              (l, sl, 0.0)
            end
        in
          List.tabulate (nInt, mkRow)
        end
    end

  (* Dierckx `fprati` rational interpolation step for monotonic F(p) = S. *)
  fun rationalStep (p1, f1, p2, f2, p3, f3, pLo, pHi) : real =
    let
      val h1 = f1 * (f2 - f3)
      val h2 = f2 * (f3 - f1)
      val h3 = f3 * (f1 - f2)
      val num = ~(p1 * p2 * h3 + p2 * p3 * h1 + p3 * p1 * h2)
      val den = p1 * h1 + p2 * h2 + p3 * h3
      val geoMid = Math.sqrt (pLo * pHi)
    in
      if not (Real.isFinite num) orelse not (Real.isFinite den) orelse Real.abs den < 1.0e~30 then
        geoMid
      else
        let val pCand = num / den
        in
          if Real.isFinite pCand andalso pCand > pLo * 1.0001 andalso pCand < pHi * 0.9999 then
            pCand
          else geoMid
        end
    end

  fun fitCurveSmooth {xs : RealVector.vector, ys : RealVector.vector,
                      weights : RealVector.vector option, degree : int, smoothing : real,
                      lo : real option, hi : real option, maxInteriorKnots : int option,
                      extrap : Spline.extrap_mode option, limits : InterpLimits.t option} : curve =
    let
      val lim = resolveLimits limits
      val m = RealVector.length xs
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitCurveSmooth: empty data")
        else if RealVector.length ys <> m then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitCurveSmooth: xs and ys length mismatch")
        else if m > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitCurveSmooth: data size exceeds maxNodes")
        else if degree < 1 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveSmooth: degree must be >= 1")
        else if degree > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitCurveSmooth: degree exceeds maxDegree")
        else if m < degree + 1 then
          InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitCurveSmooth: need at least degree + 1 data points")
        else if not (Real.isFinite smoothing) then
          InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitCurveSmooth: non-finite smoothing factor")
        else if smoothing < 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveSmooth: smoothing must be non-negative")
        else ()
      val () = checkFiniteVec ("BSplineFit.fitCurveSmooth", "xs", xs)
      val () = checkFiniteVec ("BSplineFit.fitCurveSmooth", "ys", ys)
      val ws = validateWeights ("BSplineFit.fitCurveSmooth", m, weights)
      (* Sort (xs, ys, ws) ascending by x. *)
      val idxArr = Array.tabulate (m, fn i => i)
      val () = ArraySort.sort (fn (i, j) =>
        Real.compare (RealVector.sub (xs, i), RealVector.sub (xs, j))) idxArr
      val xsS = RealVector.tabulate (m, fn k => RealVector.sub (xs, Array.sub (idxArr, k)))
      val ysS = RealVector.tabulate (m, fn k => RealVector.sub (ys, Array.sub (idxArr, k)))
      val wsS = RealVector.tabulate (m, fn k => RealVector.sub (ws, Array.sub (idxArr, k)))
      val domLo = Option.getOpt (lo, RealVector.sub (xsS, 0))
      val domHi = Option.getOpt (hi, RealVector.sub (xsS, m - 1))
      val () =
        if not (Real.isFinite domLo) orelse not (Real.isFinite domHi) orelse domLo >= domHi then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveSmooth: require finite lo < hi")
        else if RealVector.sub (xsS, 0) < domLo - 1.0e~12 orelse RealVector.sub (xsS, m - 1) > domHi + 1.0e~12 then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitCurveSmooth: data outside [lo, hi]")
        else ()
      val effExtrap = Option.getOpt (extrap, Spline.ExtrapLinear)
      val limitMaxInt = Int.max (0, #maxKnots lim - 2 * (degree + 1))
      val dataMaxInt = Int.max (0, m - degree - 1)
      val maxInt = Int.min (limitMaxInt, Int.min (dataMaxInt, Option.getOpt (maxInteriorKnots, dataMaxInt)))
      val () =
        if Option.getOpt (maxInteriorKnots, 0) < 0 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveSmooth: maxInteriorKnots must be non-negative")
        else ()

      fun fitUnsmoothed (intKnots : RealVector.vector) : RealVector.vector * RealVector.vector * real =
        let
          val knots = Spline.clampedKnotVector {interiorKnots = intKnots, degree = degree, lo = domLo, hi = domHi}
          val nBasis = RealVector.length knots - degree - 1
          val basisFn = Spline.bsplineBasis {knots = knots, degree = degree, extrap = Spline.ExtrapClamp}
          val rows = List.tabulate (m, fn i =>
            let
              val wi = RealVector.sub (wsS, i)
              val xi = Real.max (domLo, Real.min (domHi, RealVector.sub (xsS, i)))
              val (sc, sl) = extractBandSlice (basisFn xi, degree + 1)
            in
              (sc, RealVector.map (fn v => wi * v) sl, wi * RealVector.sub (ysS, i))
            end)
          val coeffs = solveBandedLS (nBasis, degree + 1, rows)
          val fp = weightedResidual1d (knots, coeffs, degree, xsS, ysS, wsS)
        in
          (knots, coeffs, fp)
        end

      (* Step 1: 0 interior knots (degree-k weighted polynomial fit). *)
      val (k0, c0, fp0) = fitUnsmoothed (RealVector.fromList [])
      val relTol = 1.0e~3
    in
      if fp0 <= smoothing * (1.0 + relTol) orelse maxInt = 0 then
        {knots = k0, coeffs = c0, degree = degree, lo = domLo, hi = domHi,
         residualSumSq = fp0, extrap = effExtrap}
      else
        let
          (* Step 2: Adaptive knot insertion in intervals with largest weighted squared residual. *)
          val epsKnot = 1.0e~10 * (domHi - domLo)

          fun chooseNextKnot (intKnots : RealVector.vector, knots : RealVector.vector,
                              coeffs : RealVector.vector) : real option =
            let
              val g = RealVector.length intKnots
              val nSpan = g + 1
              val spanLo = fn s => if s = 0 then domLo else RealVector.sub (intKnots, s - 1)
              val spanHi = fn s => if s = g then domHi else RealVector.sub (intKnots, s)
              val spanErr = RealArray.array (nSpan, 0.0)
              val spanPts = Array.array (nSpan, [] : real list)
              val basisFn = Spline.bsplineBasis {knots = knots, degree = degree, extrap = Spline.ExtrapClamp}
              val nB = RealVector.length coeffs
              fun accum i =
                if i >= m then ()
                else
                  let
                    val xi = RealVector.sub (xsS, i)
                    val s = Int.min (g, BinarySearch.partitionPoint (fn j => RealVector.sub (intKnots, j) <= xi) (0, g))
                    val row = basisFn (Real.max (domLo, Real.min (domHi, xi)))
                    fun dot (j, acc) = if j >= nB then acc else dot (j + 1, acc + RealVector.sub (coeffs, j) * RealVector.sub (row, j))
                    val r = RealVector.sub (wsS, i) * (RealVector.sub (ysS, i) - dot (0, 0.0))
                  in
                    RealArray.update (spanErr, s, RealArray.sub (spanErr, s) + r * r);
                    if xi > spanLo s + epsKnot andalso xi < spanHi s - epsKnot then
                      Array.update (spanPts, s, xi :: Array.sub (spanPts, s))
                    else ();
                    accum (i + 1)
                  end
              val () = accum 0
              (* Pick span with maximum residual that can accept a strictly interior knot. *)
              fun pickBest (s, bestS, bestErr, bestKnotOpt) =
                if s >= nSpan then bestKnotOpt
                else
                  let
                    val errS = RealArray.sub (spanErr, s)
                    val ptsS = Array.sub (spanPts, s)
                    val candOpt =
                      if not (List.null ptsS) then
                        let
                          val sorted = List.rev ptsS
                          val kMid = List.length sorted div 2
                          val xMid = List.nth (sorted, kMid)
                        in SOME xMid end
                      else if spanHi s - spanLo s > 2.0 * epsKnot andalso errS > 0.0 then
                        SOME (0.5 * (spanLo s + spanHi s))
                      else NONE
                  in
                    case candOpt of
                      SOME xNew =>
                        if errS > bestErr then pickBest (s + 1, s, errS, SOME xNew)
                        else pickBest (s + 1, bestS, bestErr, bestKnotOpt)
                    | NONE => pickBest (s + 1, bestS, bestErr, bestKnotOpt)
                  end
            in
              pickBest (0, ~1, ~1.0, NONE)
            end

          fun insertSorted (v : RealVector.vector, x : real) : RealVector.vector =
            let
              val g = RealVector.length v
              val pos = BinarySearch.partitionPoint (fn j => RealVector.sub (v, j) < x) (0, g)
            in
              RealVector.tabulate (g + 1, fn i =>
                if i < pos then RealVector.sub (v, i)
                else if i = pos then x
                else RealVector.sub (v, i - 1))
            end

          fun growKnots (intK : RealVector.vector, knots : RealVector.vector,
                         coeffs : RealVector.vector, fp : real)
              : RealVector.vector * RealVector.vector * RealVector.vector * real =
            if fp <= smoothing orelse RealVector.length intK >= maxInt then
              (intK, knots, coeffs, fp)
            else
              case chooseNextKnot (intK, knots, coeffs) of
                NONE => (intK, knots, coeffs, fp)
              | SOME xNew =>
                  let
                    val nextInt = insertSorted (intK, xNew)
                    val (nk, nc, nfp) = fitUnsmoothed nextInt
                  in
                    growKnots (nextInt, nk, nc, nfp)
                  end

          val (finalInt, finalKnots, unsmoothedCoeffs, fpInf) =
            growKnots (RealVector.fromList [], k0, c0, fp0)
        in
          if Real.== (smoothing, 0.0) orelse fpInf >= smoothing * (1.0 - relTol)
             orelse RealVector.length finalInt = 0 then
            {knots = finalKnots, coeffs = unsmoothedCoeffs, degree = degree,
             lo = domLo, hi = domHi, residualSumSq = fpInf, extrap = effExtrap}
          else
            (* Step 3: Solve for smoothing parameter p > 0 such that F(p) = S via rational interpolation. *)
            let
              val nBasis = RealVector.length finalKnots - degree - 1
              val basisFn = Spline.bsplineBasis {knots = finalKnots, degree = degree, extrap = Spline.ExtrapClamp}
              val dataBaseRows = List.tabulate (m, fn i =>
                let
                  val wi = RealVector.sub (wsS, i)
                  val xi = Real.max (domLo, Real.min (domHi, RealVector.sub (xsS, i)))
                  val (sc, sl) = extractBandSlice (basisFn xi, degree + 1)
                in
                  (sc, RealVector.map (fn v => wi * v) sl, wi * RealVector.sub (ysS, i))
                end)
              val jumpRows = buildJumpRows1d (finalKnots, degree)
              fun rowNormSq rows =
                List.foldl (fn ((_, rv, _), acc) =>
                  RealVector.foldl (fn (v, s) => s + v * v) acc rv) 0.0 rows
              val dNorm2 = rowNormSq jumpRows
              val bNorm2 = rowNormSq dataBaseRows
              val pInit = if bNorm2 > 0.0 andalso dNorm2 > 0.0 then dNorm2 / bNorm2 else 1.0

              fun evalP (p : real) : RealVector.vector * real =
                let
                  val sp = Math.sqrt p
                  val scaledData = List.map (fn (sc, rv, rhs) =>
                    (sc, RealVector.map (fn v => sp * v) rv, sp * rhs)) dataBaseRows
                  val coeffs = solveBandedLS (nBasis, degree + 2, scaledData @ jumpRows)
                  val fp = weightedResidual1d (finalKnots, coeffs, degree, xsS, ysS, wsS)
                in
                  (coeffs, fp)
                end

              val maxIt = Int.min (#maxIter lim, 80)
              val tolS = relTol * smoothing

              (* Bracket pLo (F(pLo) > S) and pHi (F(pHi) <= S). *)
              fun findBracket (p : real, cP : RealVector.vector, fP : real, step : int) =
                if Real.abs (fP - smoothing) <= tolS orelse step >= maxIt then
                  (p, cP, fP, p, cP, fP, true)
                else if fP > smoothing then
                  let
                    val pNext = p * 10.0
                    val (cNext, fNext) = evalP pNext
                  in
                    if fNext <= smoothing then (p, cP, fP, pNext, cNext, fNext, false)
                    else findBracket (pNext, cNext, fNext, step + 1)
                  end
                else
                  let
                    val pNext = p * 0.1
                    val (cNext, fNext) = evalP pNext
                  in
                    if fNext > smoothing then (pNext, cNext, fNext, p, cP, fP, false)
                    else findBracket (pNext, cNext, fNext, step + 1)
                  end

              val (cInit, fInit) = evalP pInit
              val (pLo0, cLo0, fLo0, pHi0, cHi0, fHi0, done0) =
                findBracket (pInit, cInit, fInit, 0)

              val (bestCoeffs, bestFp) =
                if done0 then (cHi0, fHi0)
                else
                  let
                    fun iterate (pLo, fLo, pHi, fHi, pPrev, fPrev, bestC, bestF, it) =
                      if it >= maxIt orelse Real.abs (bestF - smoothing) <= tolS
                         orelse pHi <= pLo * (1.0 + 1.0e~12) then
                        (bestC, bestF)
                      else
                        let
                          val pNew =
                            if it = 0 then Math.sqrt (pLo * pHi)
                            else rationalStep (pLo, fLo - smoothing, pHi, fHi - smoothing,
                                               pPrev, fPrev - smoothing, pLo, pHi)
                          val (cNew, fNew) = evalP pNew
                          val (nextBestC, nextBestF) =
                            if Real.abs (fNew - smoothing) < Real.abs (bestF - smoothing) then (cNew, fNew)
                            else (bestC, bestF)
                        in
                          if fNew > smoothing then
                            iterate (pNew, fNew, pHi, fHi, pLo, fLo, nextBestC, nextBestF, it + 1)
                          else
                            iterate (pLo, fLo, pNew, fNew, pHi, fHi, nextBestC, nextBestF, it + 1)
                        end
                    val (bC0, bF0) =
                      if Real.abs (fLo0 - smoothing) < Real.abs (fHi0 - smoothing) then (cLo0, fLo0)
                      else (cHi0, fHi0)
                  in
                    iterate (pLo0, fLo0, pHi0, fHi0, pLo0, fLo0, bC0, bF0, 0)
                  end
            in
              {knots = finalKnots, coeffs = bestCoeffs, degree = degree,
               lo = domLo, hi = domHi, residualSumSq = bestFp, extrap = effExtrap}
            end
        end
    end

  (* ---- Shape-Constrained 1D B-Spline Fitting via Goldfarb-Idnani Dual Active-Set QP ---- *)

  fun checkConstraintsFeasible (n : int, eqs : (RealVector.vector * real) list,
                                ineqs : (RealVector.vector * real) list) : bool =
    let
      val st = FloatSimplex.create ()
      val vars = Vector.tabulate (n, fn _ => FloatSimplex.freshVar st)
      fun toLin (row : RealVector.vector, rhs : real) : FloatSimplex.lin =
        let
          fun collect (j, acc) =
            if j >= n then acc
            else
              let val v = RealVector.sub (row, j)
              in if Real.== (v, 0.0) then collect (j + 1, acc)
                 else collect (j + 1, (v, Vector.sub (vars, j)) :: acc) end
        in
          (collect (0, []), ~rhs)
        end
      fun addAll ([], _) = true
        | addAll ((row, rhs) :: rest, rel) =
            if FloatSimplex.addConstraint (st, toLin (row, rhs), rel) then addAll (rest, rel)
            else false
    in
      addAll (eqs, FloatSimplex.Eq) andalso addAll (ineqs, FloatSimplex.Ge)
    end
    handle FloatSimplex.BudgetExceeded _ => true
         | Domain => false

  (* Solve min 0.5 * ||u - u0||^2 subject to E u = d, A u >= b using Goldfarb-Idnani dual active-set QP. *)
  fun solveWhitenedQP (n : int, u0 : RealVector.vector,
                       eqRows : (RealVector.vector * real) list,
                       ineqRows : (RealVector.vector * real) list,
                       maxIter : int) : RealVector.vector =
    let
      val nEq = List.length eqRows
      val nIneq = List.length ineqRows
      val allRows = Vector.fromList (eqRows @ ineqRows)
      fun getA idx = #1 (Vector.sub (allRows, idx))
      fun getB idx = #2 (Vector.sub (allRows, idx))
      fun dotV (a : RealVector.vector, b : RealVector.vector) : real =
        let
          fun lp (i, acc) = if i >= n then acc else lp (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
        in lp (0, 0.0) end

      (* Given active index list W (length q <= n), solve equality-constrained projection:
         min 0.5 ||u - u0||^2 s.t. A_W u = b_W, returning (u, lambdas) via KKT or QR. *)
      fun projectActive (active : int list) : (RealVector.vector * RealVector.vector) option =
        let val q = List.length active
        in
          if q = 0 then SOME (u0, RealVector.fromList [])
          else
            let
              (* Normal equations of minimum-norm constraint correction:
                 u = u0 + A_W^T lam, with (A_W A_W^T) lam = b_W - A_W u0. *)
              val aVec = Vector.fromList active
              val gArr = RealArray.array (q * q, 0.0)
              val rArr = RealArray.array (q, 0.0)
              fun fillI i =
                if i >= q then ()
                else
                  let
                    val ai = getA (Vector.sub (aVec, i))
                    val bi = getB (Vector.sub (aVec, i))
                    val () = RealArray.update (rArr, i, bi - dotV (ai, u0))
                    fun fillJ j =
                      if j > i then ()
                      else
                        let val v = dotV (ai, getA (Vector.sub (aVec, j)))
                        in
                          RealArray.update (gArr, i * q + j, v);
                          RealArray.update (gArr, j * q + i, v);
                          fillJ (j + 1)
                        end
                  in
                    fillJ 0;
                    fillI (i + 1)
                  end
              val () = fillI 0
              val gT = Tensor.fromRealVector ([q, q], RealArray.vector gArr)
              val rT = Tensor.fromRealVector ([q], RealArray.vector rArr)
              val cholG = Lapack.cholesky {uplo = Lapack.Lower} gT
              val lam = Tensor.toRealVector (Lapack.choleskySolve {uplo = Lapack.Lower} (cholG, rT))
              val uArr = RealArray.tabulate (n, fn j => RealVector.sub (u0, j))
              fun addLam i =
                if i >= q then ()
                else
                  let
                    val li = RealVector.sub (lam, i)
                    val ai = getA (Vector.sub (aVec, i))
                    fun upd j =
                      if j >= n then ()
                      else (RealArray.update (uArr, j, RealArray.sub (uArr, j) + li * RealVector.sub (ai, j));
                            upd (j + 1))
                  in
                    upd 0;
                    addLam (i + 1)
                  end
              val () = addLam 0
            in
              if RealVector.all Real.isFinite lam then SOME (RealArray.vector uArr, lam) else NONE
            end
            handle TensorError.Error _ => NONE
        end

      (* Compute primal direction z = (I - A_W^T (A_W A_W^T)^-1 A_W) a_p and dual step r = (A_W A_W^T)^-1 A_W a_p. *)
      fun dualDir (active : int list, pIdx : int) : RealVector.vector * RealVector.vector =
        let
          val q = List.length active
          val ap = getA pIdx
        in
          if q = 0 then (ap, RealVector.fromList [])
          else
            let
              val aVec = Vector.fromList active
              val gArr = RealArray.array (q * q, 0.0)
              val rhsArr = RealArray.array (q, 0.0)
              fun fillI i =
                if i >= q then ()
                else
                  let
                    val ai = getA (Vector.sub (aVec, i))
                    val () = RealArray.update (rhsArr, i, dotV (ai, ap))
                    fun fillJ j =
                      if j > i then ()
                      else
                        let val v = dotV (ai, getA (Vector.sub (aVec, j)))
                        in
                          RealArray.update (gArr, i * q + j, v);
                          RealArray.update (gArr, j * q + i, v);
                          fillJ (j + 1)
                        end
                  in
                    fillJ 0;
                    fillI (i + 1)
                  end
              val () = fillI 0
              val {solution, ...} =
                Lapack.lstsq {rcond = SOME 1.0e~13}
                  (Tensor.fromRealVector ([q, q], RealArray.vector gArr),
                   Tensor.fromRealVector ([q], RealArray.vector rhsArr))
              val rVec = Tensor.toRealVector solution
              val zArr = RealArray.tabulate (n, fn j => RealVector.sub (ap, j))
              fun subR i =
                if i >= q then ()
                else
                  let
                    val ri = RealVector.sub (rVec, i)
                    val ai = getA (Vector.sub (aVec, i))
                    fun upd j =
                      if j >= n then ()
                      else (RealArray.update (zArr, j, RealArray.sub (zArr, j) - ri * RealVector.sub (ai, j));
                            upd (j + 1))
                  in
                    upd 0;
                    subR (i + 1)
                  end
              val () = subR 0
            in
              (RealArray.vector zArr, rVec)
            end
        end

      (* Filter linearly dependent equality constraints while building initial active set. *)
      fun buildEqActive ([], curActive) = curActive
        | buildEqActive (idx :: rest, curActive) =
            case projectActive (curActive @ [idx]) of
              SOME _ => buildEqActive (rest, curActive @ [idx])
            | NONE => buildEqActive (rest, curActive)

      val eqIndices = List.tabulate (nEq, fn i => i)
      val initActive = buildEqActive (eqIndices, [])
      val (uInit, lamInit) =
        case projectActive initActive of
          SOME pair => pair
        | NONE => InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveConstrained: inconsistent equality constraints")
      (* Check dropped equality constraints are satisfied at uInit. *)
      val () =
        List.app (fn idx =>
          let val err = Real.abs (dotV (getA idx, uInit) - getB idx)
          in
            if err > 1.0e~8 * Real.max (1.0, Real.abs (getB idx)) then
              InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveConstrained: infeasible equality constraints")
            else ()
          end) eqIndices

      fun removeNth (xs, k) =
        let
          fun lp (_, []) = []
            | lp (i, y :: ys) = if i = k then ys else y :: lp (i + 1, ys)
        in lp (0, xs) end

      (* Main Goldfarb-Idnani dual active-set loop. *)
      fun giOuter (u : RealVector.vector, active : int list, lam : RealVector.vector, iter : int)
          : RealVector.vector =
        if iter >= maxIter then
          InterpError.fail (InterpError.ConvergenceFailure, "BSplineFit.fitCurveConstrained: QP active-set did not converge")
        else
          let
            (* Find most violated inequality constraint. *)
            fun findViol (i, bestIdx, bestViol) =
              if i >= nIneq then (bestIdx, bestViol)
              else
                let
                  val gIdx = nEq + i
                  val viol = getB gIdx - dotV (getA gIdx, u)
                in
                  if viol > bestViol then findViol (i + 1, gIdx, viol)
                  else findViol (i + 1, bestIdx, bestViol)
                end
            val (pIdx, maxViol) = findViol (0, ~1, 1.0e~10)
          in
            if pIdx < 0 then u
            else
              let
                fun giInner (curU, curActive, curLam, lamP, innerIt) =
                  if innerIt >= maxIter then
                    InterpError.fail (InterpError.ConvergenceFailure, "BSplineFit.fitCurveConstrained: QP inner step limit")
                  else
                    let
                      val (z, r) = dualDir (curActive, pIdx)
                      val zNorm2 = dotV (z, z)
                      val q = List.length curActive
                      (* Partial step t1: max step keeping all active inequality multipliers >= 0. *)
                      val activeVec = Vector.fromList curActive
                      fun findT1 (i, bestT, bestK) =
                        if i >= q then (bestT, bestK)
                        else if Vector.sub (activeVec, i) < nEq then findT1 (i + 1, bestT, bestK)
                        else
                          let val ri = RealVector.sub (r, i)
                          in
                            if ri > 1.0e~12 then
                              let val cand = RealVector.sub (curLam, i) / ri
                              in if cand < bestT then findT1 (i + 1, cand, i) else findT1 (i + 1, bestT, bestK) end
                            else findT1 (i + 1, bestT, bestK)
                          end
                      val (t1, dropPos) = findT1 (0, Real.posInf, ~1)
                      val residualP = getB pIdx - dotV (getA pIdx, curU)
                      val t2 = if zNorm2 > 1.0e~24 then residualP / zNorm2 else Real.posInf
                      val t = Real.min (t1, t2)
                    in
                      if not (Real.isFinite t) then
                        InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveConstrained: infeasible shape constraints")
                      else if not (Real.isFinite t2) then
                        (* Pure dual step: drop blocking inequality constraint. *)
                        let
                          val nextActive = removeNth (curActive, dropPos)
                          val nextLam =
                            RealVector.tabulate (q - 1, fn i =>
                              let val orig = if i < dropPos then i else i + 1
                              in RealVector.sub (curLam, orig) - t1 * RealVector.sub (r, orig) end)
                        in
                          giInner (curU, nextActive, nextLam, lamP + t1, innerIt + 1)
                        end
                      else
                        let
                          val nextU = RealVector.tabulate (n, fn j => RealVector.sub (curU, j) + t * RealVector.sub (z, j))
                        in
                          if t2 <= t1 then
                            (* Full step: add pIdx to active set and re-project cleanly to eliminate drift. *)
                            let
                              val newActive = curActive @ [pIdx]
                              val newLamFallback =
                                RealVector.tabulate (q + 1, fn i =>
                                  if i < q then RealVector.sub (curLam, i) - t * RealVector.sub (r, i)
                                  else lamP + t)
                            in
                              case projectActive newActive of
                                SOME (uProj, lamProj) => giOuter (uProj, newActive, lamProj, iter + 1)
                              | NONE => giOuter (nextU, newActive, newLamFallback, iter + 1)
                            end
                          else
                            (* Partial step: drop blocking inequality constraint and continue. *)
                            let
                              val nextActive = removeNth (curActive, dropPos)
                              val nextLam =
                                RealVector.tabulate (q - 1, fn i =>
                                  let val orig = if i < dropPos then i else i + 1
                                  in RealVector.sub (curLam, orig) - t * RealVector.sub (r, orig) end)
                            in
                              giInner (nextU, nextActive, nextLam, lamP + t, innerIt + 1)
                            end
                        end
                    end
              in
                giInner (u, active, lam, 0.0, 0)
              end
          end
    in
      giOuter (uInit, initActive, lamInit, 0)
    end

  fun fitCurveConstrained {xs : RealVector.vector, ys : RealVector.vector,
                           weights : RealVector.vector option, interiorKnots : RealVector.vector,
                           degree : int, lo : real option, hi : real option,
                           constraints : shape_constraint list,
                           extrap : Spline.extrap_mode option, limits : InterpLimits.t option} : curve =
    if List.null constraints then
      fitCurveLS {
        xs = xs, ys = ys, weights = weights, interiorKnots = interiorKnots,
        degree = degree, lo = lo, hi = hi, extrap = extrap, limits = limits
      }
    else
      let
        val lim = resolveLimits limits
        val m = RealVector.length xs
        val () =
          if m < 1 then
            InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitCurveConstrained: empty data")
          else if RealVector.length ys <> m then
            InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitCurveConstrained: xs and ys length mismatch")
          else if m > #maxNodes lim then
            InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitCurveConstrained: data size exceeds maxNodes")
          else ()
        val () = checkFiniteVec ("BSplineFit.fitCurveConstrained", "xs", xs)
        val () = checkFiniteVec ("BSplineFit.fitCurveConstrained", "ys", ys)
        val ws = validateWeights ("BSplineFit.fitCurveConstrained", m, weights)
        val (xMin, xMax) = minMaxVec xs
        val domLo = Option.getOpt (lo, xMin)
        val domHi = Option.getOpt (hi, xMax)
        val knots = buildClampedKnots ("BSplineFit.fitCurveConstrained", interiorKnots, degree, domLo, domHi, lim)
        val n = RealVector.length knots - degree - 1
        val () =
          if IntInf.> (IntInf.* (IntInf.fromInt n, IntInf.fromInt n), #maxCells lim) then
            InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitCurveConstrained: Gram matrix exceeds maxCells")
          else ()

        (* Assemble normal matrix H = B^T W^2 B and gradient g = B^T W^2 y. *)
        val basisFn = Spline.bsplineBasis {knots = knots, degree = degree, extrap = Spline.ExtrapClamp}
        val hArr = RealArray.array (n * n, 0.0)
        val gArr = RealArray.array (n, 0.0)
        fun accumData i =
          if i >= m then ()
          else
            let
              val wi = RealVector.sub (ws, i)
              val w2 = wi * wi
              val yi = RealVector.sub (ys, i)
              val row = basisFn (Real.max (domLo, Real.min (domHi, RealVector.sub (xs, i))))
              fun outer r =
                if r >= n then ()
                else
                  let val br = RealVector.sub (row, r)
                  in
                    if Real.== (br, 0.0) then outer (r + 1)
                    else
                      let
                        val () = RealArray.update (gArr, r, RealArray.sub (gArr, r) + w2 * br * yi)
                        fun inner c =
                          if c >= n then ()
                          else
                            let val bc = RealVector.sub (row, c)
                            in
                              if Real.== (bc, 0.0) then inner (c + 1)
                              else
                                (RealArray.update (hArr, r * n + c, RealArray.sub (hArr, r * n + c) + w2 * br * bc);
                                 inner (c + 1))
                            end
                      in
                        inner 0;
                        outer (r + 1)
                      end
                  end
            in
              outer 0;
              accumData (i + 1)
            end
        val () = accumData 0

        (* Ensure SPD via tiny ridge only if needed. *)
        fun trace (i, acc) = if i >= n then acc else trace (i + 1, acc + RealArray.sub (hArr, i * n + i))
        val trH = trace (0, 0.0)
        val baseRidge = if trH > 0.0 then 1.0e~13 * trH / Real.fromInt n else 1.0e~12
        fun cholWithRidge reg =
          let
            val hReg = RealVector.tabulate (n * n, fn idx =>
              if idx div n = idx mod n then RealArray.sub (hArr, idx) + reg
              else RealArray.sub (hArr, idx))
          in
            SOME (Lapack.cholesky {uplo = Lapack.Lower} (Tensor.fromRealVector ([n, n], hReg)))
          end
          handle TensorError.Error _ => NONE
        val lMat =
          case cholWithRidge 0.0 of
            SOME l => l
          | NONE =>
              (case cholWithRidge baseRidge of
                 SOME l => l
               | NONE =>
                   (case cholWithRidge (1.0e~8 * Real.max (1.0, trH)) of
                      SOME l => l
                    | NONE => InterpError.fail (InterpError.SingularSystem, "BSplineFit.fitCurveConstrained: singular Hessian")))

        (* Collect linear equalities and inequalities in c-space. *)
        val bdFn = Spline.bsplineBasisAndDerivs {knots = knots, degree = degree, maxDeriv = 1, extrap = Spline.ExtrapClamp}
        fun unitRow j = RealVector.tabulate (n, fn k => if k = j then 1.0 else 0.0)
        fun negUnitRow j = RealVector.tabulate (n, fn k => if k = j then ~1.0 else 0.0)
        fun diffRow (j, sgn) = RealVector.tabulate (n, fn k =>
          if k = j + 1 then sgn else if k = j then ~sgn else 0.0)
        fun secondDiffRow (j, sgn) =
          let
            val h1 = RealVector.sub (knots, j + degree + 1) - RealVector.sub (knots, j + 1)
            val h2 = RealVector.sub (knots, j + degree + 2) - RealVector.sub (knots, j + 2)
            val inv1 = 1.0 / h1
            val inv2 = 1.0 / h2
          in
            RealVector.tabulate (n, fn k =>
              if k = j then sgn * inv1
              else if k = j + 1 then ~sgn * (inv1 + inv2)
              else if k = j + 2 then sgn * inv2
              else 0.0)
          end

        val eqsRef = ref ([] : (RealVector.vector * real) list)
        val ineqsRef = ref ([] : (RealVector.vector * real) list)
        fun addConstraint c =
          case c of
            NonNegative =>
              ineqsRef := !ineqsRef @ List.tabulate (n, fn j => (unitRow j, 0.0))
          | MonotoneIncreasing =>
              ineqsRef := !ineqsRef @ List.tabulate (Int.max (0, n - 1), fn j => (diffRow (j, 1.0), 0.0))
          | MonotoneDecreasing =>
              ineqsRef := !ineqsRef @ List.tabulate (Int.max (0, n - 1), fn j => (diffRow (j, ~1.0), 0.0))
          | Convex =>
              if degree < 2 then
                InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveConstrained: Convex requires degree >= 2")
              else
                ineqsRef := !ineqsRef @ List.tabulate (Int.max (0, n - 2), fn j => (secondDiffRow (j, 1.0), 0.0))
          | Concave =>
              if degree < 2 then
                InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveConstrained: Concave requires degree >= 2")
              else
                ineqsRef := !ineqsRef @ List.tabulate (Int.max (0, n - 2), fn j => (secondDiffRow (j, ~1.0), 0.0))
          | ClampLeft {value, deriv} =>
              let
                val () =
                  if not (Real.isFinite value) then
                    InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitCurveConstrained: non-finite ClampLeft value")
                  else ()
                val tbl = bdFn domLo
                val () = eqsRef := !eqsRef @ [(Vector.sub (tbl, 0), value)]
              in
                case deriv of
                  NONE => ()
                | SOME dv =>
                    if not (Real.isFinite dv) then
                      InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitCurveConstrained: non-finite ClampLeft deriv")
                    else eqsRef := !eqsRef @ [(Vector.sub (tbl, 1), dv)]
              end
          | ClampRight {value, deriv} =>
              let
                val () =
                  if not (Real.isFinite value) then
                    InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitCurveConstrained: non-finite ClampRight value")
                  else ()
                val tbl = bdFn domHi
                val () = eqsRef := !eqsRef @ [(Vector.sub (tbl, 0), value)]
              in
                case deriv of
                  NONE => ()
                | SOME dv =>
                    if not (Real.isFinite dv) then
                      InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitCurveConstrained: non-finite ClampRight deriv")
                    else eqsRef := !eqsRef @ [(Vector.sub (tbl, 1), dv)]
              end
          | Bounds {lower, upper} =>
              (case lower of
                 NONE => ()
               | SOME lb =>
                   if not (Real.isFinite lb) then
                     InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitCurveConstrained: non-finite lower bound")
                   else ineqsRef := !ineqsRef @ List.tabulate (n, fn j => (unitRow j, lb));
               case upper of
                 NONE => ()
               | SOME ub =>
                   if not (Real.isFinite ub) then
                     InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitCurveConstrained: non-finite upper bound")
                   else ineqsRef := !ineqsRef @ List.tabulate (n, fn j => (negUnitRow j, ~ub)))

        val () = List.app addConstraint constraints
        val eqList = !eqsRef
        val ineqList = !ineqsRef
        val () =
          if checkConstraintsFeasible (n, eqList, ineqList) then ()
          else InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitCurveConstrained: infeasible shape constraints")

        (* Whiten to u = L^T c: L u0 = g, and each constraint row a^T c -> (L^-1 a)^T u. *)
        fun solveLower (v : RealVector.vector) : RealVector.vector =
          Tensor.toRealVector (Lapack.solveTriangular
            {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false}
            (lMat, Tensor.fromRealVector ([n], v)))
        val u0 = solveLower (RealArray.vector gArr)
        val eqWhite = List.map (fn (a, b) => (solveLower a, b)) eqList
        val ineqWhite = List.map (fn (a, b) => (solveLower a, b)) ineqList
        val uOpt = solveWhitenedQP (n, u0, eqWhite, ineqWhite, #maxIter lim)
        val cOpt = Tensor.toRealVector (Lapack.solveTriangular
          {uplo = Lapack.Lower, trans = Blas.Trans, unitDiag = false}
          (lMat, Tensor.fromRealVector ([n], uOpt)))
        val fp = weightedResidual1d (knots, cOpt, degree, xs, ys, ws)
        val effExtrap = Option.getOpt (extrap, Spline.ExtrapLinear)
      in
        {knots = knots, coeffs = cOpt, degree = degree, lo = domLo, hi = domHi,
         residualSumSq = fp, extrap = effExtrap}
      end

  (* ---- 1D Curve Inspection, Eval, Derivatives, Integration ---- *)

  fun curveKnots (c : curve) = #knots c
  fun curveCoeffs (c : curve) = #coeffs c
  fun curveDegree (c : curve) = #degree c
  fun curveDomain (c : curve) = (#lo c, #hi c)
  fun curveResidual (c : curve) = #residualSumSq c

  fun evalCurve (c : curve, x : real) : real =
    if not (Real.isFinite x) then
      InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.evalCurve: non-finite x")
    else
      evalCurveRaw (#knots c, #coeffs c, #degree c, #extrap c, x)

  fun evalCurveBatch (c : curve, xs : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape xs
      val flat = Tensor.toRealVector xs
      val out = RealVector.tabulate (RealVector.length flat, fn i => evalCurve (c, RealVector.sub (flat, i)))
    in
      Tensor.fromRealVector (shp, out)
    end

  fun derivCurveAll (c : curve, maxOrder : int, x : real) : RealVector.vector =
    let
      val () =
        if maxOrder < 0 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.derivCurveAll: maxOrder must be non-negative")
        else if not (Real.isFinite x) then
          InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.derivCurveAll: non-finite x")
        else ()
      val tbl = Spline.bsplineBasisAndDerivs
        {knots = #knots c, degree = #degree c, maxDeriv = maxOrder, extrap = #extrap c} x
      val coeffs = #coeffs c
      val n = RealVector.length coeffs
    in
      RealVector.tabulate (maxOrder + 1, fn d =>
        let
          val row = Vector.sub (tbl, d)
          fun dot (j, acc) = if j >= n then acc else dot (j + 1, acc + RealVector.sub (coeffs, j) * RealVector.sub (row, j))
        in dot (0, 0.0) end)
    end

  fun derivCurve (c : curve, order : int, x : real) : real =
    let
      val v = derivCurveAll (c, order, x)
    in
      RealVector.sub (v, order)
    end

  (* Exact de Boor integral weight vector for clamped knots on [a, b] honoring extrap mode. *)
  fun bsplineIntWeights (knots : RealVector.vector, deg : int, extrap : Spline.extrap_mode,
                         a0 : real, b0 : real) : RealVector.vector =
    let
      val m = RealVector.length knots
      val n = m - deg - 1
      val lo = RealVector.sub (knots, deg)
      val hi = RealVector.sub (knots, m - deg - 1)
    in
      if Real.== (a0, b0) then RealVector.tabulate (n, fn _ => 0.0)
      else
        let
          val (sgn, a, b) = if a0 < b0 then (1.0, a0, b0) else (~1.0, b0, a0)
          val wArr = RealArray.array (n, 0.0)
          val invKp1 = 1.0 / Real.fromInt (deg + 1)
          fun addInDomain (u, v) =
            let
              val extKnots = RealVector.tabulate (m + 2, fn i =>
                if i = 0 then RealVector.sub (knots, 0)
                else if i = m + 1 then RealVector.sub (knots, m - 1)
                else RealVector.sub (knots, i - 1))
              val bKp1 = Spline.bsplineBasis {knots = extKnots, degree = deg + 1, extrap = Spline.ExtrapClamp}
              val bU = bKp1 u
              val bV = bKp1 v
              fun sweep (j, sufU, sufV) =
                if j < 0 then ()
                else
                  let
                    val sU = sufU + RealVector.sub (bU, j + 1)
                    val sV = sufV + RealVector.sub (bV, j + 1)
                    val spanJ = RealVector.sub (knots, j + deg + 1) - RealVector.sub (knots, j)
                  in
                    RealArray.update (wArr, j, RealArray.sub (wArr, j) + spanJ * invKp1 * (sV - sU));
                    sweep (j - 1, sU, sV)
                  end
            in
              sweep (n - 1, 0.0, 0.0)
            end
          fun addOutside (xb, u, v) =
            case extrap of
              Spline.ExtrapZero => ()
            | Spline.ExtrapClamp =>
                let
                  val row = Spline.bsplineBasis {knots = knots, degree = deg, extrap = Spline.ExtrapClamp} xb
                  val dt = v - u
                  fun upd j = if j >= n then () else
                    (RealArray.update (wArr, j, RealArray.sub (wArr, j) + dt * RealVector.sub (row, j)); upd (j + 1))
                in upd 0 end
            | Spline.ExtrapLinear =>
                let
                  val tbl = Spline.bsplineBasisAndDerivs {knots = knots, degree = deg, maxDeriv = 1, extrap = Spline.ExtrapClamp} xb
                  val r0 = Vector.sub (tbl, 0)
                  val r1 = Vector.sub (tbl, 1)
                  val dt = v - u
                  val d2 = 0.5 * ((v - xb) * (v - xb) - (u - xb) * (u - xb))
                  fun upd j = if j >= n then () else
                    (RealArray.update (wArr, j, RealArray.sub (wArr, j) + dt * RealVector.sub (r0, j) + d2 * RealVector.sub (r1, j));
                     upd (j + 1))
                in upd 0 end
            | Spline.ExtrapPeriodic =>
                let
                  val span = hi - lo
                  val kU = Real.realFloor ((u - lo) / span)
                  val kV = Real.realFloor ((v - lo) / span)
                  val uW = u - kU * span
                  val vW = v - kV * span
                  val full = kV - kU
                in
                  if full >= 1.0 then
                    let
                      val fullW = bsplineIntWeights (knots, deg, Spline.ExtrapClamp, lo, hi)
                      fun upd j = if j >= n then () else
                        (RealArray.update (wArr, j, RealArray.sub (wArr, j) + full * RealVector.sub (fullW, j));
                         upd (j + 1))
                    in upd 0 end
                  else ();
                  if vW > lo then addInDomain (lo, vW) else ();
                  if uW > lo then
                    let
                      val subW = bsplineIntWeights (knots, deg, Spline.ExtrapClamp, lo, uW)
                      fun upd j = if j >= n then () else
                        (RealArray.update (wArr, j, RealArray.sub (wArr, j) - RealVector.sub (subW, j));
                         upd (j + 1))
                    in upd 0 end
                  else ()
                end
          val () =
            if extrap = Spline.ExtrapPeriodic andalso (a < lo orelse b > hi) then
              addOutside (lo, a, b)
            else if b <= lo then addOutside (lo, a, b)
            else if a >= hi then addOutside (hi, a, b)
            else
              (if a < lo then addOutside (lo, a, lo) else ();
               let val u = Real.max (a, lo) val v = Real.min (b, hi)
               in if v > u then addInDomain (u, v) else () end;
               if b > hi then addOutside (hi, hi, b) else ())
        in
          RealVector.tabulate (n, fn j => sgn * RealArray.sub (wArr, j))
        end
    end

  fun integrateCurve (c : curve, a : real, b : real) : real =
    let
      val () =
        if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.integrateCurve: non-finite integration bounds")
        else ()
      val w = bsplineIntWeights (#knots c, #degree c, #extrap c, a, b)
      val coeffs = #coeffs c
      val n = RealVector.length coeffs
      fun dot (j, acc) = if j >= n then acc else dot (j + 1, acc + RealVector.sub (coeffs, j) * RealVector.sub (w, j))
    in
      dot (0, 0.0)
    end

  (* ---- 2D Tensor-Product B-Spline Surfaces ---- *)

  fun surfaceFromKnotsCoeffs {knotsX : RealVector.vector, knotsY : RealVector.vector,
                              coeffs : Tensor.f64, degreeX : int, degreeY : int,
                              extrap : Spline.extrap_mode} : surface =
    let
      val () =
        if degreeX < 0 orelse degreeY < 0 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.surfaceFromKnotsCoeffs: degrees must be non-negative")
        else ()
      val () = checkFiniteVec ("BSplineFit.surfaceFromKnotsCoeffs", "knotsX", knotsX)
      val () = checkFiniteVec ("BSplineFit.surfaceFromKnotsCoeffs", "knotsY", knotsY)
      val mx = RealVector.length knotsX
      val my = RealVector.length knotsY
      val nx = mx - degreeX - 1
      val ny = my - degreeY - 1
      val () =
        if mx < 2 * degreeX + 2 orelse my < 2 * degreeY + 2 then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.surfaceFromKnotsCoeffs: knot vector too short")
        else if Tensor.shape coeffs <> [nx, ny] then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.surfaceFromKnotsCoeffs: coeffs shape mismatch")
        else if RealVector.all Real.isFinite (Tensor.toRealVector coeffs) then ()
        else InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.surfaceFromKnotsCoeffs: non-finite coeffs")
      fun chkNonDec (v, mLen) =
        let fun lp i = if i >= mLen then () else
              if RealVector.sub (v, i) < RealVector.sub (v, i - 1) then
                InterpError.fail (InterpError.UnsortedNodes, "BSplineFit.surfaceFromKnotsCoeffs: knots must be non-decreasing")
              else lp (i + 1)
        in lp 1 end
      val () = chkNonDec (knotsX, mx)
      val () = chkNonDec (knotsY, my)
      val xLo = RealVector.sub (knotsX, degreeX)
      val xHi = RealVector.sub (knotsX, mx - degreeX - 1)
      val yLo = RealVector.sub (knotsY, degreeY)
      val yHi = RealVector.sub (knotsY, my - degreeY - 1)
      val () =
        if xLo >= xHi orelse yLo >= yHi then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.surfaceFromKnotsCoeffs: degenerate knot domain")
        else ()
    in
      {knotsX = knotsX, knotsY = knotsY, coeffs = Tensor.contiguous coeffs,
       degreeX = degreeX, degreeY = degreeY, xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi,
       residualSumSq = 0.0, extrap = extrap}
    end

  fun weightedResidual2d (knotsX, knotsY, degX, degY, coeffsFlat, nx, ny,
                          xs, ys, zs, ws, xLo, xHi, yLo, yHi) : real =
    let
      val bxFn = Spline.bsplineBasis {knots = knotsX, degree = degX, extrap = Spline.ExtrapClamp}
      val byFn = Spline.bsplineBasis {knots = knotsY, degree = degY, extrap = Spline.ExtrapClamp}
      val m = RealVector.length xs
      fun loop (k, acc) =
        if k >= m then acc
        else
          let
            val bx = bxFn (Real.max (xLo, Real.min (xHi, RealVector.sub (xs, k))))
            val by = byFn (Real.max (yLo, Real.min (yHi, RealVector.sub (ys, k))))
            fun sumI (i, sI) =
              if i >= nx then sI
              else
                let val bxi = RealVector.sub (bx, i)
                in
                  if Real.== (bxi, 0.0) then sumI (i + 1, sI)
                  else
                    let
                      fun sumJ (j, sJ) =
                        if j >= ny then sJ
                        else sumJ (j + 1, sJ + RealVector.sub (coeffsFlat, i * ny + j) * RealVector.sub (by, j))
                    in
                      sumI (i + 1, sI + bxi * sumJ (0, 0.0))
                    end
                end
            val r = RealVector.sub (ws, k) * (RealVector.sub (zs, k) - sumI (0, 0.0))
          in
            loop (k + 1, acc + r * r)
          end
    in
      loop (0, 0.0)
    end

  fun fitSurfaceLS {xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector,
                    weights : RealVector.vector option,
                    interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector,
                    degreeX : int, degreeY : int,
                    xRange : (real * real) option, yRange : (real * real) option,
                    extrap : Spline.extrap_mode option, limits : InterpLimits.t option} : surface =
    let
      val lim = resolveLimits limits
      val m = RealVector.length xs
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitSurfaceLS: empty data")
        else if RealVector.length ys <> m orelse RealVector.length zs <> m then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitSurfaceLS: xs, ys, zs length mismatch")
        else if m > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitSurfaceLS: data count exceeds maxNodes")
        else ()
      val () = checkFiniteVec ("BSplineFit.fitSurfaceLS", "xs", xs)
      val () = checkFiniteVec ("BSplineFit.fitSurfaceLS", "ys", ys)
      val () = checkFiniteVec ("BSplineFit.fitSurfaceLS", "zs", zs)
      val ws = validateWeights ("BSplineFit.fitSurfaceLS", m, weights)
      val (xMin, xMax) = minMaxVec xs
      val (yMin, yMax) = minMaxVec ys
      val (xLo, xHi) = Option.getOpt (xRange, (xMin, xMax))
      val (yLo, yHi) = Option.getOpt (yRange, (yMin, yMax))
      val knotsX = buildClampedKnots ("BSplineFit.fitSurfaceLS", interiorKnotsX, degreeX, xLo, xHi, lim)
      val knotsY = buildClampedKnots ("BSplineFit.fitSurfaceLS", interiorKnotsY, degreeY, yLo, yHi, lim)
      val nx = RealVector.length knotsX - degreeX - 1
      val ny = RealVector.length knotsY - degreeY - 1
      val nParams = nx * ny
      val matCells = IntInf.* (IntInf.fromInt m, IntInf.fromInt nParams)
      val () =
        if IntInf.> (matCells, #maxCells lim) then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitSurfaceLS: design matrix exceeds maxCells")
        else ()
      val bxFn = Spline.bsplineBasis {knots = knotsX, degree = degreeX, extrap = Spline.ExtrapClamp}
      val byFn = Spline.bsplineBasis {knots = knotsY, degree = degreeY, extrap = Spline.ExtrapClamp}
      val aArr = RealArray.array (m * nParams, 0.0)
      val bArr = RealArray.array (m, 0.0)
      fun fillRow k =
        if k >= m then ()
        else
          let
            val wk = RealVector.sub (ws, k)
            val bx = bxFn (Real.max (xLo, Real.min (xHi, RealVector.sub (xs, k))))
            val by = byFn (Real.max (yLo, Real.min (yHi, RealVector.sub (ys, k))))
            fun loopI i =
              if i >= nx then ()
              else
                let val wbxi = wk * RealVector.sub (bx, i)
                in
                  if Real.== (wbxi, 0.0) then loopI (i + 1)
                  else
                    let
                      fun loopJ j =
                        if j >= ny then ()
                        else
                          (RealArray.update (aArr, k * nParams + (i * ny + j), wbxi * RealVector.sub (by, j));
                           loopJ (j + 1))
                    in loopJ 0; loopI (i + 1) end
                end
          in
            loopI 0;
            RealArray.update (bArr, k, wk * RealVector.sub (zs, k));
            fillRow (k + 1)
          end
      val () = fillRow 0
      val {solution, ...} =
        Lapack.lstsq {rcond = SOME 1.0e~12}
          (Tensor.fromRealVector ([m, nParams], RealArray.vector aArr),
           Tensor.fromRealVector ([m], RealArray.vector bArr))
        handle TensorError.Error _ =>
                 InterpError.fail (InterpError.SingularSystem, "BSplineFit.fitSurfaceLS: least-squares solve failed")
      val cFlat = Tensor.toRealVector solution
      val fp = weightedResidual2d (knotsX, knotsY, degreeX, degreeY, cFlat, nx, ny, xs, ys, zs, ws, xLo, xHi, yLo, yHi)
      val effExtrap = Option.getOpt (extrap, Spline.ExtrapLinear)
    in
      {knotsX = knotsX, knotsY = knotsY, coeffs = Tensor.fromRealVector ([nx, ny], cFlat),
       degreeX = degreeX, degreeY = degreeY, xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi,
       residualSumSq = fp, extrap = effExtrap}
    end

  fun fitSurfaceGridLS {xGrid : RealVector.vector, yGrid : RealVector.vector, zGrid : Tensor.f64,
                        weightsX : RealVector.vector option, weightsY : RealVector.vector option,
                        interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector,
                        degreeX : int, degreeY : int,
                        extrap : Spline.extrap_mode option, limits : InterpLimits.t option} : surface =
    let
      val lim = resolveLimits limits
      val mx = RealVector.length xGrid
      val my = RealVector.length yGrid
      val () =
        if mx < 1 orelse my < 1 then
          InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitSurfaceGridLS: empty grid")
        else if Tensor.shape zGrid <> [mx, my] then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitSurfaceGridLS: zGrid shape mismatch")
        else if IntInf.> (IntInf.* (IntInf.fromInt mx, IntInf.fromInt my), #maxCells lim) then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitSurfaceGridLS: grid exceeds maxCells")
        else ()
      val () = checkFiniteVec ("BSplineFit.fitSurfaceGridLS", "xGrid", xGrid)
      val () = checkFiniteVec ("BSplineFit.fitSurfaceGridLS", "yGrid", yGrid)
      val zFlat = Tensor.toRealVector zGrid
      val () = checkFiniteVec ("BSplineFit.fitSurfaceGridLS", "zGrid", zFlat)
      val wx = validateWeights ("BSplineFit.fitSurfaceGridLS", mx, weightsX)
      val wy = validateWeights ("BSplineFit.fitSurfaceGridLS", my, weightsY)
      val (xLo, xHi) = minMaxVec xGrid
      val (yLo, yHi) = minMaxVec yGrid
      val knotsX = buildClampedKnots ("BSplineFit.fitSurfaceGridLS", interiorKnotsX, degreeX, xLo, xHi, lim)
      val knotsY = buildClampedKnots ("BSplineFit.fitSurfaceGridLS", interiorKnotsY, degreeY, yLo, yHi, lim)
      val nx = RealVector.length knotsX - degreeX - 1
      val ny = RealVector.length knotsY - degreeY - 1
      val () =
        if mx < nx orelse my < ny then
          InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitSurfaceGridLS: insufficient grid points for knots")
        else ()
      (* Separable weighted LS: first along X for each column j, then along Y for each row i. *)
      val bxFn = Spline.bsplineBasis {knots = knotsX, degree = degreeX, extrap = Spline.ExtrapClamp}
      val byFn = Spline.bsplineBasis {knots = knotsY, degree = degreeY, extrap = Spline.ExtrapClamp}
      val bxRows = Vector.tabulate (mx, fn i =>
        let val wi = RealVector.sub (wx, i)
            val (sc, sl) = extractBandSlice (bxFn (RealVector.sub (xGrid, i)), degreeX + 1)
        in (sc, RealVector.map (fn v => wi * v) sl) end)
      val byRows = Vector.tabulate (my, fn j =>
        let val wj = RealVector.sub (wy, j)
            val (sc, sl) = extractBandSlice (byFn (RealVector.sub (yGrid, j)), degreeY + 1)
        in (sc, RealVector.map (fn v => wj * v) sl) end)
      val midArr = RealArray.array (nx * my, 0.0)
      fun fitCols j =
        if j >= my then ()
        else
          let
            val rows = List.tabulate (mx, fn i =>
              let val (sc, sl) = Vector.sub (bxRows, i)
              in (sc, sl, RealVector.sub (wx, i) * RealVector.sub (zFlat, i * my + j)) end)
            val colSol = solveBandedLS (nx, degreeX + 1, rows)
            fun cp i = if i >= nx then () else (RealArray.update (midArr, i * my + j, RealVector.sub (colSol, i)); cp (i + 1))
          in cp 0; fitCols (j + 1) end
      val () = fitCols 0

      val cArr = RealArray.array (nx * ny, 0.0)
      fun fitRows i =
        if i >= nx then ()
        else
          let
            val rows = List.tabulate (my, fn j =>
              let val (sc, sl) = Vector.sub (byRows, j)
              in (sc, sl, RealVector.sub (wy, j) * RealArray.sub (midArr, i * my + j)) end)
            val rowSol = solveBandedLS (ny, degreeY + 1, rows)
            fun cp j = if j >= ny then () else (RealArray.update (cArr, i * ny + j, RealVector.sub (rowSol, j)); cp (j + 1))
          in cp 0; fitRows (i + 1) end
      val () = fitRows 0
      val cFlat = RealArray.vector cArr

      (* Compute exact weighted grid residual. *)
      val bxFull = Vector.tabulate (mx, fn i => bxFn (RealVector.sub (xGrid, i)))
      val byFull = Vector.tabulate (my, fn j => byFn (RealVector.sub (yGrid, j)))
      fun calcFp (i, accI) =
        if i >= mx then accI
        else
          let
            val bx = Vector.sub (bxFull, i)
            val wxi = RealVector.sub (wx, i)
            fun loopJ (j, accJ) =
              if j >= my then accJ
              else
                let
                  val by = Vector.sub (byFull, j)
                  fun sI (a, s) =
                    if a >= nx then s
                    else
                      let val bxa = RealVector.sub (bx, a)
                      in if Real.== (bxa, 0.0) then sI (a + 1, s)
                         else
                           let fun sJ (b, sb) = if b >= ny then sb else sJ (b + 1, sb + RealVector.sub (cFlat, a * ny + b) * RealVector.sub (by, b))
                           in sI (a + 1, s + bxa * sJ (0, 0.0)) end
                      end
                  val r = wxi * RealVector.sub (wy, j) * (RealVector.sub (zFlat, i * my + j) - sI (0, 0.0))
                in loopJ (j + 1, accJ + r * r) end
          in
            calcFp (i + 1, loopJ (0, accI))
          end
      val fp = calcFp (0, 0.0)
      val effExtrap = Option.getOpt (extrap, Spline.ExtrapLinear)
    in
      {knotsX = knotsX, knotsY = knotsY, coeffs = Tensor.fromRealVector ([nx, ny], cFlat),
       degreeX = degreeX, degreeY = degreeY, xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi,
       residualSumSq = fp, extrap = effExtrap}
    end

  (* ---- Dierckx FITPACK Automatic-Knot Smoothing 2D B-Spline Surface (`e02dd`) ---- *)

  fun fitSurfaceSmooth {xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector,
                        weights : RealVector.vector option,
                        degreeX : int, degreeY : int, smoothing : real,
                        xRange : (real * real) option, yRange : (real * real) option,
                        maxInteriorKnotsX : int option, maxInteriorKnotsY : int option,
                        extrap : Spline.extrap_mode option, limits : InterpLimits.t option} : surface =
    let
      val lim = resolveLimits limits
      val m = RealVector.length xs
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "BSplineFit.fitSurfaceSmooth: empty data")
        else if RealVector.length ys <> m orelse RealVector.length zs <> m then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.fitSurfaceSmooth: xs, ys, zs length mismatch")
        else if m > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitSurfaceSmooth: data count exceeds maxNodes")
        else if degreeX < 1 orelse degreeY < 1 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitSurfaceSmooth: degrees must be >= 1")
        else if degreeX > #maxDegree lim orelse degreeY > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitSurfaceSmooth: degree exceeds maxDegree")
        else if not (Real.isFinite smoothing) then
          InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.fitSurfaceSmooth: non-finite smoothing")
        else if smoothing < 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitSurfaceSmooth: smoothing must be non-negative")
        else ()
      val () = checkFiniteVec ("BSplineFit.fitSurfaceSmooth", "xs", xs)
      val () = checkFiniteVec ("BSplineFit.fitSurfaceSmooth", "ys", ys)
      val () = checkFiniteVec ("BSplineFit.fitSurfaceSmooth", "zs", zs)
      val ws = validateWeights ("BSplineFit.fitSurfaceSmooth", m, weights)
      val (xMin, xMax) = minMaxVec xs
      val (yMin, yMax) = minMaxVec ys
      val (xLo, xHi) = Option.getOpt (xRange, (xMin, xMax))
      val (yLo, yHi) = Option.getOpt (yRange, (yMin, yMax))
      val () =
        if xLo >= xHi orelse yLo >= yHi then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.fitSurfaceSmooth: require finite non-degenerate ranges")
        else ()
      val effExtrap = Option.getOpt (extrap, Spline.ExtrapLinear)
      val maxIntX = Int.min (Int.max (0, #maxKnots lim - 2 * (degreeX + 1)), Option.getOpt (maxInteriorKnotsX, 16))
      val maxIntY = Int.min (Int.max (0, #maxKnots lim - 2 * (degreeY + 1)), Option.getOpt (maxInteriorKnotsY, 16))

      fun solve2dWithKnots (intX : RealVector.vector, intY : RealVector.vector, pOpt : real option)
          : RealVector.vector * RealVector.vector * RealVector.vector * int * int * real =
        let
          val kX = Spline.clampedKnotVector {interiorKnots = intX, degree = degreeX, lo = xLo, hi = xHi}
          val kY = Spline.clampedKnotVector {interiorKnots = intY, degree = degreeY, lo = yLo, hi = yHi}
          val nx = RealVector.length kX - degreeX - 1
          val ny = RealVector.length kY - degreeY - 1
          val nParams = nx * ny
          val bxFn = Spline.bsplineBasis {knots = kX, degree = degreeX, extrap = Spline.ExtrapClamp}
          val byFn = Spline.bsplineBasis {knots = kY, degree = degreeY, extrap = Spline.ExtrapClamp}
          val (jumpX, jumpY, scaleD) =
            case pOpt of
              NONE => ([], [], 1.0)
            | SOME p => (buildJumpRows1d (kX, degreeX), buildJumpRows1d (kY, degreeY), Math.sqrt p)
          val nPenX = List.length jumpX * ny
          val nPenY = List.length jumpY * nx
          val totalRows = m + nPenX + nPenY
          val () =
            if IntInf.> (IntInf.* (IntInf.fromInt totalRows, IntInf.fromInt nParams), #maxCells lim) then
              InterpError.fail (InterpError.LimitExceeded, "BSplineFit.fitSurfaceSmooth: augmented matrix exceeds maxCells")
            else ()
          val aArr = RealArray.array (totalRows * nParams, 0.0)
          val bArr = RealArray.array (totalRows, 0.0)
          fun fillData k =
            if k >= m then ()
            else
              let
                val wk = scaleD * RealVector.sub (ws, k)
                val bx = bxFn (Real.max (xLo, Real.min (xHi, RealVector.sub (xs, k))))
                val by = byFn (Real.max (yLo, Real.min (yHi, RealVector.sub (ys, k))))
                fun lpI i =
                  if i >= nx then ()
                  else
                    let val wb = wk * RealVector.sub (bx, i)
                    in
                      if Real.== (wb, 0.0) then lpI (i + 1)
                      else
                        let fun lpJ j = if j >= ny then () else
                              (RealArray.update (aArr, k * nParams + i * ny + j, wb * RealVector.sub (by, j)); lpJ (j + 1))
                        in lpJ 0; lpI (i + 1) end
                    end
              in
                lpI 0;
                RealArray.update (bArr, k, wk * RealVector.sub (zs, k));
                fillData (k + 1)
              end
          val () = fillData 0
          (* Fill Dx (x) Iy jump penalty rows. *)
          val rowOffRef = ref m
          val () =
            List.app (fn (sc, sl, _) =>
              let
                val slLen = RealVector.length sl
                fun loopY j =
                  if j >= ny then ()
                  else
                    let
                      val r = !rowOffRef
                      val () = rowOffRef := r + 1
                      fun cp u =
                        if u >= slLen then ()
                        else (RealArray.update (aArr, r * nParams + (sc + u) * ny + j, RealVector.sub (sl, u)); cp (u + 1))
                    in cp 0; loopY (j + 1) end
              in loopY 0 end) jumpX
          (* Fill Ix (x) Dy jump penalty rows. *)
          val () =
            List.app (fn (sc, sl, _) =>
              let
                val slLen = RealVector.length sl
                fun loopX i =
                  if i >= nx then ()
                  else
                    let
                      val r = !rowOffRef
                      val () = rowOffRef := r + 1
                      fun cp u =
                        if u >= slLen then ()
                        else (RealArray.update (aArr, r * nParams + i * ny + (sc + u), RealVector.sub (sl, u)); cp (u + 1))
                    in cp 0; loopX (i + 1) end
              in loopX 0 end) jumpY

          val {solution, ...} =
            Lapack.lstsq {rcond = SOME 1.0e~12}
              (Tensor.fromRealVector ([totalRows, nParams], RealArray.vector aArr),
               Tensor.fromRealVector ([totalRows], RealArray.vector bArr))
            handle TensorError.Error _ =>
                     InterpError.fail (InterpError.SingularSystem, "BSplineFit.fitSurfaceSmooth: surface LS solve failed")
          val cFlat = Tensor.toRealVector solution
          val fp = weightedResidual2d (kX, kY, degreeX, degreeY, cFlat, nx, ny, xs, ys, zs, ws, xLo, xHi, yLo, yHi)
        in
          (kX, kY, cFlat, nx, ny, fp)
        end

      fun insertSorted (v : RealVector.vector, x : real) : RealVector.vector =
        let
          val g = RealVector.length v
          val pos = BinarySearch.partitionPoint (fn j => RealVector.sub (v, j) < x) (0, g)
        in
          RealVector.tabulate (g + 1, fn i =>
            if i < pos then RealVector.sub (v, i)
            else if i = pos then x
            else RealVector.sub (v, i - 1))
        end

      (* Pick best new knot along axis X or Y by maximum strip residual. *)
      fun pickStripKnot (intK : RealVector.vector, coords : RealVector.vector,
                         loB : real, hiB : real, ptErrs : RealVector.vector) : (real * real) option =
        let
          val g = RealVector.length intK
          val nStrip = g + 1
          val epsK = 1.0e~9 * (hiB - loB)
          val stripErr = RealArray.array (nStrip, 0.0)
          val stripPts = Array.array (nStrip, [] : real list)
          fun sLo s = if s = 0 then loB else RealVector.sub (intK, s - 1)
          fun sHi s = if s = g then hiB else RealVector.sub (intK, s)
          fun acc k =
            if k >= m then ()
            else
              let
                val c = RealVector.sub (coords, k)
                val s = Int.min (g, BinarySearch.partitionPoint (fn j => RealVector.sub (intK, j) <= c) (0, g))
              in
                RealArray.update (stripErr, s, RealArray.sub (stripErr, s) + RealVector.sub (ptErrs, k));
                if c > sLo s + epsK andalso c < sHi s - epsK then
                  Array.update (stripPts, s, c :: Array.sub (stripPts, s))
                else ();
                acc (k + 1)
              end
          val () = acc 0
          fun best (s, bErr, bKnotOpt) =
            if s >= nStrip then
              Option.map (fn x => (bErr, x)) bKnotOpt
            else
              let
                val e = RealArray.sub (stripErr, s)
                val pts = Array.sub (stripPts, s)
                val candOpt =
                  if not (List.null pts) then
                    let val arr = Array.fromList pts
                        val () = ArraySort.sort Real.compare arr
                    in SOME (Array.sub (arr, Array.length arr div 2)) end
                  else if sHi s - sLo s > 2.0 * epsK andalso e > 0.0 then
                    SOME (0.5 * (sLo s + sHi s))
                  else NONE
              in
                case candOpt of
                  SOME xNew => if e > bErr then best (s + 1, e, SOME xNew) else best (s + 1, bErr, bKnotOpt)
                | NONE => best (s + 1, bErr, bKnotOpt)
              end
        in
          best (0, ~1.0, NONE)
        end

      val relTol = 1.0e~2
      val (kX0, kY0, c0, nx0, ny0, fp0) = solve2dWithKnots (RealVector.fromList [], RealVector.fromList [], NONE)
    in
      if fp0 <= smoothing * (1.0 + relTol) orelse (maxIntX = 0 andalso maxIntY = 0) then
        {knotsX = kX0, knotsY = kY0, coeffs = Tensor.fromRealVector ([nx0, ny0], c0),
         degreeX = degreeX, degreeY = degreeY, xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi,
         residualSumSq = fp0, extrap = effExtrap}
      else
        let
          fun pointSqErrors (kX, kY, cFlat, nx, ny) : RealVector.vector =
            let
              val bxFn = Spline.bsplineBasis {knots = kX, degree = degreeX, extrap = Spline.ExtrapClamp}
              val byFn = Spline.bsplineBasis {knots = kY, degree = degreeY, extrap = Spline.ExtrapClamp}
            in
              RealVector.tabulate (m, fn k =>
                let
                  val bx = bxFn (Real.max (xLo, Real.min (xHi, RealVector.sub (xs, k))))
                  val by = byFn (Real.max (yLo, Real.min (yHi, RealVector.sub (ys, k))))
                  fun sI (i, acc) =
                    if i >= nx then acc
                    else
                      let val bxi = RealVector.sub (bx, i)
                      in if Real.== (bxi, 0.0) then sI (i + 1, acc)
                         else
                           let fun sJ (j, sj) = if j >= ny then sj else sJ (j + 1, sj + RealVector.sub (cFlat, i * ny + j) * RealVector.sub (by, j))
                           in sI (i + 1, acc + bxi * sJ (0, 0.0)) end
                      end
                  val r = RealVector.sub (ws, k) * (RealVector.sub (zs, k) - sI (0, 0.0))
                in r * r end)
            end

          fun grow (intX, intY, kX, kY, cFlat, nx, ny, fp) =
            if fp <= smoothing then (intX, intY, kX, kY, cFlat, nx, ny, fp)
            else
              let
                val canX = RealVector.length intX < maxIntX andalso (nx + 1) * ny <= m
                val canY = RealVector.length intY < maxIntY andalso nx * (ny + 1) <= m
              in
                if not canX andalso not canY then (intX, intY, kX, kY, cFlat, nx, ny, fp)
                else
                  let
                    val errs = pointSqErrors (kX, kY, cFlat, nx, ny)
                    val candX = if canX then pickStripKnot (intX, xs, xLo, xHi, errs) else NONE
                    val candY = if canY then pickStripKnot (intY, ys, yLo, yHi, errs) else NONE
                    val chooseX =
                      case (candX, candY) of
                        (SOME _, NONE) => true
                      | (NONE, SOME _) => false
                      | (SOME (ex, _), SOME (ey, _)) => ex >= ey
                      | (NONE, NONE) => false
                  in
                    case (chooseX, candX, candY) of
                      (true, SOME (_, xNew), _) =>
                        let
                          val nIntX = insertSorted (intX, xNew)
                          val (nkX, nkY, nc, nnx, nny, nfp) = solve2dWithKnots (nIntX, intY, NONE)
                        in grow (nIntX, intY, nkX, nkY, nc, nnx, nny, nfp) end
                    | (false, _, SOME (_, yNew)) =>
                        let
                          val nIntY = insertSorted (intY, yNew)
                          val (nkX, nkY, nc, nnx, nny, nfp) = solve2dWithKnots (intX, nIntY, NONE)
                        in grow (intX, nIntY, nkX, nkY, nc, nnx, nny, nfp) end
                    | _ => (intX, intY, kX, kY, cFlat, nx, ny, fp)
                  end
              end

          val (fIntX, fIntY, fkX, fkY, cInf, fnx, fny, fpInf) =
            grow (RealVector.fromList [], RealVector.fromList [], kX0, kY0, c0, nx0, ny0, fp0)
        in
          if Real.== (smoothing, 0.0) orelse fpInf >= smoothing * (1.0 - relTol)
             orelse (RealVector.length fIntX = 0 andalso RealVector.length fIntY = 0) then
            {knotsX = fkX, knotsY = fkY, coeffs = Tensor.fromRealVector ([fnx, fny], cInf),
             degreeX = degreeX, degreeY = degreeY, xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi,
             residualSumSq = fpInf, extrap = effExtrap}
          else
            let
              fun evalP p =
                let val (_, _, cP, _, _, fp) = solve2dWithKnots (fIntX, fIntY, SOME p)
                in (cP, fp) end
              val tolS = relTol * smoothing
              val maxIt = Int.min (#maxIter lim, 40)
              fun bracket (p, cP, fP, st) =
                if Real.abs (fP - smoothing) <= tolS orelse st >= maxIt then (p, cP, fP, p, cP, fP, true)
                else if fP > smoothing then
                  let val pN = p * 10.0 val (cN, fN) = evalP pN
                  in if fN <= smoothing then (p, cP, fP, pN, cN, fN, false) else bracket (pN, cN, fN, st + 1) end
                else
                  let val pN = p * 0.1 val (cN, fN) = evalP pN
                  in if fN > smoothing then (pN, cN, fN, p, cP, fP, false) else bracket (pN, cN, fN, st + 1) end
              val (cInit, fInit) = evalP 1.0
              val (pLo0, cLo0, fLo0, pHi0, cHi0, fHi0, done0) = bracket (1.0, cInit, fInit, 0)
              val (bestC, bestFp) =
                if done0 then (cHi0, fHi0)
                else
                  let
                    fun iter (pLo, fLo, pHi, fHi, pPrev, fPrev, bC, bF, k) =
                      if k >= maxIt orelse Real.abs (bF - smoothing) <= tolS orelse pHi <= pLo * (1.0 + 1.0e~10) then
                        (bC, bF)
                      else
                        let
                          val pNew =
                            if k = 0 then Math.sqrt (pLo * pHi)
                            else rationalStep (pLo, fLo - smoothing, pHi, fHi - smoothing,
                                               pPrev, fPrev - smoothing, pLo, pHi)
                          val (cNew, fNew) = evalP pNew
                          val (nbC, nbF) = if Real.abs (fNew - smoothing) < Real.abs (bF - smoothing) then (cNew, fNew) else (bC, bF)
                        in
                          if fNew > smoothing then iter (pNew, fNew, pHi, fHi, pLo, fLo, nbC, nbF, k + 1)
                          else iter (pLo, fLo, pNew, fNew, pHi, fHi, nbC, nbF, k + 1)
                        end
                    val (bC0, bF0) = if Real.abs (fLo0 - smoothing) < Real.abs (fHi0 - smoothing) then (cLo0, fLo0) else (cHi0, fHi0)
                  in
                    iter (pLo0, fLo0, pHi0, fHi0, pLo0, fLo0, bC0, bF0, 0)
                  end
            in
              {knotsX = fkX, knotsY = fkY, coeffs = Tensor.fromRealVector ([fnx, fny], bestC),
               degreeX = degreeX, degreeY = degreeY, xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi,
               residualSumSq = bestFp, extrap = effExtrap}
            end
        end
    end

  (* ---- 2D Surface Metadata, Evaluation, Derivatives, Integration ---- *)

  fun surfaceKnotsX (s : surface) = #knotsX s
  fun surfaceKnotsY (s : surface) = #knotsY s
  fun surfaceCoeffs (s : surface) = #coeffs s
  fun surfaceDegrees (s : surface) = (#degreeX s, #degreeY s)
  fun surfaceDomain (s : surface) = ((#xLo s, #xHi s), (#yLo s, #yHi s))
  fun surfaceResidual (s : surface) = #residualSumSq s

  fun contract2d (cFlat : RealVector.vector, nx : int, ny : int,
                  bx : RealVector.vector, by : RealVector.vector) : real =
    let
      fun loopI (i, acc) =
        if i >= nx then acc
        else
          let val bxi = RealVector.sub (bx, i)
          in
            if Real.== (bxi, 0.0) then loopI (i + 1, acc)
            else
              let
                fun loopJ (j, sj) =
                  if j >= ny then sj
                  else loopJ (j + 1, sj + RealVector.sub (cFlat, i * ny + j) * RealVector.sub (by, j))
              in
                loopI (i + 1, acc + bxi * loopJ (0, 0.0))
              end
          end
    in
      loopI (0, 0.0)
    end

  fun derivSurface (s : surface, {dx : int, dy : int}, (x : real, y : real)) : real =
    let
      val () =
        if dx < 0 orelse dy < 0 then
          InterpError.fail (InterpError.InvalidConfig, "BSplineFit.derivSurface: derivative orders must be non-negative")
        else if not (Real.isFinite x) orelse not (Real.isFinite y) then
          InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.derivSurface: non-finite evaluation point")
        else ()
      val tx = Spline.bsplineBasisAndDerivs {knots = #knotsX s, degree = #degreeX s, maxDeriv = dx, extrap = #extrap s} x
      val ty = Spline.bsplineBasisAndDerivs {knots = #knotsY s, degree = #degreeY s, maxDeriv = dy, extrap = #extrap s} y
      val bx = Vector.sub (tx, dx)
      val by = Vector.sub (ty, dy)
      val nx = RealVector.length bx
      val ny = RealVector.length by
    in
      contract2d (Tensor.toRealVector (#coeffs s), nx, ny, bx, by)
    end

  fun evalSurface (s : surface, x : real, y : real) : real =
    derivSurface (s, {dx = 0, dy = 0}, (x, y))

  fun gradSurface (s : surface, pt : real * real) : real * real =
    (derivSurface (s, {dx = 1, dy = 0}, pt), derivSurface (s, {dx = 0, dy = 1}, pt))

  fun evalSurfaceBatch (s : surface, points : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape points
      val rk = List.length shp
      val () =
        if rk < 1 orelse List.nth (shp, rk - 1) <> 2 then
          InterpError.fail (InterpError.InvalidInput, "BSplineFit.evalSurfaceBatch: expected [..., 2] points tensor")
        else ()
      val outShp = List.take (shp, rk - 1)
      val nPts = List.foldl op * 1 outShp
      val flat = Tensor.toRealVector points
      val out = RealVector.tabulate (nPts, fn i =>
        evalSurface (s, RealVector.sub (flat, 2 * i), RealVector.sub (flat, 2 * i + 1)))
    in
      Tensor.fromRealVector (outShp, out)
    end

  fun evalSurfaceGrid (s : surface, xs : RealVector.vector, ys : RealVector.vector) : Tensor.f64 =
    let
      val () = checkFiniteVec ("BSplineFit.evalSurfaceGrid", "xs", xs)
      val () = checkFiniteVec ("BSplineFit.evalSurfaceGrid", "ys", ys)
      val mx = RealVector.length xs
      val my = RealVector.length ys
      val bxFn = Spline.bsplineBasis {knots = #knotsX s, degree = #degreeX s, extrap = #extrap s}
      val byFn = Spline.bsplineBasis {knots = #knotsY s, degree = #degreeY s, extrap = #extrap s}
      val cFlat = Tensor.toRealVector (#coeffs s)
      val nx = RealVector.length (#knotsX s) - #degreeX s - 1
      val ny = RealVector.length (#knotsY s) - #degreeY s - 1
      val bxVecs = Vector.tabulate (mx, fn i => bxFn (RealVector.sub (xs, i)))
      val byVecs = Vector.tabulate (my, fn j => byFn (RealVector.sub (ys, j)))
      (* Separable contraction: first T[i, b] = sum_a Bx[i, a] * C[a, b], then Z[i, j] = sum_b T[i, b] * By[j, b]. *)
      val mid = RealArray.array (mx * ny, 0.0)
      fun step1 i =
        if i >= mx then ()
        else
          let
            val bx = Vector.sub (bxVecs, i)
            fun loopB b =
              if b >= ny then ()
              else
                let
                  fun sumA (a, acc) =
                    if a >= nx then acc
                    else sumA (a + 1, acc + RealVector.sub (bx, a) * RealVector.sub (cFlat, a * ny + b))
                in
                  RealArray.update (mid, i * ny + b, sumA (0, 0.0));
                  loopB (b + 1)
                end
          in
            loopB 0;
            step1 (i + 1)
          end
      val () = step1 0
      val out = RealVector.tabulate (mx * my, fn idx =>
        let
          val i = idx div my
          val j = idx mod my
          val by = Vector.sub (byVecs, j)
          fun sumB (b, acc) =
            if b >= ny then acc
            else sumB (b + 1, acc + RealArray.sub (mid, i * ny + b) * RealVector.sub (by, b))
        in
          sumB (0, 0.0)
        end)
    in
      Tensor.fromRealVector ([mx, my], out)
    end

  fun integrateSurface (s : surface, {xLo : real, xHi : real, yLo : real, yHi : real}) : real =
    let
      val () =
        if not (Real.isFinite xLo) orelse not (Real.isFinite xHi)
           orelse not (Real.isFinite yLo) orelse not (Real.isFinite yHi) then
          InterpError.fail (InterpError.NonFiniteInput, "BSplineFit.integrateSurface: non-finite integration bounds")
        else ()
      val wx = bsplineIntWeights (#knotsX s, #degreeX s, #extrap s, xLo, xHi)
      val wy = bsplineIntWeights (#knotsY s, #degreeY s, #extrap s, yLo, yHi)
      val nx = RealVector.length wx
      val ny = RealVector.length wy
    in
      contract2d (Tensor.toRealVector (#coeffs s), nx, ny, wx, wy)
    end
end
