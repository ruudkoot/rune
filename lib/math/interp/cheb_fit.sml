(* 1D and 2D Chebyshev series representation, Clenshaw evaluation, Forsythe
   orthogonal polynomial weighted least-squares fitting, exact Chebyshev
   differentiation and integration recurrences, and monomial basis conversion.

   Implements: CHEB_FIT *)
structure ChebFit :> CHEB_FIT =
struct
  type poly1d = {
    coeffs : RealVector.vector,
    a : real,
    b : real
  }

  type poly2d = {
    coeffs : Tensor.f64, (* shape [dx + 1, dy + 1] *)
    xLo : real, xHi : real,
    yLo : real, yHi : real
  }

  type fit1d_result = {
    poly : poly1d,
    residualSumSq : real,
    rmsResidual : real
  }

  type fit2d_result = {
    poly : poly2d,
    residualSumSq : real,
    rmsResidual : real
  }

  val pi : real = FloatConst.pi

  fun resolveLimits (limOpt : InterpLimits.t option) : InterpLimits.t =
    let
      val lim = Option.getOpt (limOpt, InterpLimits.default)
      val () = InterpLimits.validate lim
    in lim end

  fun checkFiniteVec (whereName : string, label : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite value in " ^ label)

  fun validateWeights (whereName : string, n : int, wOpt : RealVector.vector option) : RealVector.vector =
    case wOpt of
      NONE => RealVector.tabulate (n, fn _ => 1.0)
    | SOME w =>
        if RealVector.length w <> n then
          InterpError.fail (InterpError.InvalidInput, whereName ^ ": weights length mismatch")
        else if not (RealVector.all Real.isFinite w) then
          InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite weight")
        else if not (RealVector.all (fn x => x > 0.0) w) then
          InterpError.fail (InterpError.InvalidInput, whereName ^ ": weights must be strictly positive")
        else w

  fun minMaxVec (v : RealVector.vector) : real * real =
    let
      val n = RealVector.length v
      fun lp (i, mn, mx) =
        if i >= n then (mn, mx)
        else let val x = RealVector.sub (v, i) in lp (i + 1, Real.min (mn, x), Real.max (mx, x)) end
    in lp (1, RealVector.sub (v, 0), RealVector.sub (v, 0)) end

  fun mapToUnit (a : real, b : real, x : real) : real =
    (2.0 * x - (a + b)) / (b - a)

  (* ---- 1D Clenshaw Evaluation ---- *)

  fun clenshaw (coeffs : RealVector.vector, u : real) : real =
    let
      val n = RealVector.length coeffs
    in
      if n = 1 then RealVector.sub (coeffs, 0)
      else
        let
          val twoU = 2.0 * u
          fun loop (k, b1, b2) =
            if k < 1 then u * b1 - b2 + RealVector.sub (coeffs, 0)
            else loop (k - 1, twoU * b1 - b2 + RealVector.sub (coeffs, k), b1)
        in
          loop (n - 1, 0.0, 0.0)
        end
    end

  fun fromCoeffs1d {coeffs : RealVector.vector, a : real, b : real} : poly1d =
    let
      val () =
        if RealVector.length coeffs < 1 then
          InterpError.fail (InterpError.InsufficientData, "ChebFit.fromCoeffs1d: empty coefficients")
        else if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.fromCoeffs1d: non-finite domain")
        else if a >= b then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.fromCoeffs1d: require a < b")
        else checkFiniteVec ("ChebFit.fromCoeffs1d", "coeffs", coeffs)
    in
      {coeffs = coeffs, a = a, b = b}
    end

  fun coeffs1d (p : poly1d) = #coeffs p
  fun domain1d (p : poly1d) = (#a p, #b p)
  fun degree1d (p : poly1d) = RealVector.length (#coeffs p) - 1

  fun eval1d (p : poly1d, x : real) : real =
    if not (Real.isFinite x) then
      InterpError.fail (InterpError.NonFiniteInput, "ChebFit.eval1d: non-finite x")
    else
      clenshaw (#coeffs p, mapToUnit (#a p, #b p, x))

  fun eval1dBatch (p : poly1d, xs : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape xs
      val flat = Tensor.toRealVector xs
      val out = RealVector.tabulate (RealVector.length flat, fn i => eval1d (p, RealVector.sub (flat, i)))
    in
      Tensor.fromRealVector (shp, out)
    end

  (* ---- 1D Forsythe Orthogonal Polynomial Weighted LS (`e02ad`) ---- *)

  (* Multiply a Chebyshev coefficient vector q[0..k] by u, returning length k+2 vector. *)
  fun mulUCheb (q : RealVector.vector) : RealVector.vector =
    let
      val len = RealVector.length q
      val out = RealArray.array (len + 1, 0.0)
      val () =
        if len >= 1 then RealArray.update (out, 1, RealVector.sub (q, 0)) else ()
      fun loop j =
        if j >= len then ()
        else
          let val halfQ = 0.5 * RealVector.sub (q, j)
          in
            RealArray.update (out, j - 1, RealArray.sub (out, j - 1) + halfQ);
            RealArray.update (out, j + 1, RealArray.sub (out, j + 1) + halfQ);
            loop (j + 1)
          end
      val () = loop 1
    in
      RealArray.vector out
    end

  fun fit1dAllDegrees {xs : RealVector.vector, ys : RealVector.vector,
                       weights : RealVector.vector option, maxDegree : int,
                       domain : (real * real) option, limits : InterpLimits.t option} : fit1d_result vector =
    let
      val lim = resolveLimits limits
      val m = RealVector.length xs
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "ChebFit.fit1dAllDegrees: empty data")
        else if RealVector.length ys <> m then
          InterpError.fail (InterpError.InvalidInput, "ChebFit.fit1dAllDegrees: xs and ys length mismatch")
        else if m > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "ChebFit.fit1dAllDegrees: node count exceeds maxNodes")
        else if maxDegree < 0 then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.fit1dAllDegrees: maxDegree must be non-negative")
        else if maxDegree > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "ChebFit.fit1dAllDegrees: maxDegree exceeds maxDegree limit")
        else ()
      val () = checkFiniteVec ("ChebFit.fit1dAllDegrees", "xs", xs)
      val () = checkFiniteVec ("ChebFit.fit1dAllDegrees", "ys", ys)
      val ws = validateWeights ("ChebFit.fit1dAllDegrees", m, weights)
      val (xMin, xMax) = minMaxVec xs
      val (a, b) =
        case domain of
          SOME (lo, hi) => (lo, hi)
        | NONE => if xMin < xMax then (xMin, xMax) else (xMin - 1.0, xMax + 1.0)
      val () =
        if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.fit1dAllDegrees: non-finite domain")
        else if a >= b then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.fit1dAllDegrees: require domain a < b")
        else ()

      val us = RealVector.tabulate (m, fn i => mapToUnit (a, b, RealVector.sub (xs, i)))
      val w2 = RealVector.tabulate (m, fn i => let val wi = RealVector.sub (ws, i) in wi * wi end)
      val sumW2 = RealVector.foldl op + 0.0 w2

      fun wDot (u : RealVector.vector, v : RealVector.vector) : real =
        let fun lp (i, acc) = if i >= m then acc else lp (i + 1, acc + RealVector.sub (w2, i) * RealVector.sub (u, i) * RealVector.sub (v, i))
        in lp (0, 0.0) end

      fun wDotU (u : RealVector.vector) : real =
        let fun lp (i, acc) = if i >= m then acc else
              let val ui = RealVector.sub (u, i)
              in lp (i + 1, acc + RealVector.sub (w2, i) * RealVector.sub (us, i) * ui * ui) end
        in lp (0, 0.0) end

      val results = Array.array (maxDegree + 1, {
        poly = {coeffs = RealVector.fromList [0.0], a = a, b = b},
        residualSumSq = 0.0,
        rmsResidual = 0.0
      })

      val accCoeffs = RealArray.array (maxDegree + 1, 0.0)
      val accFit = RealArray.array (m, 0.0)

      fun computeResid (deg : int) : real * real =
        let
          fun lp (i, acc) =
            if i >= m then acc
            else
              let val d = RealVector.sub (ys, i) - RealArray.sub (accFit, i)
              in lp (i + 1, acc + RealVector.sub (w2, i) * d * d) end
          val rss = lp (0, 0.0)
          val denom = Real.fromInt (Int.max (1, m - deg - 1))
        in
          (rss, Math.sqrt (rss / denom))
        end

      val pPrev0 = RealVector.tabulate (m, fn _ => 0.0)
      val pCurr0 = RealVector.tabulate (m, fn _ => 1.0)
      val qPrev0 = RealVector.fromList []
      val qCurr0 = RealVector.fromList [1.0]

      fun step (k : int, pPrev : RealVector.vector, pCurr : RealVector.vector,
                qPrev : RealVector.vector, qCurr : RealVector.vector, sPrev : real, stopped : bool) : unit =
        if k > maxDegree then ()
        else if stopped then
          let
            val cVec = RealVector.tabulate (k + 1, fn j => RealArray.sub (accCoeffs, j))
            val (rss, rms) = computeResid k
            val () = Array.update (results, k, {poly = {coeffs = cVec, a = a, b = b}, residualSumSq = rss, rmsResidual = rms})
          in
            step (k + 1, pPrev, pCurr, qPrev, qCurr, sPrev, true)
          end
        else
          let
            val sCurr = wDot (pCurr, pCurr)
          in
            if sCurr <= 1.0e~26 * sumW2 then
              let
                val cVec = RealVector.tabulate (k + 1, fn j => RealArray.sub (accCoeffs, j))
                val (rss, rms) = computeResid k
                val () = Array.update (results, k, {poly = {coeffs = cVec, a = a, b = b}, residualSumSq = rss, rmsResidual = rms})
              in
                step (k + 1, pPrev, pCurr, qPrev, qCurr, sPrev, true)
              end
            else
              let
                val gamma = wDot (pCurr, ys) / sCurr
                fun updC j =
                  if j > k then ()
                  else (RealArray.update (accCoeffs, j, RealArray.sub (accCoeffs, j) + gamma * RealVector.sub (qCurr, j));
                        updC (j + 1))
                val () = updC 0
                fun updF i =
                  if i >= m then ()
                  else (RealArray.update (accFit, i, RealArray.sub (accFit, i) + gamma * RealVector.sub (pCurr, i));
                        updF (i + 1))
                val () = updF 0
                val cVec = RealVector.tabulate (k + 1, fn j => RealArray.sub (accCoeffs, j))
                val (rss, rms) = computeResid k
                val () = Array.update (results, k, {poly = {coeffs = cVec, a = a, b = b}, residualSumSq = rss, rmsResidual = rms})
              in
                if k = maxDegree then ()
                else
                  let
                    val alpha = wDotU pCurr / sCurr
                    val beta = if k = 0 then 0.0 else sCurr / sPrev
                    val pNext = RealVector.tabulate (m, fn i =>
                      (RealVector.sub (us, i) - alpha) * RealVector.sub (pCurr, i)
                      - beta * RealVector.sub (pPrev, i))
                    val uQ = mulUCheb qCurr
                    val qNext = RealVector.tabulate (k + 2, fn j =>
                      RealVector.sub (uQ, j)
                      - (if j <= k then alpha * RealVector.sub (qCurr, j) else 0.0)
                      - (if j < k then beta * RealVector.sub (qPrev, j) else 0.0))
                  in
                    step (k + 1, pCurr, pNext, qCurr, qNext, sCurr, false)
                  end
              end
          end

      val () = step (0, pPrev0, pCurr0, qPrev0, qCurr0, 1.0, false)
    in
      Array.vector results
    end

  fun fit1d {xs, ys, weights, degree, domain, limits} : fit1d_result =
    let
      val all = fit1dAllDegrees {
        xs = xs, ys = ys, weights = weights, maxDegree = degree, domain = domain, limits = limits
      }
    in
      Vector.sub (all, degree)
    end

  (* ---- 1D Chebyshev-Lobatto Interpolation (`e02af`) ---- *)

  fun interp1d {f : real -> real, a : real, b : real, degree : int} : poly1d =
    let
      val () =
        if degree < 0 then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.interp1d: degree must be non-negative")
        else if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.interp1d: non-finite interval")
        else if a >= b then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.interp1d: require a < b")
        else ()
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)
    in
      if degree = 0 then
        let val y0 = f mid
        in
          if Real.isFinite y0 then {coeffs = RealVector.fromList [y0], a = a, b = b}
          else InterpError.fail (InterpError.NonFiniteInput, "ChebFit.interp1d: non-finite function value")
        end
      else
        let
          val rd = Real.fromInt degree
          val fVals = RealVector.tabulate (degree + 1, fn k =>
            let
              val xk =
                if k = 0 then b
                else if k = degree then a
                else mid + half * Math.cos ((Real.fromInt k * pi) / rd)
              val yk = f xk
            in
              if Real.isFinite yk then yk
              else InterpError.fail (InterpError.NonFiniteInput, "ChebFit.interp1d: non-finite function value")
            end)
          val coeffs = RealVector.tabulate (degree + 1, fn j =>
            let
              fun sumK (k, acc) =
                if k > degree then acc
                else
                  let
                    val w = if k = 0 orelse k = degree then 0.5 else 1.0
                    val c = Math.cos ((Real.fromInt (j * k) * pi) / rd)
                  in
                    sumK (k + 1, acc + w * RealVector.sub (fVals, k) * c)
                  end
              val scale = if j = 0 orelse j = degree then 1.0 / rd else 2.0 / rd
            in
              scale * sumK (0, 0.0)
            end)
        in
          {coeffs = coeffs, a = a, b = b}
        end
    end

  (* ---- 1D Exact Chebyshev Differentiation & Integration (`e02ah`, `e02aj`) ---- *)

  fun deriv1d ({coeffs, a, b} : poly1d) : poly1d =
    let
      val n = RealVector.length coeffs - 1
    in
      if n <= 0 then {coeffs = RealVector.fromList [0.0], a = a, b = b}
      else
        let
          val dArr = RealArray.array (n, 0.0)
          val () = RealArray.update (dArr, n - 1, 2.0 * Real.fromInt n * RealVector.sub (coeffs, n))
          fun back k =
            if k < 1 then ()
            else
              let
                val next2 = if k + 1 < n then RealArray.sub (dArr, k + 1) else 0.0
              in
                RealArray.update (dArr, k - 1, next2 + 2.0 * Real.fromInt k * RealVector.sub (coeffs, k));
                back (k - 1)
              end
          val () = back (n - 1)
          val () = RealArray.update (dArr, 0, 0.5 * RealArray.sub (dArr, 0))
          val scale = 2.0 / (b - a)
          val scaled = RealVector.tabulate (n, fn j => scale * RealArray.sub (dArr, j))
        in
          {coeffs = scaled, a = a, b = b}
        end
    end

  fun antideriv1d ({coeffs, a, b} : poly1d, constAtA : real) : poly1d =
    let
      val () =
        if Real.isFinite constAtA then ()
        else InterpError.fail (InterpError.NonFiniteInput, "ChebFit.antideriv1d: non-finite integration constant")
      val n = RealVector.length coeffs - 1
      val halfSpan = 0.5 * (b - a)
      val out = RealArray.array (n + 2, 0.0)
      fun cGet j = if j <= n then RealVector.sub (coeffs, j) else 0.0
      val () = RealArray.update (out, 1, halfSpan * (cGet 0 - 0.5 * cGet 2))
      fun fill k =
        if k > n + 1 then ()
        else
          (RealArray.update (out, k, halfSpan * (cGet (k - 1) - cGet (k + 1)) / (2.0 * Real.fromInt k));
           fill (k + 1))
      val () = fill 2
      (* Choose C_0 so that P(a) = P(u = -1) = constAtA: since T_k(-1) = (-1)^k, P(a) = C_0 + sum_{k>=1} (-1)^k C_k. *)
      fun evalAtNeg1 (k, acc) =
        if k > n + 1 then acc
        else
          let val sgn = if k mod 2 = 0 then 1.0 else ~1.0
          in evalAtNeg1 (k + 1, acc + sgn * RealArray.sub (out, k)) end
      val () = RealArray.update (out, 0, constAtA - evalAtNeg1 (1, 0.0))
    in
      {coeffs = RealArray.vector out, a = a, b = b}
    end

  fun integrate1d (p : poly1d, x0 : real, x1 : real) : real =
    let
      val () =
        if not (Real.isFinite x0) orelse not (Real.isFinite x1) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.integrate1d: non-finite integration bounds")
        else ()
      val anti = antideriv1d (p, 0.0)
    in
      eval1d (anti, x1) - eval1d (anti, x0)
    end

  (* ---- Monomial Conversions ---- *)

  fun toShiftedMonomial ({coeffs, ...} : poly1d) : RealVector.vector =
    let
      val n = RealVector.length coeffs
      val out = RealArray.array (n, 0.0)
      val tPrev = RealArray.array (n, 0.0)
      val tCurr = RealArray.array (n, 0.0)
      val tNext = RealArray.array (n, 0.0)
      val () = RealArray.update (tPrev, 0, 1.0)
      val () = RealArray.update (out, 0, RealVector.sub (coeffs, 0))
      val () =
        if n >= 2 then
          let val c1 = RealVector.sub (coeffs, 1)
          in
            RealArray.update (tCurr, 1, 1.0);
            RealArray.update (out, 1, c1)
          end
        else ()
      fun loop k =
        if k >= n then ()
        else
          let
            fun build j =
              if j > k then ()
              else
                let
                  val twoShift = if j >= 1 then 2.0 * RealArray.sub (tCurr, j - 1) else 0.0
                  val prevJ = if j <= k - 2 then RealArray.sub (tPrev, j) else 0.0
                in
                  RealArray.update (tNext, j, twoShift - prevJ);
                  build (j + 1)
                end
            val () = build 0
            val ck = RealVector.sub (coeffs, k)
            fun accum j =
              if j > k then ()
              else
                (RealArray.update (out, j, RealArray.sub (out, j) + ck * RealArray.sub (tNext, j));
                 accum (j + 1))
            val () = accum 0
            fun shift j =
              if j > k then ()
              else
                (RealArray.update (tPrev, j, RealArray.sub (tCurr, j));
                 RealArray.update (tCurr, j, RealArray.sub (tNext, j));
                 shift (j + 1))
            val () = shift 0
          in
            loop (k + 1)
          end
      val () = loop 2
    in
      RealArray.vector out
    end

  fun toMonomial ({coeffs, a, b} : poly1d) : RealVector.vector =
    let
      val n = RealVector.length coeffs
      val alpha = 2.0 / (b - a)
      val beta = ~((a + b) / (b - a))
      val out = RealArray.array (n, 0.0)
      val tPrev = RealArray.array (n, 0.0)
      val tCurr = RealArray.array (n, 0.0)
      val tNext = RealArray.array (n, 0.0)
      val () = RealArray.update (tPrev, 0, 1.0)
      val () = RealArray.update (out, 0, RealVector.sub (coeffs, 0))
      val () =
        if n >= 2 then
          let val c1 = RealVector.sub (coeffs, 1)
          in
            RealArray.update (tCurr, 0, beta);
            RealArray.update (tCurr, 1, alpha);
            RealArray.update (out, 0, RealArray.sub (out, 0) + c1 * beta);
            RealArray.update (out, 1, c1 * alpha)
          end
        else ()
      fun loop k =
        if k >= n then ()
        else
          let
            fun build j =
              if j > k then ()
              else
                let
                  val fromShift = if j >= 1 then 2.0 * alpha * RealArray.sub (tCurr, j - 1) else 0.0
                  val fromBeta = if j <= k - 1 then 2.0 * beta * RealArray.sub (tCurr, j) else 0.0
                  val fromPrev = if j <= k - 2 then RealArray.sub (tPrev, j) else 0.0
                in
                  RealArray.update (tNext, j, fromShift + fromBeta - fromPrev);
                  build (j + 1)
                end
            val () = build 0
            val ck = RealVector.sub (coeffs, k)
            fun accum j =
              if j > k then ()
              else (RealArray.update (out, j, RealArray.sub (out, j) + ck * RealArray.sub (tNext, j));
                    accum (j + 1))
            val () = accum 0
            fun shift j =
              if j > k then ()
              else
                (RealArray.update (tPrev, j, RealArray.sub (tCurr, j));
                 RealArray.update (tCurr, j, RealArray.sub (tNext, j));
                 shift (j + 1))
            val () = shift 0
          in
            loop (k + 1)
          end
      val () = loop 2
    in
      RealArray.vector out
    end

  fun fromMonomial {coeffs : RealVector.vector, a : real, b : real} : poly1d =
    let
      val n = RealVector.length coeffs
      val () =
        if n < 1 then
          InterpError.fail (InterpError.InsufficientData, "ChebFit.fromMonomial: empty monomial coefficients")
        else if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.fromMonomial: non-finite domain")
        else if a >= b then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.fromMonomial: require a < b")
        else checkFiniteVec ("ChebFit.fromMonomial", "coeffs", coeffs)
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)
      (* Horner in Chebyshev basis: x = mid + half * u. *)
      fun horner (k : int, acc : RealVector.vector) : RealVector.vector =
        if k < 0 then acc
        else
          let
            val uAcc = mulUCheb acc
            val newLen = RealVector.length uAcc
            val ak = RealVector.sub (coeffs, k)
            val next = RealVector.tabulate (newLen, fn j =>
              half * RealVector.sub (uAcc, j)
              + (if j < RealVector.length acc then mid * RealVector.sub (acc, j) else 0.0)
              + (if j = 0 then ak else 0.0))
          in
            horner (k - 1, next)
          end
      val chebC = horner (n - 2, RealVector.fromList [RealVector.sub (coeffs, n - 1)])
    in
      {coeffs = chebC, a = a, b = b}
    end

  (* ---- 2D Chebyshev Series (`e02ca`, `e02cb`) ---- *)

  fun fromCoeffs2d {coeffs : Tensor.f64, xRange = (xLo, xHi), yRange = (yLo, yHi)} : poly2d =
    case Tensor.shape coeffs of
      [nx, ny] =>
        let
          val () =
            if nx < 1 orelse ny < 1 then
              InterpError.fail (InterpError.InsufficientData, "ChebFit.fromCoeffs2d: empty 2D coefficient matrix")
            else if not (Real.isFinite xLo) orelse not (Real.isFinite xHi)
                    orelse not (Real.isFinite yLo) orelse not (Real.isFinite yHi) then
              InterpError.fail (InterpError.NonFiniteInput, "ChebFit.fromCoeffs2d: non-finite domain")
            else if xLo >= xHi orelse yLo >= yHi then
              InterpError.fail (InterpError.InvalidConfig, "ChebFit.fromCoeffs2d: require xLo < xHi and yLo < yHi")
            else checkFiniteVec ("ChebFit.fromCoeffs2d", "coeffs", Tensor.toRealVector coeffs)
        in
          {coeffs = Tensor.contiguous coeffs, xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi}
        end
    | _ => InterpError.fail (InterpError.InvalidInput, "ChebFit.fromCoeffs2d: coeffs must be 2-D [dx+1, dy+1]")

  fun coeffs2d (p : poly2d) = #coeffs p
  fun domain2d (p : poly2d) = ((#xLo p, #xHi p), (#yLo p, #yHi p))
  fun degrees2d (p : poly2d) =
    case Tensor.shape (#coeffs p) of
      [nx, ny] => (nx - 1, ny - 1)
    | _ => (0, 0)

  fun eval2d (p : poly2d, (x : real, y : real)) : real =
    let
      val () =
        if not (Real.isFinite x) orelse not (Real.isFinite y) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.eval2d: non-finite evaluation point")
        else ()
      val (dx, dy) = degrees2d p
      val nx = dx + 1
      val ny = dy + 1
      val cFlat = Tensor.toRealVector (#coeffs p)
      val ux = mapToUnit (#xLo p, #xHi p, x)
      val uy = mapToUnit (#yLo p, #yHi p, y)
      val rowVals = RealVector.tabulate (nx, fn i =>
        let val row = RealVector.tabulate (ny, fn j => RealVector.sub (cFlat, i * ny + j))
        in clenshaw (row, uy) end)
    in
      clenshaw (rowVals, ux)
    end

  fun eval2dBatch (p : poly2d, points : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape points
      val rk = List.length shp
      val () =
        if rk < 1 orelse List.nth (shp, rk - 1) <> 2 then
          InterpError.fail (InterpError.InvalidInput, "ChebFit.eval2dBatch: expected [..., 2] tensor")
        else ()
      val outShp = List.take (shp, rk - 1)
      val nPts = List.foldl op * 1 outShp
      val flat = Tensor.toRealVector points
      val out = RealVector.tabulate (nPts, fn i =>
        eval2d (p, (RealVector.sub (flat, 2 * i), RealVector.sub (flat, 2 * i + 1))))
    in
      Tensor.fromRealVector (outShp, out)
    end

  fun evalChebBasis (deg : int, u : real) : RealVector.vector =
    let
      val arr = RealArray.array (deg + 1, 0.0)
      val () = RealArray.update (arr, 0, 1.0)
      val () = if deg >= 1 then RealArray.update (arr, 1, u) else ()
      val twoU = 2.0 * u
      fun lp k =
        if k > deg then ()
        else
          (RealArray.update (arr, k, twoU * RealArray.sub (arr, k - 1) - RealArray.sub (arr, k - 2));
           lp (k + 1))
      val () = lp 2
    in
      RealArray.vector arr
    end

  fun fit2d {xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector,
             weights : RealVector.vector option, degreeX : int, degreeY : int,
             xRange : (real * real) option, yRange : (real * real) option,
             limits : InterpLimits.t option} : fit2d_result =
    let
      val lim = resolveLimits limits
      val m = RealVector.length xs
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "ChebFit.fit2d: empty data")
        else if RealVector.length ys <> m orelse RealVector.length zs <> m then
          InterpError.fail (InterpError.InvalidInput, "ChebFit.fit2d: xs, ys, zs length mismatch")
        else if m > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "ChebFit.fit2d: node count exceeds maxNodes")
        else if degreeX < 0 orelse degreeY < 0 then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.fit2d: degrees must be non-negative")
        else if degreeX > #maxDegree lim orelse degreeY > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "ChebFit.fit2d: degree exceeds maxDegree")
        else ()
      val () = checkFiniteVec ("ChebFit.fit2d", "xs", xs)
      val () = checkFiniteVec ("ChebFit.fit2d", "ys", ys)
      val () = checkFiniteVec ("ChebFit.fit2d", "zs", zs)
      val ws = validateWeights ("ChebFit.fit2d", m, weights)
      val (xMin, xMax) = minMaxVec xs
      val (yMin, yMax) = minMaxVec ys
      val (xLo, xHi) = Option.getOpt (xRange, if xMin < xMax then (xMin, xMax) else (xMin - 1.0, xMax + 1.0))
      val (yLo, yHi) = Option.getOpt (yRange, if yMin < yMax then (yMin, yMax) else (yMin - 1.0, yMax + 1.0))
      val () =
        if not (Real.isFinite xLo) orelse not (Real.isFinite xHi)
           orelse not (Real.isFinite yLo) orelse not (Real.isFinite yHi) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.fit2d: non-finite range")
        else if xLo >= xHi orelse yLo >= yHi then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.fit2d: require xLo < xHi and yLo < yHi")
        else ()
      val nx = degreeX + 1
      val ny = degreeY + 1
      val nParams = nx * ny
      val () =
        if IntInf.> (IntInf.* (IntInf.fromInt m, IntInf.fromInt nParams), #maxCells lim) then
          InterpError.fail (InterpError.LimitExceeded, "ChebFit.fit2d: design matrix exceeds maxCells")
        else ()
      val aArr = RealArray.array (m * nParams, 0.0)
      val bArr = RealArray.array (m, 0.0)
      fun fill k =
        if k >= m then ()
        else
          let
            val wk = RealVector.sub (ws, k)
            val tx = evalChebBasis (degreeX, mapToUnit (xLo, xHi, RealVector.sub (xs, k)))
            val ty = evalChebBasis (degreeY, mapToUnit (yLo, yHi, RealVector.sub (ys, k)))
            fun lpI i =
              if i >= nx then ()
              else
                let val wti = wk * RealVector.sub (tx, i)
                    fun lpJ j =
                      if j >= ny then ()
                      else (RealArray.update (aArr, k * nParams + i * ny + j, wti * RealVector.sub (ty, j)); lpJ (j + 1))
                in lpJ 0; lpI (i + 1) end
          in
            lpI 0;
            RealArray.update (bArr, k, wk * RealVector.sub (zs, k));
            fill (k + 1)
          end
      val () = fill 0
      val {solution, ...} =
        Lapack.lstsq {rcond = SOME 1.0e~12}
          (Tensor.fromRealVector ([m, nParams], RealArray.vector aArr),
           Tensor.fromRealVector ([m], RealArray.vector bArr))
        handle TensorError.Error _ =>
                 InterpError.fail (InterpError.SingularSystem, "ChebFit.fit2d: least-squares solve failed")
      val poly = {coeffs = Tensor.fromRealVector ([nx, ny], Tensor.toRealVector solution),
                  xLo = xLo, xHi = xHi, yLo = yLo, yHi = yHi}
      fun calcRss (k, acc) =
        if k >= m then acc
        else
          let val r = RealVector.sub (ws, k) * (RealVector.sub (zs, k) - eval2d (poly, (RealVector.sub (xs, k), RealVector.sub (ys, k))))
          in calcRss (k + 1, acc + r * r) end
      val rss = calcRss (0, 0.0)
      val rms = Math.sqrt (rss / Real.fromInt (Int.max (1, m - nParams)))
    in
      {poly = poly, residualSumSq = rss, rmsResidual = rms}
    end

  fun deriv2d (p : poly2d, {dx : int, dy : int}) : poly2d =
    let
      val () =
        if dx < 0 orelse dy < 0 then
          InterpError.fail (InterpError.InvalidConfig, "ChebFit.deriv2d: derivative orders must be non-negative")
        else ()
      fun deriv1dTimes (c : RealVector.vector, lo : real, hi : real, times : int) : RealVector.vector =
        if times = 0 then c
        else deriv1dTimes (#coeffs (deriv1d {coeffs = c, a = lo, b = hi}), lo, hi, times - 1)
      val (degX, degY) = degrees2d p
      val nx0 = degX + 1
      val ny0 = degY + 1
      val flat0 = Tensor.toRealVector (#coeffs p)
      (* Differentiate along X (columns). *)
      val nx1 = Int.max (1, nx0 - dx)
      val midArr = RealArray.array (nx1 * ny0, 0.0)
      fun doCols j =
        if j >= ny0 then ()
        else
          let
            val col = RealVector.tabulate (nx0, fn i => RealVector.sub (flat0, i * ny0 + j))
            val dCol = deriv1dTimes (col, #xLo p, #xHi p, dx)
            fun cp i = if i >= nx1 then () else (RealArray.update (midArr, i * ny0 + j, RealVector.sub (dCol, i)); cp (i + 1))
          in cp 0; doCols (j + 1) end
      val () = doCols 0
      (* Differentiate along Y (rows). *)
      val ny1 = Int.max (1, ny0 - dy)
      val outArr = RealArray.array (nx1 * ny1, 0.0)
      fun doRows i =
        if i >= nx1 then ()
        else
          let
            val row = RealVector.tabulate (ny0, fn j => RealArray.sub (midArr, i * ny0 + j))
            val dRow = deriv1dTimes (row, #yLo p, #yHi p, dy)
            fun cp j = if j >= ny1 then () else (RealArray.update (outArr, i * ny1 + j, RealVector.sub (dRow, j)); cp (j + 1))
          in cp 0; doRows (i + 1) end
      val () = doRows 0
    in
      {coeffs = Tensor.fromRealVector ([nx1, ny1], RealArray.vector outArr),
       xLo = #xLo p, xHi = #xHi p, yLo = #yLo p, yHi = #yHi p}
    end

  fun grad2d (p : poly2d, pt : real * real) : real * real =
    (eval2d (deriv2d (p, {dx = 1, dy = 0}), pt),
     eval2d (deriv2d (p, {dx = 0, dy = 1}), pt))

  fun integrate2d (p : poly2d, {xLo : real, xHi : real, yLo : real, yHi : real}) : real =
    let
      val () =
        if not (Real.isFinite xLo) orelse not (Real.isFinite xHi)
           orelse not (Real.isFinite yLo) orelse not (Real.isFinite yHi) then
          InterpError.fail (InterpError.NonFiniteInput, "ChebFit.integrate2d: non-finite integration bounds")
        else ()
      val (degX, degY) = degrees2d p
      val nx = degX + 1
      val ny = degY + 1
      val cFlat = Tensor.toRealVector (#coeffs p)
      (* Integrate each row along Y, then integrate the resulting 1D Chebyshev series along X. *)
      val xCoeffs = RealVector.tabulate (nx, fn i =>
        let
          val row = RealVector.tabulate (ny, fn j => RealVector.sub (cFlat, i * ny + j))
          val py : poly1d = {coeffs = row, a = #yLo p, b = #yHi p}
        in
          integrate1d (py, yLo, yHi)
        end)
      val px : poly1d = {coeffs = xCoeffs, a = #xLo p, b = #xHi p}
    in
      integrate1d (px, xLo, xHi)
    end
end
