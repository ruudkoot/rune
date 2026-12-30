(* Statistical smoothing (`G10`, docs/plans/math/nag/stats-g.md, P8.M4):
   Reinsch `O(n)` banded-Cholesky cubic smoothing splines with exact Takahashi
   effective-df & GCV/LOOCV, Tukey compound running medians (`4253H`, `3RSSH`,
   twicing), and weighted PAVA isotonic regression.

   Implements: STATS_SMOOTH *)
structure StatsSmooth :> STATS_SMOOTH =
struct
  datatype smooth_criterion =
      SmoothLambda of real
    | SmoothDf of real
    | SmoothGcv
    | SmoothCv

  datatype smooth_spline_fit = SmoothSplineFit of {
    knots : RealVector.vector,     (* [m] strictly increasing *)
    aCoef : RealVector.vector,     (* [m] fitted values g(t_i) *)
    bCoef : RealVector.vector,     (* [m-1] linear coefs *)
    cCoef : RealVector.vector,     (* [m-1] quadratic coefs *)
    dCoef : RealVector.vector,     (* [m-1] cubic coefs *)
    leverage : RealVector.vector,  (* [m] exact hat diagonal S_{ii} *)
    df : real,
    lambda : real,                 (* penalty in original x scale *)
    gcv : real,
    cv : real,
    rss : real
  }

  datatype median_rule =
      Med3
    | Med3R
    | Med3RSSH
    | Med4253H
    | Med4253HTwice
    | Med3RSSHTwice
    | MedSpan of int

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- 1. Reinsch O(n) Banded-Cholesky Cubic Smoothing Spline + Exact Takahashi Banded Inverse ---- *)

  fun smoothSpline {
    limits : StatsLimits.t,
    x : RealVector.vector,
    y : RealVector.vector,
    weights : RealVector.vector option,
    criterion : smooth_criterion
  } : smooth_spline_fit =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val nOrig = RealVector.length x
        val () =
          if nOrig < 4 then
            StatsError.fail (StatsError.InsufficientData, "StatsSmooth.smoothSpline: requires at least 4 observations")
          else if RealVector.length y <> nOrig then
            StatsError.fail (StatsError.ShapeMismatch, "StatsSmooth.smoothSpline: x and y lengths mismatch")
          else if nOrig > #maxSamples limits then
            StatsError.fail (StatsError.LimitExceeded, "StatsSmooth.smoothSpline: n exceeds maxSamples")
          else if not (RealVector.all Real.isFinite x) orelse not (RealVector.all Real.isFinite y) then
            StatsError.fail (StatsError.NonFiniteInput, "StatsSmooth.smoothSpline: non-finite x or y")
          else ()
        val wOrig =
          case weights of
            NONE => RealVector.tabulate (nOrig, fn _ => 1.0)
          | SOME wv =>
              if RealVector.length wv <> nOrig then
                StatsError.fail (StatsError.ShapeMismatch, "StatsSmooth.smoothSpline: weights length mismatch")
              else if RealVector.all (fn w => Real.isFinite w andalso w > 0.0) wv then wv
              else StatsError.fail (StatsError.InvalidInput, "StatsSmooth.smoothSpline: weights must be finite and > 0")

        (* Sort by x and collapse duplicate x values into weighted means, tracking pure error SS. *)
        val order = Array.tabulate (nOrig, fn i => (RealVector.sub (x, i), RealVector.sub (y, i), RealVector.sub (wOrig, i)))
        val () = ArraySort.sortInPlace (fn ((x1, _, _), (x2, _, _)) => Real.compare (x1, x2)) order
        val xMin = #1 (Array.sub (order, 0))
        val xMax = #1 (Array.sub (order, nOrig - 1))
        val xSpan = xMax - xMin
        val () =
          if xSpan <= 1.0e~15 then
            StatsError.fail (StatsError.InvalidInput, "StatsSmooth.smoothSpline: x values are constant")
          else ()
        val mergeTol = 1.0e~12 * xSpan

        fun groupDups (i : int, acc : (real * real * real) list, pureRss : real)
            : (real * real * real) vector * real =
          if i >= nOrig then (Vector.fromList (List.rev acc), pureRss)
          else
            let
              val (x0, _, _) = Array.sub (order, i)
              fun scan (j, sw, swy, swy2) =
                if j < nOrig andalso #1 (Array.sub (order, j)) - x0 <= mergeTol then
                  let val (_, yj, wj) = Array.sub (order, j)
                  in scan (j + 1, sw + wj, swy + wj * yj, swy2 + wj * yj * yj) end
                else (j, sw, swy, swy2)
              val (jEnd, sw, swy, swy2) = scan (i, 0.0, 0.0, 0.0)
              val yBar = swy / sw
              val pureAdd = Real.max (0.0, swy2 - sw * yBar * yBar)
            in
              groupDups (jEnd, (x0, yBar, sw) :: acc, pureRss + pureAdd)
            end

        val (uniqVec, pureRss) = groupDups (0, [], 0.0)
        val m = Vector.length uniqVec
        val () =
          if m < 4 then
            StatsError.fail (StatsError.InsufficientData,
              "StatsSmooth.smoothSpline: requires at least 4 distinct x values")
          else ()
        val knots = RealVector.tabulate (m, fn i => #1 (Vector.sub (uniqVec, i)))
        val yU = RealVector.tabulate (m, fn i => #2 (Vector.sub (uniqVec, i)))
        val wU = RealVector.tabulate (m, fn i => #3 (Vector.sub (uniqVec, i)))
        val wInv = RealVector.map (fn w => 1.0 / w) wU

        (* Normalize knots u_i = (t_i - xMin) / xSpan in [0, 1] for scale-invariant conditioning.
           Note: int (g''(x))^2 dx = (1 / xSpan^3) int (g''(u))^2 du, so lambda_u = lambda_x / xSpan^3. *)
        val uKnots = RealVector.tabulate (m, fn i => (RealVector.sub (knots, i) - xMin) / xSpan)
        val h = RealVector.tabulate (m - 1, fn i => RealVector.sub (uKnots, i + 1) - RealVector.sub (uKnots, i))
        val invH = RealVector.map (fn hi => 1.0 / hi) h
        val mInt = m - 2 (* interior knots: dimension of pentadiagonal system *)

        (* Tridiagonal Q^T [mInt, m]: row j has qA[j]=1/h[j] at col j, qB[j]=-(1/h[j]+1/h[j+1]) at j+1, qC[j]=1/h[j+1] at j+2 *)
        val qA = RealVector.tabulate (mInt, fn j => RealVector.sub (invH, j))
        val qC = RealVector.tabulate (mInt, fn j => RealVector.sub (invH, j + 1))
        val qB = RealVector.tabulate (mInt, fn j => ~(RealVector.sub (qA, j) + RealVector.sub (qC, j)))

        (* Tridiagonal R [mInt, mInt]: r0[j] = (h[j]+h[j+1])/3, r1[j] = h[j+1]/6 *)
        val r0 = RealVector.tabulate (mInt, fn j => (RealVector.sub (h, j) + RealVector.sub (h, j + 1)) / 3.0)
        val r1 = RealVector.tabulate (mInt - 1, fn j => RealVector.sub (h, j + 1) / 6.0)

        (* Precompute pentadiagonal Q^T W^{-1} Q: p0[j], p1[j] (j < mInt-1), p2[j] (j < mInt-2) *)
        val p0 = RealVector.tabulate (mInt, fn j =>
          let val a = RealVector.sub (qA, j) val b = RealVector.sub (qB, j) val c = RealVector.sub (qC, j)
          in a * a * RealVector.sub (wInv, j)
             + b * b * RealVector.sub (wInv, j + 1)
             + c * c * RealVector.sub (wInv, j + 2) end)
        val p1 = RealVector.tabulate (mInt - 1, fn j =>
          RealVector.sub (qB, j) * RealVector.sub (qA, j + 1) * RealVector.sub (wInv, j + 1)
          + RealVector.sub (qC, j) * RealVector.sub (qB, j + 1) * RealVector.sub (wInv, j + 2))
        val p2 = RealVector.tabulate (Int.max (0, mInt - 2), fn j =>
          RealVector.sub (qC, j) * RealVector.sub (qA, j + 2) * RealVector.sub (wInv, j + 2))

        (* RHS = Q^T y *)
        val qty = RealVector.tabulate (mInt, fn j =>
          RealVector.sub (qA, j) * RealVector.sub (yU, j)
          + RealVector.sub (qB, j) * RealVector.sub (yU, j + 1)
          + RealVector.sub (qC, j) * RealVector.sub (yU, j + 2))

        val rM = Real.fromInt m
        val sumW = RealVector.foldl (op +) 0.0 wU

        (* Solve Reinsch pentadiagonal system at normalized penalty lamU >= 0 in O(m) with exact Takahashi trace! *)
        fun solveAt (lamU : real)
            : {gamma : RealVector.vector, fitted : RealVector.vector, lev : RealVector.vector,
               df : real, rss : real, gcv : real, cv : real} =
          let
            val l0 = RealArray.array (mInt, 0.0)
            val l1 = RealArray.array (mInt, 0.0)
            val l2 = RealArray.array (mInt, 0.0)
            (* Banded Cholesky: A = R + lamU * (Q^T W^{-1} Q) = L L^T *)
            fun cholLp j =
              if j >= mInt then ()
              else
                let
                  val d0 = RealVector.sub (r0, j) + lamU * RealVector.sub (p0, j)
                  val s1 = if j >= 1 then let val v = RealArray.sub (l1, j - 1) in v * v end else 0.0
                  val s2 = if j >= 2 then let val v = RealArray.sub (l2, j - 2) in v * v end else 0.0
                  val piv = Real.max (1.0e~30, d0 - s1 - s2)
                  val aj = Math.sqrt piv
                  val () = RealArray.update (l0, j, aj)
                  val () =
                    if j + 1 < mInt then
                      let
                        val d1 = RealVector.sub (r1, j) + lamU * RealVector.sub (p1, j)
                        val sub1 = if j >= 1 then RealArray.sub (l2, j - 1) * RealArray.sub (l1, j - 1) else 0.0
                      in RealArray.update (l1, j, (d1 - sub1) / aj) end
                    else ()
                  val () =
                    if j + 2 < mInt then
                      let val d2 = lamU * RealVector.sub (p2, j)
                      in RealArray.update (l2, j, d2 / aj) end
                    else ()
                in cholLp (j + 1) end
            val () = cholLp 0

            (* Forward solve L z = qty *)
            val zSol = RealArray.array (mInt, 0.0)
            fun fwdLp j =
              if j >= mInt then ()
              else
                let
                  val rhs = RealVector.sub (qty, j)
                            - (if j >= 1 then RealArray.sub (l1, j - 1) * RealArray.sub (zSol, j - 1) else 0.0)
                            - (if j >= 2 then RealArray.sub (l2, j - 2) * RealArray.sub (zSol, j - 2) else 0.0)
                in RealArray.update (zSol, j, rhs / RealArray.sub (l0, j)); fwdLp (j + 1) end
            val () = fwdLp 0

            (* Backward solve L^T gamma = z *)
            val gamArr = RealArray.array (mInt, 0.0)
            fun bwdLp j =
              if j < 0 then ()
              else
                let
                  val rhs = RealArray.sub (zSol, j)
                            - (if j + 1 < mInt then RealArray.sub (l1, j) * RealArray.sub (gamArr, j + 1) else 0.0)
                            - (if j + 2 < mInt then RealArray.sub (l2, j) * RealArray.sub (gamArr, j + 2) else 0.0)
                in RealArray.update (gamArr, j, rhs / RealArray.sub (l0, j)); bwdLp (j - 1) end
            val () = bwdLp (mInt - 1)
            val gamma = RealArray.vector gamArr

            (* Exact fitted values g = y - lamU * W^{-1} Q gamma *)
            val fitted = RealVector.tabulate (m, fn i =>
              let
                val qg0 = if i < mInt then RealVector.sub (qA, i) * RealVector.sub (gamma, i) else 0.0
                val qg1 = if i >= 1 andalso i - 1 < mInt then RealVector.sub (qB, i - 1) * RealVector.sub (gamma, i - 1) else 0.0
                val qg2 = if i >= 2 then RealVector.sub (qC, i - 2) * RealVector.sub (gamma, i - 2) else 0.0
              in RealVector.sub (yU, i) - lamU * RealVector.sub (wInv, i) * (qg0 + qg1 + qg2) end)

            (* Exact Takahashi banded-inverse recursion for central 5 diagonals of A^{-1} *)
            val inv0 = RealArray.array (mInt, 0.0)
            val inv1 = RealArray.array (mInt, 0.0)
            val inv2 = RealArray.array (mInt, 0.0)
            fun takLp j =
              if j < 0 then ()
              else
                let
                  val aj = RealArray.sub (l0, j)
                  val bj = RealArray.sub (l1, j)
                  val cj = RealArray.sub (l2, j)
                  val z2 =
                    if j + 2 < mInt then
                      ~(bj * RealArray.sub (inv1, j + 1) + cj * RealArray.sub (inv0, j + 2)) / aj
                    else 0.0
                  val () = RealArray.update (inv2, j, z2)
                  val z1 =
                    if j + 1 < mInt then
                      ~(bj * RealArray.sub (inv0, j + 1) + (if j + 2 < mInt then cj * RealArray.sub (inv1, j + 1) else 0.0)) / aj
                    else 0.0
                  val () = RealArray.update (inv1, j, z1)
                  val z0 = (1.0 / aj - bj * z1 - cj * z2) / aj
                  val () = RealArray.update (inv0, j, z0)
                in takLp (j - 1) end
            val () = takLp (mInt - 1)

            fun invAt (u : int, v : int) : real =
              let val (a, b) = if u <= v then (u, v) else (v, u)
                  val d = b - a
              in
                if d = 0 then RealArray.sub (inv0, a)
                else if d = 1 then RealArray.sub (inv1, a)
                else if d = 2 then RealArray.sub (inv2, a)
                else 0.0
              end

            (* Exact hat diagonals S_{ii} = 1 - lamU * w_i^{-1} * (Q A^{-1} Q^T)_{ii} *)
            val lev = RealVector.tabulate (m, fn i =>
              let
                val c0 = if i >= 2 then SOME (i - 2, RealVector.sub (qC, i - 2)) else NONE
                val c1 = if i >= 1 andalso i - 1 < mInt then SOME (i - 1, RealVector.sub (qB, i - 1)) else NONE
                val c2 = if i < mInt then SOME (i, RealVector.sub (qA, i)) else NONE
                val terms = List.mapPartial (fn x => x) [c0, c1, c2]
                val quad =
                  List.foldl (fn ((u, qu), acc) =>
                    List.foldl (fn ((v, qv), a) => a + qu * qv * invAt (u, v)) acc terms) 0.0 terms
                val s = 1.0 - lamU * RealVector.sub (wInv, i) * quad
              in if s < 0.0 then 0.0 else if s > 1.0 then 1.0 else s end)

            val dfVal = RealVector.foldl (op +) 0.0 lev
            val rssU =
              let
                fun lp (i, acc) =
                  if i >= m then acc
                  else
                    let val r = RealVector.sub (yU, i) - RealVector.sub (fitted, i)
                    in lp (i + 1, acc + RealVector.sub (wU, i) * r * r) end
              in lp (0, 0.0) end
            val rssTot = rssU + pureRss
            val denom = 1.0 - dfVal / rM
            val gcvVal =
              if denom <= 1.0e~10 then Real.posInf
              else (rssTot / sumW) / (denom * denom)
            val cvVal =
              let
                fun lp (i, acc) =
                  if i >= m then acc / sumW
                  else
                    let
                      val r = RealVector.sub (yU, i) - RealVector.sub (fitted, i)
                      val d = 1.0 - RealVector.sub (lev, i)
                    in
                      if d <= 1.0e~10 then Real.posInf
                      else lp (i + 1, acc + RealVector.sub (wU, i) * (r / d) * (r / d))
                    end
              in lp (0, 0.0) end
          in
            {gamma = gamma, fitted = fitted, lev = lev, df = dfVal, rss = rssTot, gcv = gcvVal, cv = cvVal}
          end

        val xSpan3 = xSpan * xSpan * xSpan
        val lamUChosen : real =
          case criterion of
            SmoothLambda lamX =>
              if not (Real.isFinite lamX) orelse lamX < 0.0 then
                StatsError.fail (StatsError.InvalidConfig, "StatsSmooth.smoothSpline: lambda must be finite and >= 0")
              else lamX / xSpan3
          | SmoothDf targetDf =>
              let
                val () =
                  if not (Real.isFinite targetDf) orelse targetDf <= 2.0 orelse targetDf > rM then
                    StatsError.fail (StatsError.InvalidConfig,
                      "StatsSmooth.smoothSpline: target df must lie in (2, nUnique]")
                  else ()
              in
                if targetDf >= rM - 1.0e~9 then 0.0
                else
                  let
                    fun dfErr logL = #df (solveAt (Math.exp logL)) - targetDf
                    (* Expand log-lambda bracket until df(lo) >= target >= df(hi) *)
                    fun findLo (lo, k) =
                      if dfErr lo >= 0.0 orelse k >= 30 then lo else findLo (lo - 4.0, k + 1)
                    fun findHi (hi, k) =
                      if dfErr hi <= 0.0 orelse k >= 30 then hi else findHi (hi + 4.0, k + 1)
                    val loB = findLo (~12.0, 0)
                    val hiB = findHi (12.0, 0)
                    val rootLog =
                      #root (Optimize.brent {f = dfErr, a = loB, b = hiB, tol = 1.0e~9, maxIter = 80})
                      handle MathError.Error _ => 0.5 * (loB + hiB)
                  in Math.exp rootLog end
              end
          | SmoothGcv =>
              let
                (* Coarse grid scan over log10(lamU) in [-14, 10] followed by Brent minimization around best *)
                val nGrid = 49
                fun scan (i, bestLog, bestVal) =
                  if i >= nGrid then (bestLog, bestVal)
                  else
                    let
                      val logL = ~32.0 + Real.fromInt i * (55.0 / Real.fromInt (nGrid - 1))
                      val v = #gcv (solveAt (Math.exp logL))
                    in if v < bestVal then scan (i + 1, logL, v) else scan (i + 1, bestLog, bestVal) end
                val (cLog, _) = scan (0, 0.0, Real.posInf)
                val opt = Optimize.brentMin {
                  f = fn ll => #gcv (solveAt (Math.exp ll)),
                  a = cLog - 2.0,
                  b = cLog + 2.0,
                  tol = 1.0e~7,
                  maxIter = 60
                }
              in Math.exp (#argMin opt) end
          | SmoothCv =>
              let
                val nGrid = 49
                fun scan (i, bestLog, bestVal) =
                  if i >= nGrid then (bestLog, bestVal)
                  else
                    let
                      val logL = ~32.0 + Real.fromInt i * (55.0 / Real.fromInt (nGrid - 1))
                      val v = #cv (solveAt (Math.exp logL))
                    in if v < bestVal then scan (i + 1, logL, v) else scan (i + 1, bestLog, bestVal) end
                val (cLog, _) = scan (0, 0.0, Real.posInf)
                val opt = Optimize.brentMin {
                  f = fn ll => #cv (solveAt (Math.exp ll)),
                  a = cLog - 2.0,
                  b = cLog + 2.0,
                  tol = 1.0e~7,
                  maxIter = 60
                }
              in Math.exp (#argMin opt) end

        val sol = solveAt lamUChosen
        (* Convert second derivatives gamma_u to original x scale: gamma_x = gamma_u / xSpan^2 *)
        val invSpan2 = 1.0 / (xSpan * xSpan)
        val gamX = RealVector.tabulate (m, fn i =>
          if i = 0 orelse i = m - 1 then 0.0
          else RealVector.sub (#gamma sol, i - 1) * invSpan2)
        val aCoef = #fitted sol
        val bCoef = RealVector.tabulate (m - 1, fn i =>
          let
            val hi = RealVector.sub (knots, i + 1) - RealVector.sub (knots, i)
            val gi = RealVector.sub (aCoef, i)
            val gi1 = RealVector.sub (aCoef, i + 1)
            val s0 = RealVector.sub (gamX, i)
            val s1 = RealVector.sub (gamX, i + 1)
          in (gi1 - gi) / hi - hi * (2.0 * s0 + s1) / 6.0 end)
        val cCoef = RealVector.tabulate (m - 1, fn i => 0.5 * RealVector.sub (gamX, i))
        val dCoef = RealVector.tabulate (m - 1, fn i =>
          let val hi = RealVector.sub (knots, i + 1) - RealVector.sub (knots, i)
          in (RealVector.sub (gamX, i + 1) - RealVector.sub (gamX, i)) / (6.0 * hi) end)
      in
        SmoothSplineFit {
          knots = knots,
          aCoef = aCoef,
          bCoef = bCoef,
          cCoef = cCoef,
          dCoef = dCoef,
          leverage = #lev sol,
          df = #df sol,
          lambda = lamUChosen * xSpan3,
          gcv = #gcv sol,
          cv = #cv sol,
          rss = #rss sol
        }
      end)

  fun findInterval (knots : RealVector.vector, x : real) : int =
    let
      val m = RealVector.length knots
      fun bs (lo, hi) =
        if hi - lo <= 1 then lo
        else
          let val mid = (lo + hi) div 2
          in if x < RealVector.sub (knots, mid) then bs (lo, mid) else bs (mid, hi) end
    in bs (0, m - 1) end

  fun evalPiece (SmoothSplineFit f, xq : real, order : int) : real =
    let
      val knots = #knots f
      val m = RealVector.length knots
      val t0 = RealVector.sub (knots, 0)
      val tLast = RealVector.sub (knots, m - 1)
    in
      if xq < t0 then
        let
          val slope0 = RealVector.sub (#bCoef f, 0)
        in
          case order of
            0 => RealVector.sub (#aCoef f, 0) + slope0 * (xq - t0)
          | 1 => slope0
          | _ => 0.0
        end
      else if xq > tLast then
        let
          val last = m - 2
          val hL = tLast - RealVector.sub (knots, last)
          val slopeEnd = RealVector.sub (#bCoef f, last)
                         + 2.0 * RealVector.sub (#cCoef f, last) * hL
                         + 3.0 * RealVector.sub (#dCoef f, last) * hL * hL
        in
          case order of
            0 => RealVector.sub (#aCoef f, m - 1) + slopeEnd * (xq - tLast)
          | 1 => slopeEnd
          | _ => 0.0
        end
      else
        let
          val i = findInterval (knots, xq)
          val dx = xq - RealVector.sub (knots, i)
          val a = RealVector.sub (#aCoef f, i)
          val b = RealVector.sub (#bCoef f, i)
          val c = RealVector.sub (#cCoef f, i)
          val d = RealVector.sub (#dCoef f, i)
        in
          case order of
            0 => a + dx * (b + dx * (c + dx * d))
          | 1 => b + dx * (2.0 * c + 3.0 * d * dx)
          | 2 => 2.0 * c + 6.0 * d * dx
          | 3 => 6.0 * d
          | _ => 0.0
        end
    end

  fun derivSmoothSpline fit {xNew : RealVector.vector, order : int} : RealVector.vector =
    translateBoundary (fn () =>
      let
        val () =
          if order < 0 orelse order > 3 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSmooth.derivSmoothSpline: order must be 0, 1, 2, or 3")
          else if RealVector.all Real.isFinite xNew then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StatsSmooth.derivSmoothSpline: non-finite xNew")
      in
        RealVector.map (fn xq => evalPiece (fit, xq, order)) xNew
      end)

  fun evalSmoothSpline fit xNew = derivSmoothSpline fit {xNew = xNew, order = 0}

  fun smoothSplineSummary (SmoothSplineFit f) = {
    knots = #knots f,
    fitted = #aCoef f,
    leverage = #leverage f,
    df = #df f,
    lambda = #lambda f,
    gcv = #gcv f,
    cv = #cv f,
    rss = #rss f
  }

  (* ---- 2. Tukey Compound Running Medians (`G10CA`) ---- *)

  fun med3Val (a : real, b : real, c : real) : real =
    if a <= b then
      if b <= c then b else if a <= c then c else a
    else
      if a <= c then a else if b <= c then c else b

  fun medOddWindow (y : RealVector.vector, k : int) : RealVector.vector =
    let
      val n = RealVector.length y
      val half = k div 2
      val buf = Array.array (k, 0.0)
    in
      RealVector.tabulate (n, fn i =>
        let
          fun fill j =
            if j >= k then ()
            else
              let val idx = Int.max (0, Int.min (n - 1, i - half + j))
              in Array.update (buf, j, RealVector.sub (y, idx)); fill (j + 1) end
          val () = fill 0
          val () = ArraySort.sortInPlace Real.compare buf
        in Array.sub (buf, half) end)
    end

  (* Tukey end-point extrapolation for span-3 running median *)
  fun pass3 (y : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length y
    in
      if n < 3 then y
      else
        let
          val mid = RealVector.tabulate (n, fn i =>
            if i = 0 orelse i = n - 1 then RealVector.sub (y, i)
            else med3Val (RealVector.sub (y, i - 1), RealVector.sub (y, i), RealVector.sub (y, i + 1)))
          val z0 = med3Val (RealVector.sub (y, 0), RealVector.sub (mid, 1), 3.0 * RealVector.sub (mid, 1) - 2.0 * RealVector.sub (mid, 2))
          val zn = med3Val (RealVector.sub (y, n - 1), RealVector.sub (mid, n - 2), 3.0 * RealVector.sub (mid, n - 2) - 2.0 * RealVector.sub (mid, n - 3))
        in
          RealVector.tabulate (n, fn i => if i = 0 then z0 else if i = n - 1 then zn else RealVector.sub (mid, i))
        end
    end

  fun vecApproxEq (a : RealVector.vector, b : RealVector.vector) : bool =
    let
      val n = RealVector.length a
      fun lp i =
        if i >= n then true
        else if Real.abs (RealVector.sub (a, i) - RealVector.sub (b, i)) <= 1.0e~13 then lp (i + 1)
        else false
    in lp 0 end

  fun pass3R (y : RealVector.vector) : RealVector.vector =
    let
      fun lp (cur, it) =
        if it >= 100 then cur
        else
          let val nxt = pass3 cur
          in if vecApproxEq (cur, nxt) then nxt else lp (nxt, it + 1) end
    in lp (y, 0) end

  (* Tukey splitting of flat pairs of length 2 followed by 3R *)
  fun passS (y : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length y
    in
      if n < 6 then y
      else
        let
          val arr = RealArray.tabulate (n, fn i => RealVector.sub (y, i))
          fun scan i =
            if i > n - 4 then ()
            else
              let
                val yi = RealArray.sub (arr, i)
                val yi1 = RealArray.sub (arr, i + 1)
                val ym1 = RealArray.sub (arr, i - 1)
                val ym2 = RealArray.sub (arr, i - 2)
                val yp2 = RealArray.sub (arr, i + 2)
                val yp3 = RealArray.sub (arr, i + 3)
              in
                if Real.== (yi, yi1)
                   andalso ((ym1 < yi andalso yp2 < yi) orelse (ym1 > yi andalso yp2 > yi)) then (
                  RealArray.update (arr, i, med3Val (yi, ym1, 3.0 * ym1 - 2.0 * ym2));
                  RealArray.update (arr, i + 1, med3Val (yi1, yp2, 3.0 * yp2 - 2.0 * yp3));
                  scan (i + 2)
                ) else scan (i + 1)
              end
          val () = scan 2
        in pass3R (RealArray.vector arr) end
    end

  (* Running median of span 4 followed by recentering span 2 (Velleman 42) *)
  fun pass42 (y : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length y
    in
      if n < 4 then y
      else
        let
          fun med4 (a, b, c, d) =
            let val arr = Array.fromList [a, b, c, d]
                val () = ArraySort.sortInPlace Real.compare arr
            in 0.5 * (Array.sub (arr, 1) + Array.sub (arr, 2)) end
          (* Span-4 medians centered at half-integers 0.5, 1.5, ..., n-1.5 (length n+1 with endpoints) *)
          val m4 = RealVector.tabulate (n + 1, fn i =>
            if i = 0 then RealVector.sub (y, 0)
            else if i = 1 then 0.5 * (RealVector.sub (y, 0) + RealVector.sub (y, 1))
            else if i = n - 1 then 0.5 * (RealVector.sub (y, n - 2) + RealVector.sub (y, n - 1))
            else if i = n then RealVector.sub (y, n - 1)
            else med4 (RealVector.sub (y, i - 2), RealVector.sub (y, i - 1), RealVector.sub (y, i), RealVector.sub (y, i + 1)))
        in
          RealVector.tabulate (n, fn i =>
            if i = 0 then RealVector.sub (y, 0)
            else if i = n - 1 then RealVector.sub (y, n - 1)
            else 0.5 * (RealVector.sub (m4, i) + RealVector.sub (m4, i + 1)))
        end
    end

  (* Running median of span 5 with reduced span-3 at index 1 and n-2 *)
  fun pass5 (y : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length y
    in
      if n < 5 then pass3 y
      else
        let val buf = Array.array (5, 0.0)
        in
          RealVector.tabulate (n, fn i =>
            if i = 0 orelse i = n - 1 then RealVector.sub (y, i)
            else if i = 1 orelse i = n - 2 then
              med3Val (RealVector.sub (y, i - 1), RealVector.sub (y, i), RealVector.sub (y, i + 1))
            else (
              Array.update (buf, 0, RealVector.sub (y, i - 2));
              Array.update (buf, 1, RealVector.sub (y, i - 1));
              Array.update (buf, 2, RealVector.sub (y, i));
              Array.update (buf, 3, RealVector.sub (y, i + 1));
              Array.update (buf, 4, RealVector.sub (y, i + 2));
              ArraySort.sortInPlace Real.compare buf;
              Array.sub (buf, 2)
            ))
        end
    end

  (* Hanning linear smoother: 0.25 * y[i-1] + 0.5 * y[i] + 0.25 * y[i+1] *)
  fun passH (y : RealVector.vector) : RealVector.vector =
    let val n = RealVector.length y
    in
      if n < 3 then y
      else RealVector.tabulate (n, fn i =>
        if i = 0 orelse i = n - 1 then RealVector.sub (y, i)
        else 0.25 * RealVector.sub (y, i - 1) + 0.5 * RealVector.sub (y, i) + 0.25 * RealVector.sub (y, i + 1))
    end

  fun twice (smoother : RealVector.vector -> RealVector.vector) (y : RealVector.vector) : RealVector.vector =
    let
      val s1 = smoother y
      val rough1 = RealVector.tabulate (RealVector.length y, fn i => RealVector.sub (y, i) - RealVector.sub (s1, i))
      val s2 = smoother rough1
    in
      RealVector.tabulate (RealVector.length y, fn i => RealVector.sub (s1, i) + RealVector.sub (s2, i))
    end

  fun runningMedian (rule : median_rule) (y : RealVector.vector) =
    translateBoundary (fn () =>
      let
        val n = RealVector.length y
        val () =
          if n < 1 then StatsError.fail (StatsError.EmptyData, "StatsSmooth.runningMedian: empty series")
          else if RealVector.all Real.isFinite y then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StatsSmooth.runningMedian: non-finite values")
        fun apply4253H v = passH (pass3 (pass5 (pass42 v)))
        fun apply3RSSH v = passH (passS (passS (pass3R v)))
        val sm =
          case rule of
            Med3 => pass3 y
          | Med3R => pass3R y
          | Med3RSSH => apply3RSSH y
          | Med4253H => apply4253H y
          | Med4253HTwice => twice apply4253H y
          | Med3RSSHTwice => twice apply3RSSH y
          | MedSpan k =>
              if k < 3 orelse k mod 2 = 0 then
                StatsError.fail (StatsError.InvalidConfig, "StatsSmooth.runningMedian: MedSpan k must be odd >= 3")
              else medOddWindow (y, k)
        val rough = RealVector.tabulate (n, fn i => RealVector.sub (y, i) - RealVector.sub (sm, i))
      in {smooth = sm, rough = rough} end)

  (* ---- 3. Weighted O(n) PAVA Isotonic Regression (`G10ZA`) ---- *)

  fun isotonic {
    x : RealVector.vector,
    y : RealVector.vector,
    weights : RealVector.vector option,
    increasing : bool
  } =
    translateBoundary (fn () =>
      let
        val n = RealVector.length x
        val () =
          if n < 1 then StatsError.fail (StatsError.EmptyData, "StatsSmooth.isotonic: empty input")
          else if RealVector.length y <> n then
            StatsError.fail (StatsError.ShapeMismatch, "StatsSmooth.isotonic: x and y length mismatch")
          else if not (RealVector.all Real.isFinite x) orelse not (RealVector.all Real.isFinite y) then
            StatsError.fail (StatsError.NonFiniteInput, "StatsSmooth.isotonic: non-finite input")
          else ()
        val wv =
          case weights of
            NONE => RealVector.tabulate (n, fn _ => 1.0)
          | SOME w =>
              if RealVector.length w <> n then
                StatsError.fail (StatsError.ShapeMismatch, "StatsSmooth.isotonic: weights length mismatch")
              else if RealVector.all (fn v => Real.isFinite v andalso v > 0.0) w then w
              else StatsError.fail (StatsError.InvalidInput, "StatsSmooth.isotonic: weights must be finite and > 0")
        val sign = if increasing then 1.0 else ~1.0
        val items = Array.tabulate (n, fn i => (RealVector.sub (x, i), sign * RealVector.sub (y, i), RealVector.sub (wv, i), i))
        val () = ArraySort.sortInPlace (fn ((x1, _, _, i1), (x2, _, _, i2)) =>
          case Real.compare (x1, x2) of EQUAL => Int.compare (i1, i2) | ord => ord) items

        (* Group ties in x into initial blocks (startIdx, endIdx, sumW, sumWY), then run O(n) stack PAVA *)
        fun buildBlocks (i : int, stack : (int * int * real * real) list) : (int * int * real * real) list =
          if i >= n then List.rev stack
          else
            let
              val x0 = #1 (Array.sub (items, i))
              fun tieScan (j, sw, swy) =
                if j < n andalso Real.== (#1 (Array.sub (items, j)), x0) then
                  let val (_, yj, wj, _) = Array.sub (items, j)
                  in tieScan (j + 1, sw + wj, swy + wj * yj) end
                else (j, sw, swy)
              val (jEnd, sw, swy) = tieScan (i, 0.0, 0.0)
              fun pool (blk as (s, e, w, wy), st) =
                case st of
                  [] => [blk]
                | (ps, pe, pw, pwy) :: rest =>
                    if pwy / pw > wy / w then pool ((ps, e, pw + w, pwy + wy), rest)
                    else blk :: st
            in
              buildBlocks (jEnd, pool ((i, jEnd - 1, sw, swy), stack))
            end

        val blocks = buildBlocks (0, [])
        val fitSortedArr = RealArray.array (n, 0.0)
        val fitOrigArr = RealArray.array (n, 0.0)
        val () =
          List.app (fn (s, e, sw, swy) =>
            let
              val valFit = sign * (swy / sw)
              fun fill k =
                if k > e then ()
                else (
                  RealArray.update (fitSortedArr, k, valFit);
                  RealArray.update (fitOrigArr, #4 (Array.sub (items, k)), valFit);
                  fill (k + 1)
                )
            in fill s end) blocks
        val xSorted = RealVector.tabulate (n, fn i => #1 (Array.sub (items, i)))
        val yFitted = RealArray.vector fitSortedArr
        val yFittedOrig = RealArray.vector fitOrigArr
        val rss =
          let
            fun lp (i, acc) =
              if i >= n then acc
              else
                let val d = RealVector.sub (y, i) - RealVector.sub (yFittedOrig, i)
                in lp (i + 1, acc + RealVector.sub (wv, i) * d * d) end
          in lp (0, 0.0) end
      in
        {
          xSorted = xSorted,
          yFitted = yFitted,
          yFittedOriginalOrder = yFittedOrig,
          rss = rss
        }
      end)
end
