(* Inferential linear regression (`OLS`/`WLS`/`GLS`), classical and sandwich
   covariances (`HC0`--`HC4`, Newey-West HAC, 1-/2-way Cluster, Driscoll-Kraay),
   regression diagnostics and specification tests, robust M/MM estimators, and
   Portnoy-Koenker Frisch-Newton quantile regression.

   Implements: REGRESSION *)
structure Regression :> REGRESSION =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas

  datatype cov_type =
      CovClassical
    | CovHC0
    | CovHC1
    | CovHC2
    | CovHC3
    | CovHC4
    | CovHAC of {maxLag : int option, kernel : string}
    | CovCluster1 of Tensor.i64
    | CovCluster2 of Tensor.i64 * Tensor.i64
    | CovDriscollKraay of {timeIdx : Tensor.i64, maxLag : int option}

  datatype robust_norm =
      NormHuber of real
    | NormTukey of real
    | NormAndrews of real
    | NormHampel of real * real * real

  type coef_row = {
    name : string,
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    aliased : bool
  }

  type ols_fit = {
    n : int,
    nEff : int,
    p : int,
    rank : int,
    hasIntercept : bool,
    isGls : bool,
    logDetSigma : real,
    weights : RealVector.vector option,
    onesW : RealVector.vector option,
    xOrig : RealVector.vector,
    yOrig : RealVector.vector,
    xUsed : RealVector.vector,
    yUsed : RealVector.vector,
    featureNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    bMat : RealVector.vector,
    fitted : RealVector.vector,
    resid : RealVector.vector,
    residUsed : RealVector.vector,
    leverage : RealVector.vector,
    rss : real,
    tss : real,
    sigma : real,
    alpha : real,
    covType : cov_type,
    cov : RealVector.vector
  }

  type robust_fit = {
    n : int,
    p : int,
    rank : int,
    featureNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    cov : RealVector.vector,
    alpha : real
  }

  type quantile_fit = {
    n : int,
    p : int,
    rank : int,
    tau : real,
    featureNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    cov : RealVector.vector,
    alpha : real,
    dualityGap : real
  }

  val lim = StatsLimits.default
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val ln2Pi = Math.ln (2.0 * Math.pi)
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val madNormConst = StatsInternal.madNormConst

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- Input Validation Helpers ---- *)

  fun checkAlpha (name : string, alpha : real) : unit =
    if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse alpha >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must lie in (0, 1)")
    else ()

  fun checkFiniteVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains NaN or Inf")
        else loop (i + 1)
    in
      loop 0
    end

  fun checkDesignAndY (x : T.f64, y : T.f64, featOpt : string vector option)
    : int * int * RealVector.vector * RealVector.vector * string vector =
    let
      val xShp = T.shape x
      val yShp = T.shape y
      val (n, p) =
        case xShp of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "x must be a 2-D [n, p] tensor")
      val ny =
        case yShp of
          [r] => r
        | _ => StatsError.fail (StatsError.ShapeMismatch, "y must be a 1-D [n] tensor")
      val () =
        if n <= 0 orelse p <= 0 then
          StatsError.fail (StatsError.EmptyData, "x and y must be non-empty")
        else if n <> ny then
          StatsError.fail (StatsError.ShapeMismatch, "x row count and y length do not match")
        else if n > #maxSamples lim then
          StatsError.fail (StatsError.LimitExceeded, "sample count exceeds maxSamples limit")
        else if p > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "feature count exceeds maxFeatures limit")
        else ()
      val xv = T.toRealVector x
      val yv = T.toRealVector y
      val () = checkFiniteVec ("x", xv)
      val () = checkFiniteVec ("y", yv)
      val fNames =
        case featOpt of
          NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
        | SOME fnms =>
            if Vector.length fnms <> p then
              StatsError.fail (StatsError.ShapeMismatch, "featureNames length must match number of columns p")
            else fnms
    in
      (n, p, xv, yv, fNames)
    end

  fun checkI64Vec (name : string, n : int, t : T.i64) : Int64.int vector =
    case T.shape t of
      [r] =>
        if r <> n then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " length must match sample count n")
        else T.toVector t
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] i64 tensor")

  (* ---- Double-Double Arithmetic (106-bit IEEE 754 Binary64 Pairs) ---- *)

  val ddSplitConst = 134217729.0 (* 2^27 + 1 *)
  val ddScaleUp = Math.pow (2.0, 100.0)
  val ddScaleDn = Math.pow (2.0, ~100.0)

  fun twoSum (a : real, b : real) : real * real =
    let
      val s = a + b
      val v = s - a
    in
      (s, (a - (s - v)) + (b - v))
    end

  fun quickTwoSum (a : real, b : real) : real * real =
    let val s = a + b
    in (s, b - (s - a)) end

  fun twoProdCore (a : real, b : real) : real * real =
    let
      val p = a * b
      val ca = ddSplitConst * a
      val ah = ca - (ca - a)
      val al = a - ah
      val cb = ddSplitConst * b
      val bh = cb - (cb - b)
      val bl = b - bh
    in
      (p, ((ah * bh - p) + ah * bl + al * bh) + al * bl)
    end

  fun twoProd (a : real, b : real) : real * real =
    let
      val aa = Real.abs a
      val ab = Real.abs b
    in
      if aa <= 1.0e290 andalso ab <= 1.0e290 then twoProdCore (a, b)
      else if aa > 1.0e290 andalso ab <= 1.0e250 then twoProdCore (a * ddScaleDn, b * ddScaleUp)
      else if ab > 1.0e290 andalso aa <= 1.0e250 then twoProdCore (a * ddScaleUp, b * ddScaleDn)
      else (a * b, 0.0)
    end

  fun ddAdd ((ah, al), (bh, bl)) : real * real =
    let
      val (sh, sl) = twoSum (ah, bh)
      val (th, tl) = twoSum (al, bl)
      val (vh, vl) = quickTwoSum (sh, sl + th)
    in
      quickTwoSum (vh, vl + tl)
    end

  fun ddSub (a, (bh : real, bl : real)) : real * real =
    ddAdd (a, (~bh, ~bl))

  fun ddMul ((ah, al), (bh, bl)) : real * real =
    let val (ph, pl) = twoProd (ah, bh)
    in quickTwoSum (ph, pl + ah * bl + al * bh) end

  fun ddDiv ((ah, al), (bh, bl)) : real * real =
    if Real.abs bh > 1.0e290 then
      ddDiv ((ah * ddScaleDn, al * ddScaleDn), (bh * ddScaleDn, bl * ddScaleDn))
    else if Real.abs bh < 1.0e~290 andalso not (Real.== (bh, 0.0)) then
      ddDiv ((ah * ddScaleUp, al * ddScaleUp), (bh * ddScaleUp, bl * ddScaleUp))
    else
      let
        val q1 = ah / bh
        val r1 = ddSub ((ah, al), ddMul ((q1, 0.0), (bh, bl)))
        val q2 = #1 r1 / bh
        val r2 = ddSub (r1, ddMul ((q2, 0.0), (bh, bl)))
        val q3 = #1 r2 / bh
        val (s, e) = quickTwoSum (q1, q2)
      in
        ddAdd ((s, e), (q3, 0.0))
      end

  fun ddSqrt (ah : real, al : real) : real * real =
    if Real.<= (ah, 0.0) then (0.0, 0.0)
    else
      let
        val x0 = Math.sqrt ah
        val x2 = ddMul ((x0, 0.0), (x0, 0.0))
        val diff = ddSub ((ah, al), x2)
        val dx = ddDiv (diff, (2.0 * x0, 0.0))
      in
        quickTwoSum (x0, #1 dx)
      end

  (* ---- Rank-Revealing Column-Pivoted QR Core ---- *)

  type qr_solution = {
    rank : int,
    perm : int vector,
    aliased : bool vector,
    beta : RealVector.vector,
    bMat : RealVector.vector,
    leverage : RealVector.vector,
    fitted : RealVector.vector,
    resid : RealVector.vector,
    rss : real
  }

  (* Double-double column-equilibrated, column-pivoted Householder QR for
     high-precision OLS (certifying NIST Norris/Pontius/Longley/Filip/Wampler1). *)
  fun solveQrDD (n : int, p : int, xv : RealVector.vector, yv : RealVector.vector) : qr_solution =
    let
      val maxY = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 yv
      val yScale = if Real.== (maxY, 0.0) then 1.0 else maxY
      val colScale = RealVector.tabulate (p, fn j =>
        let
          fun loop (i, mx) =
            if i >= n then mx
            else loop (i + 1, Real.max (mx, Real.abs (RealVector.sub (xv, i * p + j))))
          val mx = loop (0, 0.0)
        in
          if Real.== (mx, 0.0) then 0.0 else mx
        end)

      val ah = RealArray.array (n * p, 0.0)
      val al = RealArray.array (n * p, 0.0)
      val () =
        let
          fun fillI i =
            if i >= n then ()
            else
              let
                fun fillJ j =
                  if j >= p then ()
                  else
                    let
                      val cs = RealVector.sub (colScale, j)
                      val (vh, vl) =
                        if Real.== (cs, 0.0) then (0.0, 0.0)
                        else ddDiv ((RealVector.sub (xv, i * p + j), 0.0), (cs, 0.0))
                    in
                      RealArray.update (ah, i * p + j, vh);
                      RealArray.update (al, i * p + j, vl);
                      fillJ (j + 1)
                    end
              in
                fillJ 0; fillI (i + 1)
              end
        in
          fillI 0
        end

      val yh = RealArray.array (n, 0.0)
      val yl = RealArray.array (n, 0.0)
      val () =
        let
          fun fill i =
            if i >= n then ()
            else
              let val (vh, vl) = ddDiv ((RealVector.sub (yv, i), 0.0), (yScale, 0.0))
              in
                RealArray.update (yh, i, vh);
                RealArray.update (yl, i, vl);
                fill (i + 1)
              end
        in
          fill 0
        end

      fun getA (i, j) = (RealArray.sub (ah, i * p + j), RealArray.sub (al, i * p + j))
      fun setA (i, j, (h, l)) =
        (RealArray.update (ah, i * p + j, h); RealArray.update (al, i * p + j, l))

      val perm = Array.tabulate (p, fn j => j)
      val kMax = Int.min (n, p)
      val v0H = RealArray.array (kMax, 0.0)
      val v0L = RealArray.array (kMax, 0.0)
      val bDenH = RealArray.array (kMax, 0.0)
      val bDenL = RealArray.array (kMax, 0.0)

      fun swapCols (c1, c2) =
        if c1 = c2 then ()
        else
          let
            val t = Array.sub (perm, c1)
            val () = (Array.update (perm, c1, Array.sub (perm, c2)); Array.update (perm, c2, t))
            fun sw i =
              if i >= n then ()
              else
                let val tmp = getA (i, c1)
                in setA (i, c1, getA (i, c2)); setA (i, c2, tmp); sw (i + 1) end
          in
            sw 0
          end

      fun colNormSq (startR, c) =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else let val v = getA (i, c) in loop (i + 1, ddAdd (acc, ddMul (v, v))) end
        in
          loop (startR, (0.0, 0.0))
        end

      fun step k =
        if k >= kMax then ()
        else
          let
            fun findPiv (j, bestJ, bestN) =
              if j >= p then bestJ
              else
                let val nj = #1 (colNormSq (k, j))
                in if nj > bestN then findPiv (j + 1, j, nj) else findPiv (j + 1, bestJ, bestN) end
            val piv = findPiv (k + 1, k, #1 (colNormSq (k, k)))
            val () = swapCols (k, piv)
            val normSq = colNormSq (k, k)
            val norm = ddSqrt normSq
          in
            if Real.== (#1 norm, 0.0) then step (k + 1)
            else
              let
                val x0 = getA (k, k)
                val alpha = if #1 x0 >= 0.0 then (~(#1 norm), ~(#2 norm)) else norm
                val v0 = ddSub (x0, alpha)
                val v0Sq = ddMul (v0, v0)
                fun tailSq (i, acc) =
                  if i >= n then acc
                  else let val v = getA (i, k) in tailSq (i + 1, ddAdd (acc, ddMul (v, v))) end
                val betaDen = ddAdd (v0Sq, tailSq (k + 1, (0.0, 0.0)))
              in
                if Real.== (#1 betaDen, 0.0) then step (k + 1)
                else
                  let
                    val () = setA (k, k, alpha)
                    val () = (RealArray.update (v0H, k, #1 v0); RealArray.update (v0L, k, #2 v0))
                    val () = (RealArray.update (bDenH, k, #1 betaDen); RealArray.update (bDenL, k, #2 betaDen))
                    fun applyCol j =
                      if j >= p then ()
                      else
                        let
                          val dot0 = ddMul (v0, getA (k, j))
                          fun dotL (i, acc) =
                            if i >= n then acc
                            else dotL (i + 1, ddAdd (acc, ddMul (getA (i, k), getA (i, j))))
                          val dot = dotL (k + 1, dot0)
                          val fac = ddDiv (ddMul ((2.0, 0.0), dot), betaDen)
                          val () = setA (k, j, ddSub (getA (k, j), ddMul (fac, v0)))
                          fun upd i =
                            if i >= n then ()
                            else
                              (setA (i, j, ddSub (getA (i, j), ddMul (fac, getA (i, k))));
                               upd (i + 1))
                        in
                          upd (k + 1);
                          applyCol (j + 1)
                        end
                    val () = applyCol (k + 1)
                    val dotY0 = ddMul (v0, (RealArray.sub (yh, k), RealArray.sub (yl, k)))
                    fun dotYL (i, acc) =
                      if i >= n then acc
                      else dotYL (i + 1, ddAdd (acc, ddMul (getA (i, k), (RealArray.sub (yh, i), RealArray.sub (yl, i)))))
                    val dotY = dotYL (k + 1, dotY0)
                    val facY = ddDiv (ddMul ((2.0, 0.0), dotY), betaDen)
                    val (ykH, ykL) = ddSub ((RealArray.sub (yh, k), RealArray.sub (yl, k)), ddMul (facY, v0))
                    val () = (RealArray.update (yh, k, ykH); RealArray.update (yl, k, ykL))
                    fun updY i =
                      if i >= n then ()
                      else
                        let val (viH, viL) = ddSub ((RealArray.sub (yh, i), RealArray.sub (yl, i)), ddMul (facY, getA (i, k)))
                        in RealArray.update (yh, i, viH); RealArray.update (yl, i, viL); updY (i + 1) end
                    val () = updY (k + 1)
                  in
                    step (k + 1)
                  end
              end
          end
      val () = step 0

      (* Numerical rank from |R_kk| / |R_00| *)
      val r00Abs = Real.abs (#1 (getA (0, 0)))
      val rankTol = Real.max (1.0e~12, Real.fromInt (Int.max (n, p)) * 1.0e~13)
      val rank =
        if Real.== (r00Abs, 0.0) then 0
        else
          let
            fun countR k =
              if k >= kMax then kMax
              else
                let val rkk = Real.abs (#1 (getA (k, k)))
                in if rkk <= rankTol * r00Abs then k else countR (k + 1) end
          in
            countR 0
          end

      val permVec = Vector.tabulate (p, fn j => Array.sub (perm, j))
      val aliasedArr = Array.array (p, true)
      val () =
        let
          fun markActive j =
            if j >= rank then ()
            else (Array.update (aliasedArr, Vector.sub (permVec, j), false); markActive (j + 1))
        in
          markActive 0
        end
      val aliasedVec = Array.vector aliasedArr

      (* Back-substitution for active parameters in double-double *)
      val bh = RealArray.array (rank, 0.0)
      val bl = RealArray.array (rank, 0.0)
      fun back i =
        if i < 0 then ()
        else
          let
            fun sumJ (j, acc) =
              if j >= rank then acc
              else sumJ (j + 1, ddAdd (acc, ddMul (getA (i, j), (RealArray.sub (bh, j), RealArray.sub (bl, j)))))
            val rhs = ddSub ((RealArray.sub (yh, i), RealArray.sub (yl, i)), sumJ (i + 1, (0.0, 0.0)))
            val xi = ddDiv (rhs, getA (i, i))
          in
            RealArray.update (bh, i, #1 xi);
            RealArray.update (bl, i, #2 xi);
            back (i - 1)
          end
      val () = back (rank - 1)

      val bScH = RealArray.array (p, 0.0)
      val bScL = RealArray.array (p, 0.0)
      val betaOut = RealArray.array (p, 0.0)
      val () =
        let
          fun unscale j =
            if j >= rank then ()
            else
              let
                val orig = Vector.sub (permVec, j)
                val cs = RealVector.sub (colScale, orig)
                val bjh = RealArray.sub (bh, j)
                val bjl = RealArray.sub (bl, j)
                val () = (RealArray.update (bScH, orig, bjh); RealArray.update (bScL, orig, bjl))
                val num = ddMul ((bjh, bjl), (yScale, 0.0))
                val (vh, _) = ddDiv (num, (cs, 0.0))
              in
                RealArray.update (betaOut, orig, vh);
                unscale (j + 1)
              end
        in
          unscale 0
        end
      val betaVec = RealArray.vector betaOut

      (* Compute fitted values and residuals in scaled double-double coordinates to avoid overflow/underflow *)
      val fittedArr = RealArray.array (n, 0.0)
      val residArr = RealArray.array (n, 0.0)
      val rssScaledDD =
        let
          fun loop (i, accRss) =
            if i >= n then accRss
            else
              let
                fun dotRow (j, acc) =
                  if j >= p then acc
                  else
                    let
                      val cs = RealVector.sub (colScale, j)
                      val xScaled =
                        if Real.== (cs, 0.0) then (0.0, 0.0)
                        else ddDiv ((RealVector.sub (xv, i * p + j), 0.0), (cs, 0.0))
                      val bj = (RealArray.sub (bScH, j), RealArray.sub (bScL, j))
                    in
                      dotRow (j + 1, ddAdd (acc, ddMul (xScaled, bj)))
                    end
                val yhScDD = dotRow (0, (0.0, 0.0))
                val yiScDD = ddDiv ((RealVector.sub (yv, i), 0.0), (yScale, 0.0))
                val resScDD = ddSub (yiScDD, yhScDD)
                val yhDD = ddMul (yhScDD, (yScale, 0.0))
                val resDD = ddMul (resScDD, (yScale, 0.0))
              in
                RealArray.update (fittedArr, i, #1 yhDD);
                RealArray.update (residArr, i, #1 resDD);
                loop (i + 1, ddAdd (accRss, ddMul (resScDD, resScDD)))
              end
        in
          loop (0, (0.0, 0.0))
        end

      (* Also compute QR-orthogonal tail RSS so noiseless/rank-reduced cases match exact Q^T y *)
      val qrTailRssScDD =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else
              let val v = (RealArray.sub (yh, i), RealArray.sub (yl, i))
              in loop (i + 1, ddAdd (acc, ddMul (v, v))) end
        in
          loop (rank, (0.0, 0.0))
        end
      val rssScaled = Real.min (#1 rssScaledDD, #1 qrTailRssScDD)
      val rss = rssScaled * yScale * yScale

      (* Invert R_scaled[0..rank-1, 0..rank-1] in double-double to get B = (X^T X)^+ *)
      val rInvH = RealArray.array (rank * rank, 0.0)
      val rInvL = RealArray.array (rank * rank, 0.0)
      val () =
        let
          fun colInv col =
            if col >= rank then ()
            else
              let
                fun rowInv row =
                  if row < 0 then ()
                  else
                    let
                      val rhs = if row = col then (1.0, 0.0) else (0.0, 0.0)
                      fun sumK (k, acc) =
                        if k > col then acc
                        else
                          let
                            val rik = getA (row, k)
                            val xkc = (RealArray.sub (rInvH, k * rank + col), RealArray.sub (rInvL, k * rank + col))
                          in
                            sumK (k + 1, ddAdd (acc, ddMul (rik, xkc)))
                          end
                      val num = ddSub (rhs, sumK (row + 1, (0.0, 0.0)))
                      val valDD = ddDiv (num, getA (row, row))
                    in
                      RealArray.update (rInvH, row * rank + col, #1 valDD);
                      RealArray.update (rInvL, row * rank + col, #2 valDD);
                      rowInv (row - 1)
                    end
              in
                rowInv col;
                colInv (col + 1)
              end
        in
          colInv 0
        end

      (* Scale rows of R_scaled^{-1} by 1 / colScale[perm[row]] and form B_active = R_unscaled^{-1} R_unscaled^{-T} *)
      val () =
        let
          fun scaleRow row =
            if row >= rank then ()
            else
              let
                val cs = RealVector.sub (colScale, Vector.sub (permVec, row))
                fun scaleCol col =
                  if col >= rank then ()
                  else
                    let
                      val idx = row * rank + col
                      val v = ddDiv ((RealArray.sub (rInvH, idx), RealArray.sub (rInvL, idx)), (cs, 0.0))
                    in
                      RealArray.update (rInvH, idx, #1 v);
                      RealArray.update (rInvL, idx, #2 v);
                      scaleCol (col + 1)
                    end
              in
                scaleCol row;
                scaleRow (row + 1)
              end
        in
          scaleRow 0
        end

      val bArr = RealArray.array (p * p, 0.0)
      val () =
        let
          fun loopI a =
            if a >= rank then ()
            else
              let
                val oa = Vector.sub (permVec, a)
                fun loopJ b =
                  if b >= rank then ()
                  else
                    let
                      val ob = Vector.sub (permVec, b)
                      val startK = Int.max (a, b)
                      fun dotK (k, acc) =
                        if k >= rank then acc
                        else
                          let
                            val ra = (RealArray.sub (rInvH, a * rank + k), RealArray.sub (rInvL, a * rank + k))
                            val rb = (RealArray.sub (rInvH, b * rank + k), RealArray.sub (rInvL, b * rank + k))
                          in
                            dotK (k + 1, ddAdd (acc, ddMul (ra, rb)))
                          end
                      val v = #1 (dotK (startK, (0.0, 0.0)))
                    in
                      RealArray.update (bArr, oa * p + ob, v);
                      RealArray.update (bArr, ob * p + oa, v);
                      loopJ (b + 1)
                    end
              in
                loopJ a;
                loopI (a + 1)
              end
        in
          loopI 0
        end

      (* Compute hat leverages h_i = ||Q_r[i, :]||_2^2 by applying stored Householder reflections to I_{n, 0..rank-1} *)
      val levArr = RealArray.array (n, 0.0)
      val () =
        if rank = 0 then ()
        else
          let
            val qMat = RealArray.array (n * rank, 0.0)
            fun initQ k =
              if k >= rank then ()
              else (RealArray.update (qMat, k * rank + k, 1.0); initQ (k + 1))
            val () = initQ 0
            fun applyBack k =
              if k < 0 then ()
              else
                let
                  val bDen = RealArray.sub (bDenH, k)
                  val v0 = RealArray.sub (v0H, k)
                in
                  if Real.== (bDen, 0.0) then applyBack (k - 1)
                  else
                    let
                      fun updCol c =
                        if c >= rank then ()
                        else
                          let
                            val dot0 = v0 * RealArray.sub (qMat, k * rank + c)
                            fun dotL (i, acc) =
                              if i >= n then acc
                              else dotL (i + 1, acc + RealArray.sub (ah, i * p + k) * RealArray.sub (qMat, i * rank + c))
                            val fac = 2.0 * dotL (k + 1, dot0) / bDen
                            val () = RealArray.update (qMat, k * rank + c, RealArray.sub (qMat, k * rank + c) - fac * v0)
                            fun upd i =
                              if i >= n then ()
                              else
                                (RealArray.update (qMat, i * rank + c,
                                   RealArray.sub (qMat, i * rank + c) - fac * RealArray.sub (ah, i * p + k));
                                 upd (i + 1))
                          in
                            upd (k + 1);
                            updCol (c + 1)
                          end
                    in
                      updCol k;
                      applyBack (k - 1)
                    end
                end
            val () = applyBack (rank - 1)
            fun rowLev i =
              if i >= n then ()
              else
                let
                  fun ss (c, acc) =
                    if c >= rank then acc
                    else
                      let val v = RealArray.sub (qMat, i * rank + c)
                      in ss (c + 1, acc + v * v) end
                  val h = Real.min (1.0, Real.max (0.0, ss (0, 0.0)))
                in
                  RealArray.update (levArr, i, h);
                  rowLev (i + 1)
                end
          in
            rowLev 0
          end
    in
      {
        rank = rank,
        perm = permVec,
        aliased = aliasedVec,
        beta = betaVec,
        bMat = RealArray.vector bArr,
        leverage = RealArray.vector levArr,
        fitted = RealArray.vector fittedArr,
        resid = RealArray.vector residArr,
        rss = Real.max (0.0, rss)
      }
    end

  (* Fast binary64 column-equilibrated Lapack.qrPivoted for very large matrices *)
  fun solveQrFast (n : int, p : int, xv : RealVector.vector, yv : RealVector.vector) : qr_solution =
    StatsInternal.qrLeastSquares {
      n = n,
      p = p,
      x = xv,
      y = yv,
      sqrtWeights = NONE,
      scaleMode = StatsInternal.ColNorm,
      rankTolFloor = 1.0e~11,
      checkR00Floor = false,
      computeFit = true
    }

  fun solveQr (n : int, p : int, xv : RealVector.vector, yv : RealVector.vector) : qr_solution =
    if IntInf.* (IntInf.fromInt n, IntInf.* (IntInf.fromInt p, IntInf.fromInt p)) <= IntInf.fromInt 2000000 then
      solveQrDD (n, p, xv, yv)
    else
      solveQrFast (n, p, xv, yv)

  (* ---- Intercept Detection & Matrix Sandwich Helpers ---- *)

  fun isColConstant (n : int, p : int, xv : RealVector.vector, j : int) : bool =
    if n <= 1 then true
    else
      let
        fun maxAbs (i, mx) =
          if i >= n then mx
          else maxAbs (i + 1, Real.max (mx, Real.abs (RealVector.sub (xv, i * p + j))))
        val scale = maxAbs (0, 0.0)
      in
        if Real.== (scale, 0.0) then true
        else
          let
            val v0 = RealVector.sub (xv, j)
            val tol = 1.0e~12 * scale
            fun loop i =
              if i >= n then true
              else if Real.abs (RealVector.sub (xv, i * p + j) - v0) <= tol then loop (i + 1)
              else false
          in
            loop 1
          end
      end

  fun hasConstantCol (n : int, p : int, xv : RealVector.vector, aliased : bool vector,
                      weightsOpt : RealVector.vector option) : bool =
    let
      fun isActive i =
        case weightsOpt of
          NONE => true
        | SOME wv => RealVector.sub (wv, i) > 0.0
      fun firstActive i =
        if i >= n then ~1
        else if isActive i then i
        else firstActive (i + 1)
      val i0 = firstActive 0
      fun checkCol j =
        if j >= p orelse i0 < 0 then false
        else if Vector.sub (aliased, j) then checkCol (j + 1)
        else
          let
            val v0 = RealVector.sub (xv, i0 * p + j)
            val a0 = Real.abs v0
            val isConst =
              if Real.== (a0, 0.0) then false
              else
                let
                  val tol = 1.0e~12 * a0
                  fun loop i =
                    if i >= n then true
                    else if not (isActive i) then loop (i + 1)
                    else if Real.abs (RealVector.sub (xv, i * p + j) - v0) <= tol then loop (i + 1)
                    else false
                in loop (i0 + 1) end
          in
            if isConst then true else checkCol (j + 1)
          end
    in
      checkCol 0
    end

  fun sandwichFromMeat (p : int, bMat : RealVector.vector, meat : RealVector.vector) : RealVector.vector =
    let
      val bT = T.fromRealVector ([p, p], bMat)
      val mT = T.fromRealVector ([p, p], meat)
      val bm = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bT, b = mT, beta = 0.0, c = NONE}
      val vT = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bm, b = bT, beta = 0.0, c = NONE}
      val vv = T.toRealVector vT
    in
      (* Enforce exact symmetry *)
      RealVector.tabulate (p * p, fn idx =>
        let val i = idx div p val j = idx mod p
        in 0.5 * (RealVector.sub (vv, i * p + j) + RealVector.sub (vv, j * p + i)) end)
    end

  fun scoreMatrix (n : int, p : int, xv : RealVector.vector, resid : RealVector.vector, aliased : bool vector)
    : RealVector.vector =
    RealVector.tabulate (n * p, fn idx =>
      let
        val i = idx div p
        val j = idx mod p
      in
        if Vector.sub (aliased, j) then 0.0
        else RealVector.sub (resid, i) * RealVector.sub (xv, idx)
      end)

  fun meatWeighted (n : int, p : int, xv : RealVector.vector, aliased : bool vector, rowW : RealVector.vector)
    : RealVector.vector =
    let
      val xw = T.fromRealVector ([n, p], RealVector.tabulate (n * p, fn idx =>
        let val i = idx div p val j = idx mod p
        in if Vector.sub (aliased, j) then 0.0 else RealVector.sub (rowW, i) * RealVector.sub (xv, idx) end))
      val mT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xw, b = xw, beta = 0.0, c = NONE}
    in
      T.toRealVector mT
    end

  fun autoNeweyWestLag (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
                        xv : RealVector.vector, kernelKind : string) : real =
    if n <= 1 then 0.0
    else
      let
        (* Sum scores across active non-constant columns (or all active if only constant) *)
        val hasNonConst =
          let
            fun chk j =
              if j >= p then false
              else if not (Vector.sub (aliased, j)) andalso not (isColConstant (n, p, xv, j)) then true
              else chk (j + 1)
          in chk 0 end
        val activeNonConst = Vector.tabulate (p, fn j =>
          not (Vector.sub (aliased, j)) andalso (if hasNonConst then not (isColConstant (n, p, xv, j)) else true))
        val z = RealVector.tabulate (n, fn t =>
          let
            fun sumJ (j, acc) =
              if j >= p then acc
              else if Vector.sub (activeNonConst, j) then sumJ (j + 1, acc + RealVector.sub (gMat, t * p + j))
              else sumJ (j + 1, acc)
          in sumJ (0, 0.0) end)
        val nf = Real.fromInt n
        val (nLagExp, qOrder, cGamma) =
          if kernelKind = "bartlett" then (2.0 / 9.0, 1, 1.1447)
          else if kernelKind = "parzen" then (4.0 / 25.0, 2, 2.6614)
          else (2.0 / 25.0, 2, 1.3221)
        val nLagRaw = Real.floor (4.0 * Math.pow (nf / 100.0, nLagExp))
        val nLag = Int.min (n - 1, Int.max (1, nLagRaw))
        fun acov j =
          let
            fun loop (t, acc) =
              if t >= n then acc / nf
              else loop (t + 1, acc + RealVector.sub (z, t) * RealVector.sub (z, t - j))
          in loop (j, 0.0) end
        val sig0 = acov 0
        fun sumTerms (j, s0Acc, sqAcc) =
          if j > nLag then (s0Acc, sqAcc)
          else
            let
              val sj = acov j
              val jf = Real.fromInt j
              val jq = if qOrder = 1 then jf else jf * jf
            in
              sumTerms (j + 1, s0Acc + 2.0 * sj, sqAcc + 2.0 * jq * sj)
            end
        val (s0, sq) = sumTerms (1, sig0, 0.0)
      in
        if Real.abs s0 <= 1.0e~15 then 0.0
        else
          let
            val alphaHat = Math.pow (sq / s0, 2.0)
            val bw = cGamma * Math.pow (alphaHat * nf, 1.0 / Real.fromInt (2 * qOrder + 1))
          in
            Real.min (nf, Real.max (0.0, bw))
          end
      end

  fun hacMeat (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
               xv : RealVector.vector, maxLagOpt : int option, kernel : string) : RealVector.vector =
    let
      val kLower = String.map Char.toLower kernel
      val () =
        if kLower = "bartlett" orelse kLower = "parzen" orelse kLower = "qs" then ()
        else StatsError.fail (StatsError.InvalidConfig, "unknown HAC kernel: " ^ kernel)
      val () =
        case maxLagOpt of
          NONE => ()
        | SOME l =>
            if l < 0 then StatsError.fail (StatsError.InvalidConfig, "HAC maxLag must be >= 0")
            else if l > #maxLag lim then StatsError.fail (StatsError.LimitExceeded, "HAC maxLag exceeds limit")
            else ()
      val gT = T.fromRealVector ([n, p], gMat)
      val m0 = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gT, b = gT, beta = 0.0, c = NONE}
      val mArr = RealArray.array (p * p, 0.0)
      val () = RealArray.copyVec {src = T.toRealVector m0, dst = mArr, di = 0}
      val bw =
        case maxLagOpt of
          SOME l => Real.fromInt (l + 1)
        | NONE =>
            let
              val raw0 = autoNeweyWestLag (n, p, gMat, aliased, xv, kLower)
              val cap = Real.fromInt n
              val raw = if not (Real.isFinite raw0) orelse raw0 > cap then cap else Real.max (0.0, raw0)
            in if kLower = "qs" then raw else Real.fromInt (Real.floor raw + 1) end
      val doSkip =
        case maxLagOpt of
          SOME 0 => true
        | _ => (kLower <> "qs" andalso Real.floor (bw - 1.0) <= 0) orelse (kLower = "qs" andalso bw <= 0.0)
      val maxL =
        if doSkip then 0
        else if kLower = "qs" then n - 1
        else Int.min (n - 1, Real.floor (bw - 1.0))
      fun kernelWeight l =
        let val x = Real.fromInt l / bw
        in
          if kLower = "bartlett" then
            if x < 1.0 then 1.0 - x else 0.0
          else if kLower = "parzen" then
            if x <= 0.5 then 1.0 - 6.0 * x * x + 6.0 * x * x * x
            else if x <= 1.0 then let val d = 1.0 - x in 2.0 * d * d * d end
            else 0.0
          else
            let val z = 6.0 * Math.pi * x / 5.0
            in if Real.abs z <= 1.0e~12 then 1.0 else (3.0 / (z * z)) * (Math.sin z / z - Math.cos z) end
        end
      fun addLag l =
        if l > maxL then ()
        else
          let
            val w = kernelWeight l
          in
            if Real.abs w <= 1.0e~16 then addLag (l + 1)
            else
              let
                val gt = T.slice (gT, [T.Range {start = SOME l, stop = SOME n, step = SOME 1}, T.All])
                val gl = T.slice (gT, [T.Range {start = SOME 0, stop = SOME (n - l), step = SOME 1}, T.All])
                val gammaL = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gt, b = gl, beta = 0.0, c = NONE}
                val gv = T.toRealVector gammaL
                fun addEntries i =
                  if i >= p then ()
                  else
                    let
                      fun addJ j =
                        if j >= p then ()
                        else
                          let
                            val idx = i * p + j
                            val idxT = j * p + i
                            val v = RealArray.sub (mArr, idx) + w * (RealVector.sub (gv, idx) + RealVector.sub (gv, idxT))
                          in
                            RealArray.update (mArr, idx, v);
                            addJ (j + 1)
                          end
                    in addJ 0; addEntries (i + 1) end
              in
                addEntries 0;
                addLag (l + 1)
              end
          end
      val () = addLag 1
    in
      RealArray.vector mArr
    end

  fun cluster1Meat (n : int, nEff : int, p : int, gMat : RealVector.vector, ids : Int64.int vector,
                    weightsOpt : RealVector.vector option, dfResid : int)
    : RealVector.vector =
    let
      (* Filter to active (positive-weight) indices and sort by cluster ID *)
      val activeList =
        let
          fun collect (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val keep =
                  case weightsOpt of
                    NONE => true
                  | SOME wv => RealVector.sub (wv, i) > 0.0
              in
                collect (i + 1, if keep then i :: acc else acc)
              end
        in collect (0, []) end
      val order = Array.fromList activeList
      val m = Array.length order
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (order, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (order, i)); merge (i + 1, j, k + 1))
              else
                let
                  val oi = Array.sub (order, i)
                  val oj = Array.sub (order, j)
                in
                  if Int64.<= (Vector.sub (ids, oi), Vector.sub (ids, oj)) then
                    (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                  else
                    (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun copyBack k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); copyBack (k + 1))
          in copyBack 0 end
      val () = sortSlice (0, m)

      (* Count clusters and accumulate group score vectors *)
      fun countClusters (idx, prevId, acc) =
        if idx >= m then acc
        else
          let val curId = Vector.sub (ids, Array.sub (order, idx))
          in
            if idx = 0 orelse curId <> prevId then countClusters (idx + 1, curId, acc + 1)
            else countClusters (idx + 1, prevId, acc)
          end
      val nClusters = countClusters (0, Int64.fromInt 0, 0)
      val () =
        if nClusters < 2 then
          StatsError.fail (StatsError.InsufficientData, "cluster-robust covariance requires at least 2 clusters")
        else if nClusters > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "cluster count exceeds maxGroups limit")
        else ()

      val cArr = RealArray.array (nClusters * p, 0.0)
      fun fillClusters (idx, cIdx, prevId) =
        if idx >= m then ()
        else
          let
            val row = Array.sub (order, idx)
            val curId = Vector.sub (ids, row)
            val nextC = if idx = 0 then 0 else if curId <> prevId then cIdx + 1 else cIdx
            val cOff = nextC * p
            val gOff = row * p
            fun addCols j =
              if j >= p then ()
              else
                (RealArray.update (cArr, cOff + j, RealArray.sub (cArr, cOff + j) + RealVector.sub (gMat, gOff + j));
                 addCols (j + 1))
          in
            addCols 0;
            fillClusters (idx + 1, nextC, curId)
          end
      val () = fillClusters (0, 0, Int64.fromInt 0)

      val cMat = T.fromRealVector ([nClusters, p], RealArray.vector cArr)
      val gFactor = Real.fromInt nClusters / Real.fromInt (nClusters - 1)
      val scale =
        if dfResid > 0 then
          gFactor * (Real.fromInt (Int.max (1, nEff - 1)) / Real.fromInt dfResid)
        else gFactor
      val mT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = scale, a = cMat, b = cMat, beta = 0.0, c = NONE}
    in
      T.toRealVector mT
    end

  fun cluster2PairIds (n : int, g1 : Int64.int vector, g2 : Int64.int vector) : Int64.int vector =
    let
      val order = Array.tabulate (n, fn i => i)
      fun cmp (i, j) =
        let
          val a1 = Vector.sub (g1, i)
          val b1 = Vector.sub (g1, j)
        in
          if Int64.< (a1, b1) then true
          else if Int64.> (a1, b1) then false
          else Int64.<= (Vector.sub (g2, i), Vector.sub (g2, j))
        end
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (order, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (order, i)); merge (i + 1, j, k + 1))
              else
                let
                  val oi = Array.sub (order, i)
                  val oj = Array.sub (order, j)
                in
                  if cmp (oi, oj) then (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                  else (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun copyBack k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); copyBack (k + 1))
          in copyBack 0 end
      val () = sortSlice (0, n)
      val out = Array.array (n, Int64.fromInt 0)
      fun assign (idx, curId, p1, p2) =
        if idx >= n then ()
        else
          let
            val row = Array.sub (order, idx)
            val c1 = Vector.sub (g1, row)
            val c2 = Vector.sub (g2, row)
            val nextId = if idx = 0 then 0 else if c1 <> p1 orelse c2 <> p2 then curId + 1 else curId
          in
            Array.update (out, row, Int64.fromInt nextId);
            assign (idx + 1, nextId, c1, c2)
          end
      val () = assign (0, 0, Int64.fromInt 0, Int64.fromInt 0)
    in
      Array.vector out
    end

  fun clipPsd (p : int, vVec : RealVector.vector) : RealVector.vector =
    let
      val vMat = T.fromRealVector ([p, p], vVec)
      val {values, vectors} = L.eigh {uplo = L.Lower} vMat
      val vals = T.toRealVector values
      val minEig = RealVector.foldl Real.min Real.posInf vals
    in
      if minEig >= 0.0 then vVec
      else
        let
          val clipped = RealVector.map (fn ev => Real.max (0.0, ev)) vals
          val diagSqrt = T.fromRealVector ([p, 1], RealVector.map Math.sqrt clipped)
          val vScaled = T.mul (vectors, T.transpose2d diagSqrt)
          val psd = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = vScaled, b = vScaled, beta = 0.0, c = NONE}
        in
          T.toRealVector psd
        end
    end

  fun driscollKraayMeat (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
                         timeIds : Int64.int vector, maxLagOpt : int option) : RealVector.vector =
    let
      val order = Array.tabulate (n, fn i => i)
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (order, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (order, i)); merge (i + 1, j, k + 1))
              else
                let
                  val oi = Array.sub (order, i)
                  val oj = Array.sub (order, j)
                in
                  if Int64.<= (Vector.sub (timeIds, oi), Vector.sub (timeIds, oj)) then
                    (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                  else
                    (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun copyBack k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); copyBack (k + 1))
          in copyBack 0 end
      val () = sortSlice (0, n)

      fun countT (idx, prevT, acc) =
        if idx >= n then acc
        else
          let val curT = Vector.sub (timeIds, Array.sub (order, idx))
          in if idx = 0 orelse curT <> prevT then countT (idx + 1, curT, acc + 1)
             else countT (idx + 1, prevT, acc) end
      val nT = countT (0, Int64.fromInt 0, 0)
      val () =
        if nT > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "time period count exceeds maxGroups limit")
        else ()
      val tArr = RealArray.array (nT * p, 0.0)
      fun fillT (idx, tIdx, prevT) =
        if idx >= n then ()
        else
          let
            val row = Array.sub (order, idx)
            val curT = Vector.sub (timeIds, row)
            val nextT = if idx = 0 then 0 else if curT <> prevT then tIdx + 1 else tIdx
            val tOff = nextT * p
            val gOff = row * p
            fun addCols j =
              if j >= p then ()
              else (RealArray.update (tArr, tOff + j, RealArray.sub (tArr, tOff + j) + RealVector.sub (gMat, gOff + j));
                    addCols (j + 1))
          in
            addCols 0;
            fillT (idx + 1, nextT, curT)
          end
      val () = fillT (0, 0, Int64.fromInt 0)
      val tMat = RealArray.vector tArr
      val dummyX = RealVector.tabulate (nT * p, fn _ => 1.0)
    in
      hacMeat (nT, p, tMat, aliased, dummyX, maxLagOpt, "bartlett")
    end

  fun computeCovMatrix (covType : cov_type, n : int, nEff : int, p : int, rank : int, dfResid : int,
                        sigma : real, xUsed : RealVector.vector, residUsed : RealVector.vector,
                        weightsOpt : RealVector.vector option, aliased : bool vector,
                        bMat : RealVector.vector, leverage : RealVector.vector)
    : RealVector.vector =
    case covType of
      CovClassical =>
        let val s2 = sigma * sigma
        in RealVector.map (fn v => s2 * v) bMat end
    | CovHC0 =>
        let
          val rw = RealVector.map Real.abs residUsed
          val meat = meatWeighted (n, p, xUsed, aliased, rw)
        in sandwichFromMeat (p, bMat, meat) end
    | CovHC1 =>
        let
          val scale = if dfResid > 0 then Math.sqrt (Real.fromInt nEff / Real.fromInt dfResid) else 1.0
          val rw = RealVector.map (fn r => scale * Real.abs r) residUsed
          val meat = meatWeighted (n, p, xUsed, aliased, rw)
        in sandwichFromMeat (p, bMat, meat) end
    | CovHC2 =>
        let
          val rw = RealVector.tabulate (n, fn i =>
            let val d = 1.0 - RealVector.sub (leverage, i)
            in if d <= 1.0e~12 then 0.0 else Real.abs (RealVector.sub (residUsed, i)) / Math.sqrt d end)
          val meat = meatWeighted (n, p, xUsed, aliased, rw)
        in sandwichFromMeat (p, bMat, meat) end
    | CovHC3 =>
        let
          val rw = RealVector.tabulate (n, fn i =>
            let val d = 1.0 - RealVector.sub (leverage, i)
            in if d <= 1.0e~12 then 0.0 else Real.abs (RealVector.sub (residUsed, i)) / d end)
          val meat = meatWeighted (n, p, xUsed, aliased, rw)
        in sandwichFromMeat (p, bMat, meat) end
    | CovHC4 =>
        let
          val rf = Real.fromInt (Int.max (1, rank))
          val nf = Real.fromInt nEff
          val rw = RealVector.tabulate (n, fn i =>
            let
              val hi = RealVector.sub (leverage, i)
              val d = 1.0 - hi
            in
              if d <= 1.0e~12 then 0.0
              else
                let val delta = Real.min (4.0, nf * hi / rf)
                in Real.abs (RealVector.sub (residUsed, i)) / Math.pow (d, 0.5 * delta) end
            end)
          val meat = meatWeighted (n, p, xUsed, aliased, rw)
        in sandwichFromMeat (p, bMat, meat) end
    | CovHAC {maxLag, kernel} =>
        let
          val gMat = scoreMatrix (n, p, xUsed, residUsed, aliased)
          val meat = hacMeat (n, p, gMat, aliased, xUsed, maxLag, kernel)
        in clipPsd (p, sandwichFromMeat (p, bMat, meat)) end
    | CovCluster1 g =>
        let
          val ids = checkI64Vec ("cluster", n, g)
          val gMat = scoreMatrix (n, p, xUsed, residUsed, aliased)
          val meat = cluster1Meat (n, nEff, p, gMat, ids, weightsOpt, dfResid)
        in sandwichFromMeat (p, bMat, meat) end
    | CovCluster2 (g1, g2) =>
        let
          val ids1 = checkI64Vec ("cluster1", n, g1)
          val ids2 = checkI64Vec ("cluster2", n, g2)
          val ids12 = cluster2PairIds (n, ids1, ids2)
          val gMat = scoreMatrix (n, p, xUsed, residUsed, aliased)
          val m1 = cluster1Meat (n, nEff, p, gMat, ids1, weightsOpt, dfResid)
          val m2 = cluster1Meat (n, nEff, p, gMat, ids2, weightsOpt, dfResid)
          val m12 = cluster1Meat (n, nEff, p, gMat, ids12, weightsOpt, dfResid)
          val meat = RealVector.tabulate (p * p, fn idx =>
            RealVector.sub (m1, idx) + RealVector.sub (m2, idx) - RealVector.sub (m12, idx))
          val v = sandwichFromMeat (p, bMat, meat)
        in
          clipPsd (p, v)
        end
    | CovDriscollKraay {timeIdx, maxLag} =>
        let
          val tIds = checkI64Vec ("timeIdx", n, timeIdx)
          val gMat = scoreMatrix (n, p, xUsed, residUsed, aliased)
          val meat = driscollKraayMeat (n, p, gMat, aliased, tIds, maxLag)
        in clipPsd (p, sandwichFromMeat (p, bMat, meat)) end

  (* ---- OLS / WLS / GLS Entry Points ---- *)

  fun fitOls {x, y, weights, featureNames, covType, alpha} : ols_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha ("alpha", alpha)
        val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
        val (wOpt, nEff, xUsed, yUsed) =
          case weights of
            NONE => (NONE, n, xv, yv)
          | SOME wt =>
              let
                val wShp = T.shape wt
                val nw = case wShp of [r] => r
                                    | _ => StatsError.fail (StatsError.ShapeMismatch, "weights must be 1-D [n]")
                val () = if nw <> n then StatsError.fail (StatsError.ShapeMismatch, "weights length must match n") else ()
                val wv = T.toRealVector wt
                val () = checkFiniteVec ("weights", wv)
                fun countPos (i, acc) =
                  if i >= n then acc
                  else
                    let val wi = RealVector.sub (wv, i)
                    in
                      if wi < 0.0 then StatsError.fail (StatsError.InvalidInput, "weights must be non-negative")
                      else countPos (i + 1, if wi > 0.0 then acc + 1 else acc)
                    end
                val nPos = countPos (0, 0)
                val () = if nPos = 0 then StatsError.fail (StatsError.InvalidInput, "at least one weight must be positive") else ()
                val sqW = RealVector.map Math.sqrt wv
                val xw = RealVector.tabulate (n * p, fn idx => RealVector.sub (xv, idx) * RealVector.sub (sqW, idx div p))
                val yw = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) * RealVector.sub (sqW, i))
              in
                (SOME wv, nPos, xw, yw)
              end
        val qrSol = solveQr (n, p, xUsed, yUsed)
        val rank = #rank qrSol
        val dfResid = Int.max (0, nEff - rank)
        val hasInt = hasConstantCol (n, p, xv, #aliased qrSol, wOpt)
        val sigma = if dfResid > 0 then Math.sqrt (#rss qrSol / Real.fromInt dfResid) else 0.0
        val fittedOrig =
          case wOpt of
            NONE => #fitted qrSol
          | SOME _ =>
              RealVector.tabulate (n, fn i =>
                let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, i * p + j) * RealVector.sub (#beta qrSol, j))
                in dot (0, 0.0) end)
        val residOrig =
          case wOpt of
            NONE => #resid qrSol
          | SOME _ => RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (fittedOrig, i))
        val tss =
          let
            fun wAt i = case wOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
            val wSum =
              let fun loop (i, acc) = if i >= n then acc else loop (i + 1, acc + wAt i)
              in loop (0, 0.0) end
            val yMean =
              if not hasInt then 0.0
              else
                let fun loop (i, acc) = if i >= n then acc / wSum else loop (i + 1, acc + wAt i * RealVector.sub (yv, i))
                in loop (0, 0.0) end
            fun sumSq (i, acc) =
              if i >= n then acc
              else
                let val d = RealVector.sub (yv, i) - yMean
                in sumSq (i + 1, acc + wAt i * d * d) end
          in
            sumSq (0, 0.0)
          end
        val cov = computeCovMatrix (covType, n, nEff, p, rank, dfResid, sigma, xUsed, #resid qrSol,
                                    wOpt, #aliased qrSol, #bMat qrSol, #leverage qrSol)
      in
        {
          n = n,
          nEff = nEff,
          p = p,
          rank = rank,
          hasIntercept = hasInt,
          isGls = false,
          logDetSigma = 0.0,
          weights = wOpt,
          onesW = NONE,
          xOrig = xv,
          yOrig = yv,
          xUsed = xUsed,
          yUsed = yUsed,
          featureNames = fNames,
          beta = #beta qrSol,
          aliased = #aliased qrSol,
          bMat = #bMat qrSol,
          fitted = fittedOrig,
          resid = residOrig,
          residUsed = #resid qrSol,
          leverage = #leverage qrSol,
          rss = #rss qrSol,
          tss = tss,
          sigma = sigma,
          alpha = alpha,
          covType = covType,
          cov = cov
        }
      end)

  fun fitGls {x, y, sigma = sigmaMat, featureNames, alpha} : ols_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha ("alpha", alpha)
        val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
        val () =
          case T.shape sigmaMat of
            [r, c] =>
              if r <> n orelse c <> n then
                StatsError.fail (StatsError.ShapeMismatch, "sigma must have shape [n, n]")
              else ()
          | _ => StatsError.fail (StatsError.ShapeMismatch, "sigma must be a 2-D [n, n] matrix")
        val sigV = T.toRealVector sigmaMat
        val () = checkFiniteVec ("sigma", sigV)
        (* Check symmetry explicitly before Cholesky *)
        val () =
          let
            fun chkI i =
              if i >= n then ()
              else
                let
                  fun chkJ j =
                    if j >= n then ()
                    else
                      let
                        val a = RealVector.sub (sigV, i * n + j)
                        val b = RealVector.sub (sigV, j * n + i)
                        val tol = 1.0e~10 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))
                      in
                        if Real.abs (a - b) > tol then
                          StatsError.fail (StatsError.InvalidInput, "sigma must be symmetric")
                        else chkJ (j + 1)
                      end
                in chkJ (i + 1); chkI (i + 1) end
          in chkI 0 end
        val chol = L.cholesky {uplo = L.Lower} sigmaMat
        val cholV = T.toRealVector chol
        val logDetSig =
          let
            fun sumLog (i, acc) =
              if i >= n then 2.0 * acc
              else sumLog (i + 1, acc + Math.ln (RealVector.sub (cholV, i * n + i)))
          in sumLog (0, 0.0) end
        val xWhiten = L.solveTriangular {uplo = L.Lower, trans = B.NoTrans, unitDiag = false} (chol, x)
        val yWhiten = L.solveTriangular {uplo = L.Lower, trans = B.NoTrans, unitDiag = false} (chol, y)
        val xwV = T.toRealVector xWhiten
        val ywV = T.toRealVector yWhiten
        val qrSol = solveQr (n, p, xwV, ywV)
        val rank = #rank qrSol
        val dfResid = Int.max (0, n - rank)
        val hasInt = hasConstantCol (n, p, xv, #aliased qrSol, NONE)
        val sigHat = if dfResid > 0 then Math.sqrt (#rss qrSol / Real.fromInt dfResid) else 0.0
        val beta = #beta qrSol
        val fittedOrig = RealVector.tabulate (n, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, i * p + j) * RealVector.sub (beta, j))
          in dot (0, 0.0) end)
        val residOrig = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (fittedOrig, i))
        (* GLS TSS in whitened space centered on GLS mean if intercept present *)
        val (onesWOpt, tss) =
          if not hasInt then (NONE, RealVector.foldl (fn (v, a) => a + v * v) 0.0 ywV)
          else
            let
              (* Generalized mean 1^T Sigma^{-1} y / 1^T Sigma^{-1} 1 *)
              val ones = T.ones D.f64 [n]
              val onesW = T.toRealVector (L.solveTriangular {uplo = L.Lower, trans = B.NoTrans, unitDiag = false} (chol, ones))
              val num = RealVector.foldli (fn (i, oW, acc) => acc + oW * RealVector.sub (ywV, i)) 0.0 onesW
              val den = RealVector.foldl (fn (oW, acc) => acc + oW * oW) 0.0 onesW
              val muGls = if Real.abs den > 0.0 then num / den else 0.0
            in
              (SOME onesW,
               RealVector.foldli (fn (i, ywi, acc) =>
                 let val d = ywi - muGls * RealVector.sub (onesW, i) in acc + d * d end) 0.0 ywV)
            end
        val cov = computeCovMatrix (CovClassical, n, n, p, rank, dfResid, sigHat, xwV, #resid qrSol,
                                    NONE, #aliased qrSol, #bMat qrSol, #leverage qrSol)
      in
        {
          n = n,
          nEff = n,
          p = p,
          rank = rank,
          hasIntercept = hasInt,
          isGls = true,
          logDetSigma = logDetSig,
          weights = NONE,
          onesW = onesWOpt,
          xOrig = xv,
          yOrig = yv,
          xUsed = xwV,
          yUsed = ywV,
          featureNames = fNames,
          beta = beta,
          aliased = #aliased qrSol,
          bMat = #bMat qrSol,
          fitted = fittedOrig,
          resid = residOrig,
          residUsed = #resid qrSol,
          leverage = #leverage qrSol,
          rss = #rss qrSol,
          tss = tss,
          sigma = sigHat,
          alpha = alpha,
          covType = CovClassical,
          cov = cov
        }
      end)

  fun withCovType (covType : cov_type) (fit : ols_fit) : ols_fit =
    translateBoundary (fn () =>
      let
        val dfResid = Int.max (0, #nEff fit - #rank fit)
        val cov = computeCovMatrix (covType, #n fit, #nEff fit, #p fit, #rank fit, dfResid, #sigma fit,
                                    #xUsed fit, #residUsed fit, #weights fit, #aliased fit, #bMat fit, #leverage fit)
      in
        {
          n = #n fit,
          nEff = #nEff fit,
          p = #p fit,
          rank = #rank fit,
          hasIntercept = #hasIntercept fit,
          isGls = #isGls fit,
          logDetSigma = #logDetSigma fit,
          weights = #weights fit,
          onesW = #onesW fit,
          xOrig = #xOrig fit,
          yOrig = #yOrig fit,
          xUsed = #xUsed fit,
          yUsed = #yUsed fit,
          featureNames = #featureNames fit,
          beta = #beta fit,
          aliased = #aliased fit,
          bMat = #bMat fit,
          fitted = #fitted fit,
          resid = #resid fit,
          residUsed = #residUsed fit,
          leverage = #leverage fit,
          rss = #rss fit,
          tss = #tss fit,
          sigma = #sigma fit,
          alpha = #alpha fit,
          covType = covType,
          cov = cov
        }
      end)

  fun buildCoefTable (p : int, dfResid : int, alpha : real, fNames : string vector,
                      beta : RealVector.vector, cov : RealVector.vector, aliased : bool vector) : coef_row vector =
    let
      val tCrit =
        if dfResid > 0 then Dist.quantile (Dist.StudentT {df = Real.fromInt dfResid}) (1.0 - 0.5 * alpha)
        else 0.0
    in
      Vector.tabulate (p, fn j =>
        if Vector.sub (aliased, j) then
          {
            name = Vector.sub (fNames, j),
            estimate = 0.0,
            se = 0.0,
            stat = 0.0,
            pValue = 1.0,
            ciLo = 0.0,
            ciHi = 0.0,
            aliased = true
          }
        else
          let
            val est = RealVector.sub (beta, j)
            val vjj = Real.max (0.0, RealVector.sub (cov, j * p + j))
            val se = Math.sqrt vjj
            val stat =
              if se > 0.0 then est / se
              else if Real.== (est, 0.0) then 0.0
              else if est > 0.0 then Real.posInf
              else Real.negInf
            val pVal =
              if dfResid <= 0 then 1.0
              else if not (Real.isFinite stat) then 0.0
              else 2.0 * Dist.sf (Dist.StudentT {df = Real.fromInt dfResid}) (Real.abs stat)
          in
            {
              name = Vector.sub (fNames, j),
              estimate = est,
              se = se,
              stat = stat,
              pValue = Real.min (1.0, Real.max (0.0, pVal)),
              ciLo = est - tCrit * se,
              ciHi = est + tCrit * se,
              aliased = false
            }
          end)
    end

  fun coefTable (fit : ols_fit) : coef_row vector =
    translateBoundary (fn () =>
      buildCoefTable (#p fit, Int.max (0, #nEff fit - #rank fit), #alpha fit,
                      #featureNames fit, #beta fit, #cov fit, #aliased fit))

  fun params (fit : ols_fit) : T.f64 =
    T.fromRealVector ([#p fit], #beta fit)

  fun covParams (fit : ols_fit) : T.f64 =
    T.fromRealVector ([#p fit, #p fit], #cov fit)

  fun fittedValues (fit : ols_fit) : T.f64 =
    T.fromRealVector ([#n fit], #fitted fit)

  fun residuals (fit : ols_fit) : T.f64 =
    T.fromRealVector ([#n fit], #resid fit)

  fun summary (fit : ols_fit) =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val nEff = #nEff fit
        val rank = #rank fit
        val dfModel = if #hasIntercept fit then Int.max (0, rank - 1) else rank
        val dfResid = Int.max (0, nEff - rank)
        val rss = #rss fit
        val tss = #tss fit
        val mss = Real.max (0.0, tss - rss)
        val rSquared =
          if tss > 0.0 then Real.min (1.0, Real.max (0.0, 1.0 - rss / tss))
          else
            let
              val yNormSq = RealVector.foldl (fn (v, a) => a + v * v) 0.0 (#yUsed fit)
            in
              if rss <= 1.0e~26 * Real.max (1.0, yNormSq) then 1.0
              else 0.0
            end
        val denomAdj = if #hasIntercept fit then nEff - 1 else nEff
        val adjRSquared =
          if dfResid > 0 andalso denomAdj > 0 then
            1.0 - (1.0 - rSquared) * (Real.fromInt denomAdj / Real.fromInt dfResid)
          else rSquared
        val fStat =
          if dfModel > 0 andalso dfResid > 0 then
            if rss > 0.0 then (mss / Real.fromInt dfModel) / (rss / Real.fromInt dfResid)
            else if mss > 0.0 then Real.posInf
            else 0.0
          else 0.0
        val fPValue =
          if dfModel > 0 andalso dfResid > 0 then
            if not (Real.isFinite fStat) then 0.0
            else Dist.sf (Dist.FisherF {df1 = Real.fromInt dfModel, df2 = Real.fromInt dfResid}) fStat
          else 1.0
        val nf = Real.fromInt nEff
        val sumLogW =
          case #weights fit of
            NONE => 0.0
          | SOME wv =>
              RealVector.foldl (fn (wi, acc) => if wi > 0.0 then acc + Math.ln wi else acc) 0.0 wv
        val logLik =
          if rss <= 0.0 then Real.posInf
          else 0.5 * (sumLogW - #logDetSigma fit - nf * (ln2Pi + 1.0 - Math.ln nf + Math.ln rss))
        val kParam = rank + 1
        val kf = Real.fromInt kParam
        val aic = if Real.isFinite logLik then ~2.0 * logLik + 2.0 * kf else Real.negInf
        val aicc =
          if not (Real.isFinite aic) then Real.negInf
          else if nEff - kParam - 1 > 0 then aic + 2.0 * kf * (kf + 1.0) / Real.fromInt (nEff - kParam - 1)
          else Real.posInf
        val bic = if Real.isFinite logLik then ~2.0 * logLik + Math.ln nf * kf else Real.negInf
      in
        {
          n = n,
          rank = rank,
          dfModel = dfModel,
          dfResid = dfResid,
          rSquared = rSquared,
          adjRSquared = adjRSquared,
          fStat = fStat,
          fPValue = fPValue,
          logLik = logLik,
          aic = aic,
          aicc = aicc,
          bic = bic,
          sigma = #sigma fit
        }
      end)

  fun predict (fit : ols_fit) {xNew : T.f64, alpha : real} =
    translateBoundary (fn () =>
      let
        val () = checkAlpha ("alpha", alpha)
        val p = #p fit
        val (m, c) =
          case T.shape xNew of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if c <> p then
            StatsError.fail (StatsError.ShapeMismatch, "xNew column count must match model p")
          else if m > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "xNew row count exceeds maxSamples limit")
          else ()
        val xnv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xnv)
        val beta = #beta fit
        val cov = #cov fit
        val aliased = #aliased fit
        val sig2 = #sigma fit * #sigma fit
        val dfResid = Int.max (0, #nEff fit - #rank fit)
        val tCrit =
          if dfResid > 0 then Dist.quantile (Dist.StudentT {df = Real.fromInt dfResid}) (1.0 - 0.5 * alpha)
          else 0.0
        val meanArr = RealArray.array (m, 0.0)
        val seArr = RealArray.array (m, 0.0)
        val ciLoArr = RealArray.array (m, 0.0)
        val ciHiArr = RealArray.array (m, 0.0)
        val piLoArr = RealArray.array (m, 0.0)
        val piHiArr = RealArray.array (m, 0.0)
        fun rowLoop i =
          if i >= m then ()
          else
            let
              val off = i * p
              fun dotMean (j, acc) =
                if j >= p then acc
                else dotMean (j + 1, acc + RealVector.sub (xnv, off + j) * RealVector.sub (beta, j))
              val mu = dotMean (0, 0.0)
              fun quadVar (j, acc) =
                if j >= p then acc
                else if Vector.sub (aliased, j) then quadVar (j + 1, acc)
                else
                  let
                    val xij = RealVector.sub (xnv, off + j)
                    fun innerK (k, accK) =
                      if k >= p then accK
                      else if Vector.sub (aliased, k) then innerK (k + 1, accK)
                      else innerK (k + 1, accK + RealVector.sub (cov, j * p + k) * RealVector.sub (xnv, off + k))
                  in
                    quadVar (j + 1, acc + xij * innerK (0, 0.0))
                  end
              val varMean = Real.max (0.0, quadVar (0, 0.0))
              val seM = Math.sqrt varMean
              val seP = Math.sqrt (varMean + sig2)
            in
              RealArray.update (meanArr, i, mu);
              RealArray.update (seArr, i, seM);
              RealArray.update (ciLoArr, i, mu - tCrit * seM);
              RealArray.update (ciHiArr, i, mu + tCrit * seM);
              RealArray.update (piLoArr, i, mu - tCrit * seP);
              RealArray.update (piHiArr, i, mu + tCrit * seP);
              rowLoop (i + 1)
            end
        val () = rowLoop 0
      in
        {
          mean = T.fromRealVector ([m], RealArray.vector meanArr),
          seMean = T.fromRealVector ([m], RealArray.vector seArr),
          ciLo = T.fromRealVector ([m], RealArray.vector ciLoArr),
          ciHi = T.fromRealVector ([m], RealArray.vector ciHiArr),
          piLo = T.fromRealVector ([m], RealArray.vector piLoArr),
          piHi = T.fromRealVector ([m], RealArray.vector piHiArr)
        }
      end)

  (* ---- Diagnostics & Specification Tests ---- *)

  fun diagnostics (fit : ols_fit) =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val p = #p fit
        val rank = #rank fit
        val dfResid = #nEff fit - rank
        val () =
          if dfResid < 1 then
            StatsError.fail (StatsError.InsufficientData, "diagnostics requires at least 1 residual degree of freedom")
          else ()
        val lev = #leverage fit
        val u = #residUsed fit
        val sigma = #sigma fit
        val sig2 = sigma * sigma
        val rf = Real.fromInt (Int.max (1, rank))
        val dfr = Real.fromInt dfResid

        val cooksArr = RealArray.array (n, 0.0)
        val studArr = RealArray.array (n, 0.0)
        val dffitsArr = RealArray.array (n, 0.0)
        fun fillInf i =
          if i >= n then ()
          else
            let
              val ui = RealVector.sub (u, i)
              val hi = RealVector.sub (lev, i)
              val oneMinusH = 1.0 - hi
            in
              if Real.== (sig2, 0.0) orelse oneMinusH <= 1.0e~12 then
                (RealArray.update (cooksArr, i, 0.0);
                 RealArray.update (studArr, i, 0.0);
                 RealArray.update (dffitsArr, i, 0.0))
              else
                let
                  val cook = (ui * ui / (rf * sig2)) * (hi / (oneMinusH * oneMinusH))
                  val rInt = ui / (sigma * Math.sqrt oneMinusH)
                  val tExt =
                    if dfResid > 1 then
                      let val denom = dfr - rInt * rInt
                      in
                        if denom <= 1.0e~12 then (if rInt >= 0.0 then Real.posInf else Real.negInf)
                        else rInt * Math.sqrt ((dfr - 1.0) / denom)
                      end
                    else rInt
                  val dff = if hi <= 0.0 then 0.0 else tExt * Math.sqrt (hi / oneMinusH)
                in
                  RealArray.update (cooksArr, i, cook);
                  RealArray.update (studArr, i, tExt);
                  RealArray.update (dffitsArr, i, dff)
                end;
              fillInf (i + 1)
            end
        val () = fillInf 0

        (* Variance Inflation Factors *)
        val aliased = #aliased fit
        val xUsed = #xUsed fit
        val xOrig = #xOrig fit
        val bMat = #bMat fit
        val wOpt = #weights fit
        val onesWOpt = #onesW fit
        fun colCenteredSs j =
          case (onesWOpt, wOpt) of
            (SOME ow, _) =>
              let
                val den = RealVector.foldl (fn (v, a) => a + v * v) 0.0 ow
                val num = RealVector.foldli (fn (i, v, a) => a + v * RealVector.sub (xUsed, i * p + j)) 0.0 ow
                val c = if den > 0.0 then num / den else 0.0
              in
                RealVector.foldli (fn (i, v, a) =>
                  let val d = RealVector.sub (xUsed, i * p + j) - c * v in a + d * d end) 0.0 ow
              end
          | (NONE, SOME wv) =>
              let
                val wSum = RealVector.foldl op + 0.0 wv
                val meanJ =
                  let fun s (i, acc) = if i >= n then acc / wSum
                        else s (i + 1, acc + RealVector.sub (wv, i) * RealVector.sub (xOrig, i * p + j))
                  in s (0, 0.0) end
                fun ss (i, acc) =
                  if i >= n then acc
                  else
                    let val d = RealVector.sub (xOrig, i * p + j) - meanJ
                    in ss (i + 1, acc + RealVector.sub (wv, i) * d * d) end
              in ss (0, 0.0) end
          | (NONE, NONE) =>
              let
                val meanJ =
                  let fun s (i, acc) = if i >= n then acc / Real.fromInt n
                        else s (i + 1, acc + RealVector.sub (xOrig, i * p + j))
                  in s (0, 0.0) end
                fun ss (i, acc) =
                  if i >= n then acc
                  else
                    let val d = RealVector.sub (xOrig, i * p + j) - meanJ
                    in ss (i + 1, acc + d * d) end
              in ss (0, 0.0) end
        val vifVec =
          if p = 1 then RealVector.tabulate (1, fn _ => if Vector.sub (aliased, 0) then Real.posInf else 1.0)
          else if #hasIntercept fit andalso rank = p then
            RealVector.tabulate (p, fn j =>
              if isColConstant (n, p, xOrig, j) then 1.0
              else
                let
                  val ssJ = colCenteredSs j
                  val bjj = RealVector.sub (bMat, j * p + j)
                  val vif = bjj * ssJ
                in
                  if not (Real.isFinite vif) then Real.posInf else Real.max (1.0, vif)
                end)
          else if #hasIntercept fit then
            (* Rank-deficient design with intercept: regress each non-constant column on all other p-1 columns *)
            RealVector.tabulate (p, fn j =>
              if Vector.sub (aliased, j) then Real.posInf
              else if isColConstant (n, p, xOrig, j) then 1.0
              else
                let
                  val yj = RealVector.tabulate (n, fn i => RealVector.sub (xUsed, i * p + j))
                  val tssJ = colCenteredSs j
                in
                  if tssJ <= 0.0 then Real.posInf
                  else
                    let
                      val xOther = RealVector.tabulate (n * (p - 1), fn idx =>
                        let
                          val i = idx div (p - 1)
                          val c = idx mod (p - 1)
                          val srcC = if c < j then c else c + 1
                        in RealVector.sub (xUsed, i * p + srcC) end)
                      val solJ = solveQr (n, p - 1, xOther, yj)
                      val r2 = Real.min (1.0, Real.max (0.0, 1.0 - #rss solJ / tssJ))
                    in
                      if 1.0 - r2 <= 1.0e~12 then Real.posInf else Real.max (1.0, 1.0 / (1.0 - r2))
                    end
                end)
          else
            (* No intercept in X: compute centered regression R_j^2 over all p columns *)
            let
              val xCent = RealVector.tabulate (n * p, fn idx =>
                let
                  val i = idx div p
                  val j = idx mod p
                  val mj =
                    let fun s (r, acc) = if r >= n then acc / Real.fromInt n else s (r + 1, acc + RealVector.sub (xUsed, r * p + j))
                    in s (0, 0.0) end
                in RealVector.sub (xUsed, i * p + j) - mj end)
            in
              RealVector.tabulate (p, fn j =>
                if Vector.sub (aliased, j) then Real.posInf
                else
                  let
                    val yk = RealVector.tabulate (n, fn i => RealVector.sub (xCent, i * p + j))
                    val tssK = RealVector.foldl (fn (v, a) => a + v * v) 0.0 yk
                  in
                    if tssK <= 0.0 then Real.posInf
                    else
                      let
                        val xOther = RealVector.tabulate (n * (p - 1), fn idx =>
                          let
                            val i = idx div (p - 1)
                            val c = idx mod (p - 1)
                            val srcC = if c < j then c else c + 1
                          in RealVector.sub (xCent, i * p + srcC) end)
                        val solK = solveQr (n, p - 1, xOther, yk)
                        val r2 = Real.min (1.0, Real.max (0.0, 1.0 - #rss solK / tssK))
                      in
                        if 1.0 - r2 <= 1.0e~12 then Real.posInf else Real.max (1.0, 1.0 / (1.0 - r2))
                      end
                  end)
            end

        (* Durbin-Watson statistic *)
        val dw =
          if n < 2 then 2.0
          else
            let
              fun sumDiff (i, acc) =
                if i >= n then acc
                else
                  let val d = RealVector.sub (u, i) - RealVector.sub (u, i - 1)
                  in sumDiff (i + 1, acc + d * d) end
              val denom = RealVector.foldl (fn (v, a) => a + v * v) 0.0 u
            in
              if denom <= 0.0 then 2.0 else sumDiff (1, 0.0) / denom
            end
      in
        {
          leverage = T.fromRealVector ([n], lev),
          cooksD = T.fromRealVector ([n], RealArray.vector cooksArr),
          dffits = T.fromRealVector ([n], RealArray.vector dffitsArr),
          studentizedResid = T.fromRealVector ([n], RealArray.vector studArr),
          vif = T.fromRealVector ([p], vifVec),
          durbinWatson = dw
        }
      end)

  fun auxLmChiSq (n : int, k : int, zVec : RealVector.vector, target : RealVector.vector)
    : {stat : real, df : int, pValue : real} =
    let
      val sol = solveQr (n, k, zVec, target)
      val rank = #rank sol
      val df = rank - 1
      val () =
        if df < 1 orelse n <= rank then
          StatsError.fail (StatsError.InsufficientData, "insufficient degrees of freedom for auxiliary regression test")
        else ()
      val meanT = RealVector.foldl op + 0.0 target / Real.fromInt n
      val tss = RealVector.foldl (fn (v, a) => let val d = v - meanT in a + d * d end) 0.0 target
      val r2 = if tss > 0.0 then Real.min (1.0, Real.max (0.0, 1.0 - #rss sol / tss)) else 0.0
      val stat = Real.fromInt n * r2
      val pVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) stat
    in
      {stat = stat, df = df, pValue = pVal}
    end

  fun activeNonConstIndices (n : int, p : int, xv : RealVector.vector, aliased : bool vector) : int vector =
    let
      fun collect (j, acc) =
        if j >= p then Vector.fromList (List.rev acc)
        else if Vector.sub (aliased, j) orelse isColConstant (n, p, xv, j) then collect (j + 1, acc)
        else collect (j + 1, j :: acc)
    in
      collect (0, [])
    end

  fun breuschPagan (fit : ols_fit) =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val p = #p fit
        val xUsed = #xUsed fit
        val active = activeNonConstIndices (n, p, xUsed, #aliased fit)
        val na = Vector.length active
        val () = if na < 1 then StatsError.fail (StatsError.InsufficientData, "breuschPagan requires at least one non-constant predictor") else ()
        val zCols = 1 + na
        val zVec = RealVector.tabulate (n * zCols, fn idx =>
          let val i = idx div zCols val c = idx mod zCols
          in if c = 0 then 1.0 else RealVector.sub (xUsed, i * p + Vector.sub (active, c - 1)) end)
        val e2 = RealVector.map (fn r => r * r) (#residUsed fit)
      in
        auxLmChiSq (n, zCols, zVec, e2)
      end)

  fun whiteTest (fit : ols_fit) =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val p = #p fit
        val xUsed = #xUsed fit
        val active = activeNonConstIndices (n, p, xUsed, #aliased fit)
        val na = Vector.length active
        val () = if na < 1 then StatsError.fail (StatsError.InsufficientData, "whiteTest requires at least one non-constant predictor") else ()
        (* Standardize active columns before squaring/multiplying to avoid overflow/ill-conditioning *)
        val stdCols = Vector.tabulate (na, fn k =>
          let
            val orig = Vector.sub (active, k)
            val col = RealVector.tabulate (n, fn i => RealVector.sub (xUsed, i * p + orig))
            val mu = RealVector.foldl op + 0.0 col / Real.fromInt n
            val sd = Math.sqrt (Real.max (1.0e~24, RealVector.foldl (fn (v, a) => let val d = v - mu in a + d * d end) 0.0 col / Real.fromInt n))
          in RealVector.map (fn v => (v - mu) / sd) col end)
        val nQuad = na * (na + 1) div 2
        val zCols = 1 + na + nQuad
        val () =
          if zCols > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "White test expanded features exceed maxFeatures")
          else ()
        val pairs =
          let
            fun build (a, b, acc) =
              if a >= na then Vector.fromList (List.rev acc)
              else if b >= na then build (a + 1, a + 1, acc)
              else build (a, b + 1, (a, b) :: acc)
          in build (0, 0, []) end
        val zVec = RealVector.tabulate (n * zCols, fn idx =>
          let
            val i = idx div zCols
            val c = idx mod zCols
          in
            if c = 0 then 1.0
            else if c <= na then RealVector.sub (Vector.sub (stdCols, c - 1), i)
            else
              let val (a, b) = Vector.sub (pairs, c - 1 - na)
              in RealVector.sub (Vector.sub (stdCols, a), i) * RealVector.sub (Vector.sub (stdCols, b), i) end
          end)
        val e2 = RealVector.map (fn r => r * r) (#residUsed fit)
      in
        auxLmChiSq (n, zCols, zVec, e2)
      end)

  fun ramseyReset {power : int} (fit : ols_fit) =
    translateBoundary (fn () =>
      let
        val () =
          if power < 2 then StatsError.fail (StatsError.InvalidConfig, "ramseyReset power must be >= 2")
          else if power > #maxOrder lim then StatsError.fail (StatsError.LimitExceeded, "ramseyReset power exceeds maxOrder")
          else ()
        val n = #n fit
        val p = #p fit
        val xUsed = #xUsed fit
        val yUsed = #yUsed fit
        val yhat = RealVector.tabulate (n, fn i => RealVector.sub (yUsed, i) - RealVector.sub (#residUsed fit, i))
        val mu = RealVector.foldl op + 0.0 yhat / Real.fromInt n
        val sd = Math.sqrt (RealVector.foldl (fn (v, a) => let val d = v - mu in a + d * d end) 0.0 yhat / Real.fromInt n)
        val () = if sd <= 1.0e~14 then StatsError.fail (StatsError.InsufficientData, "fitted values are constant") else ()
        val z = RealVector.map (fn v => (v - mu) / sd) yhat
        val nExtra = power - 1
        val zCols = p + nExtra
        val () =
          if zCols > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "ramseyReset expanded features exceed maxFeatures")
          else ()
        val xAug = RealVector.tabulate (n * zCols, fn idx =>
          let val i = idx div zCols val c = idx mod zCols
          in
            if c < p then RealVector.sub (xUsed, i * p + c)
            else Math.pow (RealVector.sub (z, i), Real.fromInt (c - p + 2))
          end)
        val augSol = solveQr (n, zCols, xAug, yUsed)
        val df1 = #rank augSol - #rank fit
        val df2 = #nEff fit - #rank augSol
        val () =
          if df1 < 1 orelse df2 < 1 then
            StatsError.fail (StatsError.InsufficientData, "insufficient degrees of freedom for RESET test")
          else ()
        val rssBase = #rss fit
        val rssAug = #rss augSol
        val diffRss = Real.max (0.0, rssBase - rssAug)
        val fStat =
          if rssAug > 0.0 then (diffRss / Real.fromInt df1) / (rssAug / Real.fromInt df2)
          else if diffRss > 0.0 then Real.posInf
          else 0.0
        val pVal =
          if not (Real.isFinite fStat) then 0.0
          else Dist.sf (Dist.FisherF {df1 = Real.fromInt df1, df2 = Real.fromInt df2}) fStat
      in
        {fStat = fStat, df1 = df1, df2 = df2, pValue = pVal}
      end)

  fun breuschGodfrey {lags : int} (fit : ols_fit) =
    translateBoundary (fn () =>
      let
        val () =
          if lags < 1 then StatsError.fail (StatsError.InvalidConfig, "breuschGodfrey lags must be >= 1")
          else if lags > #maxLag lim then StatsError.fail (StatsError.LimitExceeded, "breuschGodfrey lags exceeds maxLag")
          else ()
        val n = #n fit
        val p = #p fit
        val () =
          if n <= #rank fit + lags then
            StatsError.fail (StatsError.InsufficientData, "insufficient observations for Breusch-Godfrey test")
          else ()
        val u = #residUsed fit
        val xUsed = #xUsed fit
        val zCols = p + lags
        val () =
          if zCols > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "breuschGodfrey expanded features exceed maxFeatures")
          else ()
        val zVec = RealVector.tabulate (n * zCols, fn idx =>
          let val i = idx div zCols val c = idx mod zCols
          in
            if c < p then RealVector.sub (xUsed, i * p + c)
            else
              let val lag = c - p + 1
              in if i >= lag then RealVector.sub (u, i - lag) else 0.0 end
          end)
        val auxSol = solveQr (n, zCols, zVec, u)
        val tss = RealVector.foldl (fn (v, a) => a + v * v) 0.0 u
        val r2 = if tss > 0.0 then Real.min (1.0, Real.max (0.0, 1.0 - #rss auxSol / tss)) else 0.0
        val stat = Real.fromInt n * r2
        val pVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt lags}) stat
      in
        {stat = stat, df = lags, pValue = pVal}
      end)

  fun waldLinear {rMat : T.f64, qVec : T.f64} (fit : ols_fit) =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val (m, c) =
          case T.shape rMat of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "rMat must be a 2-D [m, p] tensor")
        val mq =
          case T.shape qVec of
            [r] => r
          | _ => StatsError.fail (StatsError.ShapeMismatch, "qVec must be a 1-D [m] tensor")
        val () =
          if m <= 0 then StatsError.fail (StatsError.EmptyData, "rMat must have at least 1 restriction")
          else if c <> p orelse mq <> m then
            StatsError.fail (StatsError.ShapeMismatch, "rMat / qVec dimensions mismatch model parameters")
          else ()
        val rv = T.toRealVector rMat
        val qv = T.toRealVector qVec
        val () = checkFiniteVec ("rMat", rv)
        val () = checkFiniteVec ("qVec", qv)
        val aliased = #aliased fit
        val () =
          let
            fun chk i =
              if i >= m then ()
              else
                let
                  fun chkJ j =
                    if j >= p then ()
                    else if Vector.sub (aliased, j) andalso Real.abs (RealVector.sub (rv, i * p + j)) > 1.0e~12 then
                      StatsError.fail (StatsError.RankDeficient, "linear restriction involves aliased parameter")
                    else chkJ (j + 1)
                in chkJ 0; chk (i + 1) end
          in chk 0 end
        val beta = #beta fit
        val diff = T.fromRealVector ([m], RealVector.tabulate (m, fn i =>
          let
            fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (rv, i * p + j) * RealVector.sub (beta, j))
          in dot (0, 0.0) - RealVector.sub (qv, i) end))
        val vMat = T.fromRealVector ([p, p], #cov fit)
        val rV = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = rMat, b = vMat, beta = 0.0, c = NONE}
        val rVrT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = rV, b = rMat, beta = 0.0, c = NONE}
        val z = L.solve (rVrT, diff)
        val stat = Real.max (0.0, B.dot (diff, z))
        val pVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt m}) stat
      in
        {stat = stat, df = m, pValue = pVal}
      end)

  (* ---- Robust M and MM Regression ---- *)

  fun sortRealVec (v : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length v
      val arr = RealArray.array (n, 0.0)
      val () = RealArray.copyVec {src = v, dst = arr, di = 0}
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = RealArray.array (hi - lo, 0.0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (RealArray.update (tmp, k, RealArray.sub (arr, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (RealArray.update (tmp, k, RealArray.sub (arr, i)); merge (i + 1, j, k + 1))
              else
                let val vi = RealArray.sub (arr, i) val vj = RealArray.sub (arr, j)
                in if vi <= vj then (RealArray.update (tmp, k, vi); merge (i + 1, j, k + 1))
                   else (RealArray.update (tmp, k, vj); merge (i, j + 1, k + 1)) end
            val () = merge (lo, mid, 0)
            fun cp k = if k >= hi - lo then () else (RealArray.update (arr, lo + k, RealArray.sub (tmp, k)); cp (k + 1))
          in cp 0 end
      val () = sortSlice (0, n)
    in
      RealArray.vector arr
    end

  val medianSorted = StatsInternal.medianSorted
  val madScale = StatsInternal.madScale
  val madCenteredZero = StatsInternal.madCenteredZero

  fun validateRobustNorm (norm : robust_norm) : unit =
    case norm of
      NormHuber k =>
        if not (Real.isFinite k) orelse k <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "Huber constant k must be finite and > 0")
        else ()
    | NormTukey c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "Tukey constant c must be finite and > 0")
        else ()
    | NormAndrews a =>
        if not (Real.isFinite a) orelse a <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "Andrews constant a must be finite and > 0")
        else ()
    | NormHampel (a, b, c) =>
        if not (Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c) orelse
           a <= 0.0 orelse b < a orelse c <= b then
          StatsError.fail (StatsError.InvalidConfig, "Hampel constants must satisfy 0 < a <= b < c")
        else ()

  fun robustEval (norm : robust_norm, t : real) : real * real * real =
    (* Returns (weight(t), psi(t), psi'(t)) *)
    case norm of
      NormHuber k =>
        let val at = Real.abs t
        in
          if at <= k then (1.0, t, 1.0)
          else (k / at, if t >= 0.0 then k else ~k, 0.0)
        end
    | NormTukey c =>
        let val at = Real.abs t
        in
          if at >= c then (0.0, 0.0, 0.0)
          else
            let
              val u = t / c
              val u2 = u * u
              val w = (1.0 - u2) * (1.0 - u2)
              val dp = (1.0 - u2) * (1.0 - 5.0 * u2)
            in (w, t * w, dp) end
        end
    | NormAndrews a =>
        let val at = Real.abs t
        in
          if Real.== (at, 0.0) then (1.0, 0.0, 1.0)
          else if at >= a * Math.pi then (0.0, 0.0, 0.0)
          else
            let val u = t / a
            in (Math.sin u / u, a * Math.sin u, Math.cos u) end
        end
    | NormHampel (a, b, c) =>
        let
          val at = Real.abs t
          val sgn = if t >= 0.0 then 1.0 else ~1.0
        in
          if Real.== (at, 0.0) then (1.0, 0.0, 1.0)
          else if at <= a then (1.0, t, 1.0)
          else if at <= b then (a / at, sgn * a, 0.0)
          else if at < c then
            let val p = sgn * a * (c - at) / (c - b)
            in (p / t, p, ~a / (c - b)) end
          else (0.0, 0.0, 0.0)
        end

  fun robustCovariance (n : int, p : int, rank : int, xv : RealVector.vector, aliased : bool vector,
                        r : RealVector.vector, s : real, norm : robust_norm) : RealVector.vector =
    let
      val psiArr = RealArray.array (n, 0.0)
      val dPsiArr = RealArray.array (n, 0.0)
      fun fill i =
        if i >= n then ()
        else
          let val (_, ps, dps) = robustEval (norm, RealVector.sub (r, i) / s)
          in RealArray.update (psiArr, i, ps); RealArray.update (dPsiArr, i, dps); fill (i + 1) end
      val () = fill 0
      val psiV = RealArray.vector psiArr
      val dPsiV = RealArray.vector dPsiArr
      val activeCols =
        let fun col (j, acc) = if j >= p then Vector.fromList (List.rev acc)
                               else if Vector.sub (aliased, j) then col (j + 1, acc)
                               else col (j + 1, j :: acc)
        in col (0, []) end
      val na = Vector.length activeCols
      val covArr = RealArray.array (p * p, 0.0)
      val () =
        if na = 0 then ()
        else
          let
            val dfR = Real.fromInt (Int.max (1, n - rank))
            val kScale = Real.fromInt n / dfR
            val meanD = RealVector.foldl op + 0.0 dPsiV / Real.fromInt n
            val xA = T.fromRealVector ([n, na], RealVector.tabulate (n * na, fn idx =>
              RealVector.sub (xv, (idx div na) * p + Vector.sub (activeCols, idx mod na))))
            (* Bread: (X^T diag(psi') X)^-1 if SPD, else fallback to mean(psi') * (X^T X) *)
            val xD = T.fromRealVector ([n, na], RealVector.tabulate (n * na, fn idx =>
              RealVector.sub (dPsiV, idx div na) * RealVector.sub (xv, (idx div na) * p + Vector.sub (activeCols, idx mod na))))
            val breadRaw = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xD, b = xA, beta = 0.0, c = NONE}
            val breadInv =
              (let val chol = L.cholesky {uplo = L.Lower} breadRaw
               in L.choleskyInv {uplo = L.Lower} chol end)
              handle _ =>
                let
                  val mD = Real.max (1.0e~6, Real.abs meanD)
                  val xtx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = mD, a = xA, b = xA, beta = 0.0, c = NONE}
                in L.pinv {rcond = SOME 1.0e~12} xtx end
            val xPsi = T.fromRealVector ([n, na], RealVector.tabulate (n * na, fn idx =>
              s * RealVector.sub (psiV, idx div na) * RealVector.sub (xv, (idx div na) * p + Vector.sub (activeCols, idx mod na))))
            val meat = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = kScale, a = xPsi, b = xPsi, beta = 0.0, c = NONE}
            val bM = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = breadInv, b = meat, beta = 0.0, c = NONE}
            val covA = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bM, b = breadInv, beta = 0.0, c = NONE}
            val covAV = T.toRealVector covA
            fun scatter a =
              if a >= na then ()
              else
                let
                  val oa = Vector.sub (activeCols, a)
                  fun scB b =
                    if b >= na then ()
                    else
                      let val ob = Vector.sub (activeCols, b)
                      in RealArray.update (covArr, oa * p + ob, 0.5 * (RealVector.sub (covAV, a * na + b) + RealVector.sub (covAV, b * na + a)));
                         scB (b + 1) end
                in scB 0; scatter (a + 1) end
          in
            scatter 0
          end
    in
      RealArray.vector covArr
    end

  fun irlsRobust (norm : robust_norm, maxIter : int, tol : real, updateScale : bool,
                  n : int, p : int, xv : RealVector.vector, yv : RealVector.vector,
                  initBeta : RealVector.vector, initScale : real, initAliased : bool vector, initRank : int)
    : RealVector.vector * real * bool vector * int =
    let
      fun residFor beta = RealVector.tabulate (n, fn i =>
        let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, i * p + j) * RealVector.sub (beta, j))
        in RealVector.sub (yv, i) - dot (0, 0.0) end)
      fun loop (iter, beta, s, aliased, rank) =
        if iter >= maxIter then (beta, s, aliased, rank)
        else
          let
            val r = residFor beta
            val sCur = if updateScale then madCenteredZero r else s
            val sqW = RealVector.tabulate (n, fn i =>
              let val (wi, _, _) = robustEval (norm, RealVector.sub (r, i) / sCur)
              in Math.sqrt (Real.max (0.0, wi)) end)
            val xW = RealVector.tabulate (n * p, fn idx => RealVector.sub (xv, idx) * RealVector.sub (sqW, idx div p))
            val yW = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) * RealVector.sub (sqW, i))
            val sol = solveQr (n, p, xW, yW)
          in
            if #rank sol = 0 then (beta, sCur, aliased, rank)
            else
              let
                val betaNew = #beta sol
                val diff =
                  let
                    fun mx (j, acc) =
                      if j >= p then acc
                      else
                        let
                          val d = Real.abs (RealVector.sub (betaNew, j) - RealVector.sub (beta, j))
                          val sc = Real.max (1.0, Real.abs (RealVector.sub (beta, j)))
                        in mx (j + 1, Real.max (acc, d / sc)) end
                  in mx (0, 0.0) end
              in
                if diff <= tol then (betaNew, sCur, #aliased sol, #rank sol)
                else loop (iter + 1, betaNew, sCur, #aliased sol, #rank sol)
              end
          end
    in
      loop (0, initBeta, initScale, initAliased, initRank)
    end

  fun fitRobustM {norm : robust_norm, maxIter : int, tol : real} {x, y, featureNames} : robust_fit =
    translateBoundary (fn () =>
      let
        val () = validateRobustNorm norm
        val () =
          if maxIter < 1 then StatsError.fail (StatsError.InvalidConfig, "maxIter must be >= 1")
          else if maxIter > #maxIter lim then StatsError.fail (StatsError.LimitExceeded, "maxIter exceeds limit")
          else if not (Real.isFinite tol) orelse tol <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "tol must be finite and > 0")
          else ()
        val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
        val initSol = solveQr (n, p, xv, yv)
        val s0 = madCenteredZero (#resid initSol)
        val (beta, sHat, aliased, rank) =
          irlsRobust (norm, maxIter, tol, true, n, p, xv, yv, #beta initSol, s0, #aliased initSol, #rank initSol)
        val rFinal = RealVector.tabulate (n, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, i * p + j) * RealVector.sub (beta, j))
          in RealVector.sub (yv, i) - dot (0, 0.0) end)
        val cov = robustCovariance (n, p, rank, xv, aliased, rFinal, sHat, norm)
      in
        {
          n = n,
          p = p,
          rank = rank,
          featureNames = fNames,
          beta = beta,
          aliased = aliased,
          cov = cov,
          alpha = 0.05
        }
      end)

  (* Yohai (1987) / Salibian-Barrera & Yohai (2006) Fast-S + MM-estimator *)
  fun fitRobustMm {seed : Word64.word} {x, y, featureNames} : robust_fit =
    translateBoundary (fn () =>
      let
        val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
        val initSol = solveQr (n, p, xv, yv)
        val rank = #rank initSol
        val () = if rank = 0 then StatsError.fail (StatsError.RankDeficient, "design matrix has rank 0") else ()

        (* Tukey biweight S-estimator rho0(u) = min(1, 3*u^2 - 3*u^4 + u^6) with c0 = 1.54764 => E[rho0(Z)] = 0.5 *)
        val c0 = 1.54764
        val c1 = 4.685
        fun rho0 t =
          let val u = Real.abs t / c0
          in
            if u >= 1.0 then 1.0
            else let val u2 = u * u in u2 * (3.0 + u2 * (~3.0 + u2)) end
          end
        fun meanRho0 (r : RealVector.vector, s : real) : real =
          RealVector.foldl (fn (ri, acc) => acc + rho0 (ri / s)) 0.0 r / Real.fromInt n
        fun solveMScale (r : RealVector.vector, sInit : real) : real =
          if meanRho0 (r, 1.0e~12) <= 0.5 then 1.0e~12
          else
            let
              val s0 = Real.max (1.0e~12, sInit)
              fun step (k, s) =
                if k >= 40 then s
                else
                  let
                    val m = meanRho0 (r, s)
                    val sNext = s * Math.sqrt (Real.max (0.0, m / 0.5))
                  in
                    if Real.abs (m - 0.5) <= 1.0e~10 orelse sNext <= 1.0e~12 then Real.max (1.0e~12, sNext)
                    else step (k + 1, sNext)
                  end
              val sEst = step (0, s0)
            in
              if Real.abs (meanRho0 (r, sEst) - 0.5) <= 1.0e~8 then sEst
              else
                let
                  (* meanRho0(r, s) is strictly decreasing in s: find lo with f(lo) >= 0.5 and hi with f(hi) <= 0.5 *)
                  fun bracketLo (k, s) =
                    if k >= 80 orelse s <= 1.0e~12 then 1.0e~12
                    else if meanRho0 (r, s) >= 0.5 then s
                    else bracketLo (k + 1, 0.5 * s)
                  fun bracketHi (k, s) =
                    if k >= 80 orelse not (Real.isFinite s) then s
                    else if meanRho0 (r, s) <= 0.5 then s
                    else bracketHi (k + 1, 2.0 * s)
                  val lo = if meanRho0 (r, sEst) >= 0.5 then sEst else bracketLo (0, 0.5 * sEst)
                  val hi = if meanRho0 (r, sEst) <= 0.5 then sEst else bracketHi (0, 2.0 * sEst)
                  fun bisect (k, a, b) =
                    if k >= 60 orelse Real.abs (b - a) <= 1.0e~12 * Real.max (1.0, a) then 0.5 * (a + b)
                    else
                      let val mid = 0.5 * (a + b)
                      in if meanRho0 (r, mid) > 0.5 then bisect (k + 1, mid, b) else bisect (k + 1, a, mid) end
                in
                  if not (Real.isFinite hi) orelse lo >= hi then sEst else bisect (0, lo, hi)
                end
            end

        fun residFor beta = RealVector.tabulate (n, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, i * p + j) * RealVector.sub (beta, j))
          in RealVector.sub (yv, i) - dot (0, 0.0) end)

        (* Draw N elemental subsets of size rank using Fisher-Yates partial shuffle *)
        val nSub = Int.min (250, Int.max (40, 20 * rank))
        val rng0 = Random.fromSeed seed
        val permAll = Array.tabulate (n, fn i => i)
        fun drawSub (g : Random.gen) : int list * Random.gen =
          let
            fun step (k, curG) =
              if k >= rank then curG
              else
                let
                  val (u, g') = Random.int (k, n - 1) curG
                  val tmp = Array.sub (permAll, k)
                in
                  Array.update (permAll, k, Array.sub (permAll, u));
                  Array.update (permAll, u, tmp);
                  step (k + 1, g')
                end
            val g' = step (0, g)
          in
            (List.tabulate (rank, fn k => Array.sub (permAll, k)), g')
          end

        val initR = residFor (#beta initSol)
        val initS = solveMScale (initR, madCenteredZero initR)

        fun evalSubsets (sIdx, g, bestBeta, bestS) =
          if sIdx >= nSub then (bestBeta, bestS)
          else
            let
              val (rows, g') = drawSub g
              val rowV = Vector.fromList rows
              val xSub = RealVector.tabulate (rank * p, fn idx =>
                RealVector.sub (xv, Vector.sub (rowV, idx div p) * p + (idx mod p)))
              val ySub = RealVector.tabulate (rank, fn k => RealVector.sub (yv, Vector.sub (rowV, k)))
              val subSol = solveQr (rank, p, xSub, ySub)
              val candB = #beta subSol
              (* 2 fast I-steps of Tukey c0 *)
              val s0 = madCenteredZero (residFor candB)
              val (b2, _, _, _) = irlsRobust (NormTukey c0, 2, 1.0e~4, true, n, p, xv, yv, candB, s0, #aliased initSol, rank)
              val r2 = residFor b2
              (* Check if b2 improves bestS before full M-scale solve *)
              val (nextBestB, nextBestS) =
                if meanRho0 (r2, bestS) < 0.5 then
                  let val s2 = solveMScale (r2, madCenteredZero r2)
                  in if s2 < bestS then (b2, s2) else (bestBeta, bestS) end
                else (bestBeta, bestS)
            in
              evalSubsets (sIdx + 1, g', nextBestB, nextBestS)
            end

        val (bestSBeta, bestSScale) =
          if n <= rank then (#beta initSol, initS)
          else evalSubsets (0, rng0, #beta initSol, initS)

        (* Refine S-estimate *)
        val (betaS, _, _, _) = irlsRobust (NormTukey c0, 30, 1.0e~6, true, n, p, xv, yv, bestSBeta, bestSScale, #aliased initSol, rank)
        val sFinal = solveMScale (residFor betaS, bestSScale)

        (* Stage 2: MM-step holding sFinal fixed with Tukey c1 = 4.685 for 95% Gaussian efficiency *)
        val mmNorm = NormTukey c1
        val (betaMm, _, aliasedMm, rankMm) =
          irlsRobust (mmNorm, 100, 1.0e~8, false, n, p, xv, yv, betaS, sFinal, #aliased initSol, rank)
        val rFinal = residFor betaMm
        val cov = robustCovariance (n, p, rankMm, xv, aliasedMm, rFinal, sFinal, mmNorm)
      in
        {
          n = n,
          p = p,
          rank = rankMm,
          featureNames = fNames,
          beta = betaMm,
          aliased = aliasedMm,
          cov = cov,
          alpha = 0.05
        }
      end)

  fun robustCoefTable (fit : robust_fit) : coef_row vector =
    translateBoundary (fn () =>
      buildCoefTable (#p fit, Int.max (0, #n fit - #rank fit), #alpha fit,
                      #featureNames fit, #beta fit, #cov fit, #aliased fit))

  (* ---- Portnoy-Koenker (1997) Frisch-Newton Quantile Regression ---- *)

  fun rhoTau (tau : real, r : real) : real =
    if r >= 0.0 then tau * r else (tau - 1.0) * r

  (* Core Mehrotra predictor-corrector Frisch-Newton IPM on full-rank active design xA [n, r] *)
  fun solveFrischNewton (n : int, r : int, xA : RealVector.vector, yv : RealVector.vector,
                         tau : real, initBeta : RealVector.vector)
    : RealVector.vector * real =
    let
      (* Scale y and columns of xA for conditioning *)
      val yScale = Real.max (1.0, RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 yv)
      val colScale = RealVector.tabulate (r, fn j =>
        let
          fun loop (i, mx) = if i >= n then mx else loop (i + 1, Real.max (mx, Real.abs (RealVector.sub (xA, i * r + j))))
          val m = loop (0, 0.0)
        in if m <= 0.0 then 1.0 else m end)
      val xsRaw = RealVector.tabulate (n * r, fn idx => RealVector.sub (xA, idx) / RealVector.sub (colScale, idx mod r))
      val ys = RealVector.map (fn v => v / yScale) yv
      val xsRawTen = T.fromRealVector ([n, r], xsRaw)
      val {q = qPre, r = rPre} = L.qr {mode = L.QrReduced} xsRawTen
      val rPreV = T.toRealVector rPre
      val maxPreDiag =
        let fun m (j, acc) = if j >= r then acc else m (j + 1, Real.max (acc, Real.abs (RealVector.sub (rPreV, j * r + j))))
        in m (0, 0.0) end
      val minPreDiag =
        let fun m (j, acc) = if j >= r then acc else m (j + 1, Real.min (acc, Real.abs (RealVector.sub (rPreV, j * r + j))))
        in m (0, Real.posInf) end
      val useQrPre = maxPreDiag > 0.0 andalso minPreDiag > 1.0e~12 * maxPreDiag
      val (xTen, xs, initBetaWork) =
        let
          val initScaled = RealVector.tabulate (r, fn j => RealVector.sub (initBeta, j) * RealVector.sub (colScale, j) / yScale)
        in
          if useQrPre then
            (qPre, T.toRealVector qPre,
             T.toRealVector (B.mv (rPre, T.fromRealVector ([r], initScaled))))
          else
            (xsRawTen, xsRaw, initScaled)
        end

      val bVec = RealVector.tabulate (r, fn j =>
        let fun s (i, acc) = if i >= n then (1.0 - tau) * acc else s (i + 1, acc + RealVector.sub (xs, i * r + j))
        in s (0, 0.0) end)

      (* Initialize x = 1 - tau, s = tau, beta = preconditioned initBeta, w/z strictly positive with y - X*beta = w - z *)
      val xArr = RealArray.array (n, 1.0 - tau)
      val sArr = RealArray.array (n, tau)
      val betaArr = RealArray.tabulate (r, fn j => RealVector.sub (initBetaWork, j))
      val wArr = RealArray.array (n, 0.0)
      val zArr = RealArray.array (n, 0.0)
      val () =
        let
          val r0 = RealVector.tabulate (n, fn i =>
            let fun dot (j, acc) = if j >= r then acc else dot (j + 1, acc + RealVector.sub (xs, i * r + j) * RealArray.sub (betaArr, j))
            in RealVector.sub (ys, i) - dot (0, 0.0) end)
          val maxR0 = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 r0
          val eps0 = Real.max (1.0, 0.1 * maxR0)
          fun initI i =
            if i >= n then ()
            else
              let
                val ri = RealVector.sub (r0, i)
                val wi = if ri >= 0.0 then ri + eps0 else eps0
                val zi = wi - ri
              in
                RealArray.update (wArr, i, wi);
                RealArray.update (zArr, i, zi);
                initI (i + 1)
              end
        in initI 0 end

      fun maxStep (vArr : RealArray.array, dVec : RealVector.vector) : real =
        let
          fun loop (i, a) =
            if i >= n then a
            else
              let val di = RealVector.sub (dVec, i)
              in
                if di < 0.0 then
                  let val cand = ~(RealArray.sub (vArr, i)) / di
                  in loop (i + 1, if cand < a then cand else a) end
                else loop (i + 1, a)
              end
        in
          Real.max (0.0, loop (0, 1.0))
        end

      val bInf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 bVec

      fun ipmStep iter =
        let
          (* Compute gap, dual feasibility, and KKT residuals *)
          val gap =
            let fun loop (i, acc) = if i >= n then acc else
                  loop (i + 1, acc + RealArray.sub (xArr, i) * RealArray.sub (zArr, i) +
                                     RealArray.sub (sArr, i) * RealArray.sub (wArr, i))
            in loop (0, 0.0) end
          val r1 = RealVector.tabulate (r, fn j =>
            let fun s (i, acc) = if i >= n then RealVector.sub (bVec, j) - acc else
                  s (i + 1, acc + RealVector.sub (xs, i * r + j) * RealArray.sub (xArr, i))
            in s (0, 0.0) end)
          val r1Inf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 r1
          val (primalObj, dualObj) =
            let
              fun loop (i, pAcc, dAcc) =
                if i >= n then (pAcc, dAcc)
                else
                  let
                    fun dot (j, acc) = if j >= r then acc else dot (j + 1, acc + RealVector.sub (xs, i * r + j) * RealArray.sub (betaArr, j))
                    val ri = RealVector.sub (ys, i) - dot (0, 0.0)
                    val di = RealArray.sub (xArr, i) - (1.0 - tau)
                  in
                    loop (i + 1, pAcc + rhoTau (tau, ri), dAcc + RealVector.sub (ys, i) * di)
                  end
            in loop (0, 0.0, 0.0) end
          val objDiff = Real.abs (primalObj - dualObj)
          val sumScale = Real.max (1.0, Real.abs primalObj + Real.abs dualObj)
          val stopTol = Real.min (1.0e~12 * sumScale, Real.max (1.0e~14 * Real.fromInt n, 1.0e~10 / yScale))
          val maxIter = Int.min (200, #maxIter lim)
          val converged =
            Real.isFinite gap andalso Real.isFinite objDiff andalso Real.isFinite r1Inf
            andalso gap <= stopTol andalso objDiff <= stopTol
            andalso r1Inf <= 1.0e~7 * (1.0 + bInf)
        in
          if converged then
            let
              val betaWork = RealArray.vector betaArr
              val betaScaled =
                if useQrPre then
                  T.toRealVector (L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false}
                    (rPre, T.fromRealVector ([r], betaWork)))
                else betaWork
              val betaOut = RealVector.tabulate (r, fn j =>
                RealVector.sub (betaScaled, j) * yScale / RealVector.sub (colScale, j))
              val gapOut = objDiff * yScale
            in
              (betaOut, gapOut)
            end
          else if iter >= maxIter then
            StatsError.fail (StatsError.ConvergenceFailure,
              "solveFrischNewton: Frisch-Newton IPM failed to converge within " ^ Int.toString maxIter ^ " iterations")
          else
            let
              (* Residuals: r1 = b - X^T x (computed above), r2 = 1 - x - s, r3 = y - X beta - w + z *)
              val r2 = RealVector.tabulate (n, fn i => 1.0 - RealArray.sub (xArr, i) - RealArray.sub (sArr, i))
              val r3 = RealVector.tabulate (n, fn i =>
                let fun dot (j, acc) = if j >= r then acc else dot (j + 1, acc + RealVector.sub (xs, i * r + j) * RealArray.sub (betaArr, j))
                in RealVector.sub (ys, i) - dot (0, 0.0) - RealArray.sub (wArr, i) + RealArray.sub (zArr, i) end)

              val qVec = RealVector.tabulate (n, fn i =>
                let
                  val xi = RealArray.sub (xArr, i)
                  val si = RealArray.sub (sArr, i)
                  val zi = RealArray.sub (zArr, i)
                  val wi = RealArray.sub (wArr, i)
                  val den = zi * si + wi * xi
                in
                  if den <= 1.0e~300 then 1.0e~12
                  else Real.min (1.0e14, Real.max (1.0e~30, (xi * si) / den))
                end)
              val sqQ = RealVector.map Math.sqrt qVec
              val aQ = T.fromRealVector ([n, r], RealVector.tabulate (n * r, fn idx =>
                RealVector.sub (sqQ, idx div r) * RealVector.sub (xs, idx)))
              val {r = rQ, ...} = L.qr {mode = L.QrReduced} aQ
              val rQV = T.toRealVector rQ
              val maxDiag =
                let fun m (j, acc) = if j >= r then acc else m (j + 1, Real.max (acc, Real.abs (RealVector.sub (rQV, j * r + j))))
                in m (0, 0.0) end
              val minDiag =
                let fun m (j, acc) = if j >= r then acc else m (j + 1, Real.min (acc, Real.abs (RealVector.sub (rQV, j * r + j))))
                in m (0, Real.posInf) end
              val useReg = minDiag <= 1.0e~13 * Real.max (1.0, maxDiag)
              val xtxReg =
                if not useReg then rQ
                else
                  let
                    val xtx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = aQ, b = aQ, beta = 0.0, c = NONE}
                    val reg = Real.max (1.0e~14, 1.0e~12 * maxDiag * maxDiag)
                    val eyeR = B.scal (reg, T.identity D.f64 r)
                  in
                    L.cholesky {uplo = L.Upper} (T.add (xtx, eyeR))
                  end

              fun solveNormal (gammaXZ : RealVector.vector, gammaSW : RealVector.vector) =
                let
                  val xi = RealVector.tabulate (n, fn i =>
                    let
                      val xInv = 1.0 / RealArray.sub (xArr, i)
                      val sInv = 1.0 / RealArray.sub (sArr, i)
                    in
                      RealVector.sub (r3, i) + RealVector.sub (gammaXZ, i) * xInv -
                      (RealVector.sub (gammaSW, i) - RealArray.sub (wArr, i) * RealVector.sub (r2, i)) * sInv
                    end)
                  val rhs = T.fromRealVector ([r], RealVector.tabulate (r, fn j =>
                    let
                      fun s (i, acc) =
                        if i >= n then acc - RealVector.sub (r1, j)
                        else s (i + 1, acc + RealVector.sub (xs, i * r + j) * RealVector.sub (qVec, i) * RealVector.sub (xi, i))
                    in s (0, 0.0) end))
                  val u = L.solveTriangular {uplo = L.Upper, trans = B.Trans, unitDiag = false} (xtxReg, rhs)
                  val dBetaT = L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (xtxReg, u)
                  val dBeta = T.toRealVector dBetaT
                  val xDb = T.toRealVector (B.mv (xTen, dBetaT))
                  val dx = RealVector.tabulate (n, fn i =>
                    RealVector.sub (qVec, i) * (RealVector.sub (xi, i) - RealVector.sub (xDb, i)))
                  val ds = RealVector.tabulate (n, fn i => RealVector.sub (r2, i) - RealVector.sub (dx, i))
                  val dz = RealVector.tabulate (n, fn i =>
                    (RealVector.sub (gammaXZ, i) - RealArray.sub (zArr, i) * RealVector.sub (dx, i)) / RealArray.sub (xArr, i))
                  val dw = RealVector.tabulate (n, fn i =>
                    (RealVector.sub (gammaSW, i) - RealArray.sub (wArr, i) * RealVector.sub (ds, i)) / RealArray.sub (sArr, i))
                in
                  (dBeta, dx, ds, dz, dw)
                end

              (* Predictor (affine) step *)
              val gXZa = RealVector.tabulate (n, fn i => ~(RealArray.sub (xArr, i) * RealArray.sub (zArr, i)))
              val gSWa = RealVector.tabulate (n, fn i => ~(RealArray.sub (sArr, i) * RealArray.sub (wArr, i)))
              val (_, dxa, dsa, dza, dwa) = solveNormal (gXZa, gSWa)
              val apAff = Real.min (maxStep (xArr, dxa), maxStep (sArr, dsa))
              val adAff = Real.min (maxStep (zArr, dza), maxStep (wArr, dwa))
              val gapAff =
                let
                  fun loop (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val xN = RealArray.sub (xArr, i) + apAff * RealVector.sub (dxa, i)
                        val sN = RealArray.sub (sArr, i) + apAff * RealVector.sub (dsa, i)
                        val zN = RealArray.sub (zArr, i) + adAff * RealVector.sub (dza, i)
                        val wN = RealArray.sub (wArr, i) + adAff * RealVector.sub (dwa, i)
                      in loop (i + 1, acc + xN * zN + sN * wN) end
                in Real.max (0.0, loop (0, 0.0)) end
              val sigma =
                if gap <= 0.0 then 0.0
                else Math.pow (Real.min (1.0, gapAff / gap), 3.0)
              val mu = sigma * gap / Real.fromInt (2 * n)

              (* Corrector step *)
              val gXZc = RealVector.tabulate (n, fn i =>
                mu - RealArray.sub (xArr, i) * RealArray.sub (zArr, i) -
                RealVector.sub (dxa, i) * RealVector.sub (dza, i))
              val gSWc = RealVector.tabulate (n, fn i =>
                mu - RealArray.sub (sArr, i) * RealArray.sub (wArr, i) -
                RealVector.sub (dsa, i) * RealVector.sub (dwa, i))
              val (dBeta, dx, ds, dz, dw) = solveNormal (gXZc, gSWc)
              val stepFrac = 0.99995
              val ap = Real.min (1.0, stepFrac * Real.min (maxStep (xArr, dx), maxStep (sArr, ds)))
              val ad = Real.min (1.0, stepFrac * Real.min (maxStep (zArr, dz), maxStep (wArr, dw)))
              val () =
                let
                  fun updI i =
                    if i >= n then ()
                    else
                      (RealArray.update (xArr, i, Real.max (1.0e~30, RealArray.sub (xArr, i) + ap * RealVector.sub (dx, i)));
                       RealArray.update (sArr, i, Real.max (1.0e~30, RealArray.sub (sArr, i) + ap * RealVector.sub (ds, i)));
                       RealArray.update (zArr, i, Real.max (1.0e~30, RealArray.sub (zArr, i) + ad * RealVector.sub (dz, i)));
                       RealArray.update (wArr, i, Real.max (1.0e~30, RealArray.sub (wArr, i) + ad * RealVector.sub (dw, i)));
                       updI (i + 1))
                  fun updB j =
                    if j >= r then ()
                    else (RealArray.update (betaArr, j, RealArray.sub (betaArr, j) + ad * RealVector.sub (dBeta, j));
                          updB (j + 1))
                in updI 0; updB 0 end
            in
              ipmStep (iter + 1)
            end
        end
    in
      ipmStep 0
    end

  fun fitQuantile {tau, seMethod, bootstrapReps, seed, alpha} {x, y, featureNames} : quantile_fit =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite tau) orelse tau <= 0.0 orelse tau >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "tau must lie in (0, 1)")
          else ()
        val () = checkAlpha ("alpha", alpha)
        val mLower = String.map Char.toLower seMethod
        val () =
          if mLower = "nid" orelse mLower = "ker" orelse mLower = "boot" then ()
          else StatsError.fail (StatsError.InvalidConfig, "seMethod must be \"nid\", \"ker\", or \"boot\"")
        val () =
          if mLower = "boot" then
            if bootstrapReps < 2 then
              StatsError.fail (StatsError.InvalidConfig, "bootstrapReps must be >= 2 for \"boot\"")
            else if bootstrapReps > #maxDraws lim then
              StatsError.fail (StatsError.LimitExceeded, "bootstrapReps exceeds maxDraws limit")
            else ()
          else ()
        val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
        val olsSol = solveQr (n, p, xv, yv)
        val rank = #rank olsSol
        val () = if rank = 0 then StatsError.fail (StatsError.RankDeficient, "design matrix has rank 0") else ()
        val aliased = #aliased olsSol
        val activeCols =
          let fun col (j, acc) = if j >= p then Vector.fromList (List.rev acc)
                                 else if Vector.sub (aliased, j) then col (j + 1, acc)
                                 else col (j + 1, j :: acc)
          in col (0, []) end
        val xA = RealVector.tabulate (n * rank, fn idx =>
          RealVector.sub (xv, (idx div rank) * p + Vector.sub (activeCols, idx mod rank)))
        val initBetaA = RealVector.tabulate (rank, fn j => RealVector.sub (#beta olsSol, Vector.sub (activeCols, j)))

        val (betaA, dualityGap) = solveFrischNewton (n, rank, xA, yv, tau, initBetaA)
        val betaArr = RealArray.array (p, 0.0)
        val () = Vector.appi (fn (k, orig) => RealArray.update (betaArr, orig, RealVector.sub (betaA, k))) activeCols
        val betaFull = RealArray.vector betaArr

        val resid = RealVector.tabulate (n, fn i =>
          let fun dot (k, acc) = if k >= rank then acc else
                dot (k + 1, acc + RealVector.sub (xA, i * rank + k) * RealVector.sub (betaA, k))
          in RealVector.sub (yv, i) - dot (0, 0.0) end)

        (* Hall-Sheather (1988) bandwidth *)
        fun hallSheatherBw () =
          let
            val zTau = Dist.quantile stdNormal tau
            val phiTau = invSqrt2Pi * Math.exp (~0.5 * zTau * zTau)
            val zAlpha = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
            val num = 1.5 * phiTau * phiTau
            val den = 2.0 * zTau * zTau + 1.0
          in
            Math.pow (Real.fromInt n, ~1.0 / 3.0) * Math.pow (zAlpha, 2.0 / 3.0) * Math.pow (num / den, 1.0 / 3.0)
          end

        fun sandwichQuantile (fWeights : RealVector.vector) : RealVector.vector =
          let
            val xATen = T.fromRealVector ([n, rank], xA)
            val xtx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xATen, b = xATen, beta = 0.0, c = NONE}
            val xF = T.fromRealVector ([n, rank], RealVector.tabulate (n * rank, fn idx =>
              RealVector.sub (fWeights, idx div rank) * RealVector.sub (xA, idx)))
            val jMat = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xF, b = xATen, beta = 0.0, c = NONE}
            val jInv = (L.inv jMat) handle _ => L.pinv {rcond = SOME 1.0e~12} jMat
            val jX = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = tau * (1.0 - tau), a = jInv, b = xtx, beta = 0.0, c = NONE}
            val covA = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = jX, b = jInv, beta = 0.0, c = NONE}
          in
            T.toRealVector covA
          end

        val covA =
          if mLower = "nid" then
            let
              val hMax = 0.4 * Real.min (tau, 1.0 - tau)
              val h = Real.min (hMax, Real.max (Real.min (1.0e~4, 0.5 * hMax), hallSheatherBw ()))
              val tauLo = tau - h
              val tauHi = tau + h
              val (bLo, _) = solveFrischNewton (n, rank, xA, yv, tauLo, betaA)
              val (bHi, _) = solveFrischNewton (n, rank, xA, yv, tauHi, betaA)
              val dTau = tauHi - tauLo
              val epsFloor = Real.max (1.0e~8, 1.0e~6 * madScale resid)
              val fW = RealVector.tabulate (n, fn i =>
                let
                  fun dotDiff (k, acc) =
                    if k >= rank then acc
                    else dotDiff (k + 1, acc + RealVector.sub (xA, i * rank + k) * (RealVector.sub (bHi, k) - RealVector.sub (bLo, k)))
                  val diff = Real.max (epsFloor, dotDiff (0, 0.0))
                in dTau / diff end)
            in
              sandwichQuantile fW
            end
          else if mLower = "ker" then
            let
              val sortedR = sortRealVec resid
              val q25 = RealVector.sub (sortedR, Int.max (0, (n - 1) div 4))
              val q75 = RealVector.sub (sortedR, Int.min (n - 1, 3 * (n - 1) div 4))
              val iqrScale = (q75 - q25) / 1.3489795003921634
              val meanR = RealVector.foldl op + 0.0 resid / Real.fromInt n
              val sdR = Math.sqrt (Real.max (0.0, RealVector.foldl (fn (v, a) => let val d = v - meanR in a + d * d end) 0.0 resid / Real.fromInt (Int.max (1, n - 1))))
              val sScale = Real.max (1.0e~8, if iqrScale > 0.0 then Real.min (sdR, iqrScale) else sdR)
              val hMax = 0.4 * Real.min (tau, 1.0 - tau)
              val hProb = Real.min (hMax, Real.max (Real.min (1.0e~4, 0.5 * hMax), hallSheatherBw ()))
              val zSpan = Dist.quantile stdNormal (tau + hProb) - Dist.quantile stdNormal (tau - hProb)
              val h = Real.max (1.0e~8, zSpan * sScale)
              val fW = RealVector.map (fn r =>
                let val u = r / h in (invSqrt2Pi / h) * Math.exp (~0.5 * u * u) end) resid
            in
              sandwichQuantile fW
            end
          else
            (* Pairwise xy bootstrap (retries degenerate/unconverged draws up to bounded cap) *)
            let
              val bArr = RealArray.array (bootstrapReps * rank, 0.0)
              val maxAttempts = bootstrapReps * 4
              fun runBoot (b, attempts, g) =
                if b >= bootstrapReps then ()
                else
                  let
                    val idxs = Array.array (n, 0)
                    fun drawI (i, curG) =
                      if i >= n then curG
                      else
                        let val (u, g') = Random.int (0, n - 1) curG
                        in Array.update (idxs, i, u); drawI (i + 1, g') end
                    val g' = drawI (0, g)
                    val xBoot = RealVector.tabulate (n * rank, fn idx =>
                      RealVector.sub (xA, Array.sub (idxs, idx div rank) * rank + (idx mod rank)))
                    val yBoot = RealVector.tabulate (n, fn i => RealVector.sub (yv, Array.sub (idxs, i)))
                    val resOpt =
                      SOME (#1 (solveFrischNewton (n, rank, xBoot, yBoot, tau, betaA)))
                      handle StatsError.Error _ => NONE
                           | TensorError.TensorError _ => NONE
                  in
                    case resOpt of
                      SOME bHat =>
                        let
                          fun store k = if k >= rank then () else (RealArray.update (bArr, b * rank + k, RealVector.sub (bHat, k)); store (k + 1))
                        in store 0; runBoot (b + 1, attempts + 1, g') end
                    | NONE =>
                        if attempts + 1 < maxAttempts then runBoot (b, attempts + 1, g')
                        else
                          let
                            fun store k = if k >= rank then () else (RealArray.update (bArr, b * rank + k, RealVector.sub (betaA, k)); store (k + 1))
                          in store 0; runBoot (b + 1, attempts + 1, g') end
                  end
              val () = runBoot (0, 0, Random.fromSeed seed)
              val means = RealVector.tabulate (rank, fn k =>
                let fun s (b, acc) = if b >= bootstrapReps then acc / Real.fromInt bootstrapReps
                                     else s (b + 1, acc + RealArray.sub (bArr, b * rank + k))
                in s (0, 0.0) end)
              val denom = Real.fromInt (bootstrapReps - 1)
            in
              RealVector.tabulate (rank * rank, fn idx =>
                let
                  val a = idx div rank
                  val c = idx mod rank
                  val ma = RealVector.sub (means, a)
                  val mc = RealVector.sub (means, c)
                  fun s (b, acc) =
                    if b >= bootstrapReps then acc / denom
                    else s (b + 1, acc + (RealArray.sub (bArr, b * rank + a) - ma) * (RealArray.sub (bArr, b * rank + c) - mc))
                in s (0, 0.0) end)
            end

        val covFull = RealArray.array (p * p, 0.0)
        val () =
          let
            fun scA a =
              if a >= rank then ()
              else
                let
                  val oa = Vector.sub (activeCols, a)
                  fun scB b =
                    if b >= rank then ()
                    else
                      let val ob = Vector.sub (activeCols, b)
                      in RealArray.update (covFull, oa * p + ob, 0.5 * (RealVector.sub (covA, a * rank + b) + RealVector.sub (covA, b * rank + a)));
                         scB (b + 1) end
                in scB 0; scA (a + 1) end
          in scA 0 end
      in
        {
          n = n,
          p = p,
          rank = rank,
          tau = tau,
          featureNames = fNames,
          beta = betaFull,
          aliased = aliased,
          cov = RealArray.vector covFull,
          alpha = alpha,
          dualityGap = dualityGap
        }
      end)

  fun quantileCoefTable (fit : quantile_fit) : coef_row vector =
    translateBoundary (fn () =>
      buildCoefTable (#p fit, Int.max (0, #n fit - #rank fit), #alpha fit,
                      #featureNames fit, #beta fit, #cov fit, #aliased fit))

  fun quantilePredict (fit : quantile_fit) (xNew : T.f64) : T.f64 =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val (m, c) =
          case T.shape xNew of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if c <> p then
            StatsError.fail (StatsError.ShapeMismatch, "xNew column count must match model p")
          else if m > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "xNew row count exceeds maxSamples limit")
          else ()
        val xnv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xnv)
        val beta = #beta fit
      in
        T.fromRealVector ([m], RealVector.tabulate (m, fn i =>
          let
            val off = i * p
            fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xnv, off + j) * RealVector.sub (beta, j))
          in dot (0, 0.0) end))
      end)

  fun quantileDualityGap (fit : quantile_fit) : real =
    #dualityGap fit
end
