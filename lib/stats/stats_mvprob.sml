(* Exact bivariate Normal CDF (Genz 2004), Genz QMC multivariate Normal and
   Student-t rectangle probabilities (1992/1999), Studentized range (Tukey q),
   Marsaglia-Tsang-Wang Kolmogorov-Smirnov, and Marsaglia-Marsaglia
   Anderson-Darling distributions (docs/plans/math/nag/stats-g.md, P8.M2).

   Implements: STATS_MVPROB *)
structure StatsMvProb :> STATS_MVPROB =
struct
  type mv_prob_result = {
    probability : real,
    stdError : real,
    evaluations : int,
    rng : Random.gen
  }

  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val twoPi = 2.0 * Math.pi
  val sqrtTwoPi = Math.sqrt twoPi
  val invSqrtTwoPi = 1.0 / sqrtTwoPi
  val sqrt2 = Math.sqrt 2.0

  val gl20 = Integrate.gaussLegendre 20
  val gl32 = Integrate.gaussLegendre 32

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun clampProb (p : real) : real =
    if Real.isNan p then 0.0 else clamp (0.0, 1.0, p)

  fun phiCdf (x : real) : real =
    if Real.== (x, Real.negInf) then 0.0
    else if Real.== (x, Real.posInf) then 1.0
    else 0.5 * Special.erfc (~x / sqrt2)

  fun phiInv (p : real) : real =
    let val pc = clamp (1.0e~300, 1.0 - 1.0e~16, p)
    in Dist.quantile stdNormal pc end

  (* ---- Genz (2004) Exact Bivariate Normal Upper-Tail Probability P(X > dh, Y > dk) ---- *)

  fun bvnd (dh : real, dk : real, r : real) : real =
    if Real.== (dh, Real.posInf) orelse Real.== (dk, Real.posInf) then 0.0
    else if Real.== (dh, Real.negInf) then phiCdf (~dk)
    else if Real.== (dk, Real.negInf) then phiCdf (~dh)
    else if Real.== (r, 0.0) then phiCdf (~dh) * phiCdf (~dk)
    else if Real.abs r < 0.925 then
      let
        val h = dh
        val k = dk
        val hk = h * k
        val hs = 0.5 * (h * h + k * k)
        val asr = Math.asin r
        val nodes = #nodes gl20
        val weights = #weights gl20
        val m = RealVector.length nodes
        fun sumLp (i, acc) =
          if i >= m then acc
          else
            let
              val theta = 0.5 * asr * (RealVector.sub (nodes, i) + 1.0)
              val sn = Math.sin theta
              val cs2 = 1.0 - sn * sn
              val expo = (sn * hk - hs) / cs2
              val term = if expo < ~745.0 then 0.0 else Math.exp expo
            in
              sumLp (i + 1, acc + RealVector.sub (weights, i) * term)
            end
        val integral = 0.5 * asr * sumLp (0, 0.0) / twoPi
      in
        clampProb (integral + phiCdf (~h) * phiCdf (~k))
      end
    else
      let
        val h = dh
        val k = if r < 0.0 then ~dk else dk
        val hk = h * k
        val rAbs = Real.abs r
        val corr =
          if rAbs >= 1.0 then 0.0
          else
            let
              val aSq = (1.0 - rAbs) * (1.0 + rAbs)
              val a = Math.sqrt aSq
              val bs = (h - k) * (h - k)
              val c = (4.0 - hk) / 8.0
              val d = (12.0 - hk) / 16.0
              val asr0 = ~(bs / aSq + hk) / 2.0
              val bvn0 =
                if asr0 > ~100.0 then
                  a * Math.exp asr0 * (1.0 - c * (bs - aSq) * (1.0 - d * bs / 5.0) / 3.0 + c * d * aSq * aSq / 5.0)
                else 0.0
              val bvn1 =
                if ~hk < 100.0 then
                  let val b = Math.sqrt bs
                  in bvn0 - Math.exp (~hk / 2.0) * sqrtTwoPi * phiCdf (~b / a) * b * (1.0 - c * bs * (1.0 - d * bs / 5.0) / 3.0) end
                else bvn0
              val nodes = #nodes gl20
              val weights = #weights gl20
              val m = RealVector.length nodes
              val halfA = 0.5 * a
              fun remLp (i, acc) =
                if i >= m then acc
                else
                  let
                    val x = halfA * (RealVector.sub (nodes, i) + 1.0)
                    val xs = x * x
                    val rs = Math.sqrt (Real.max (0.0, 1.0 - xs))
                    val asr = ~(bs / xs + hk) / 2.0
                    val term =
                      if asr > ~100.0 then
                        let
                          val e1 = ~hk * (1.0 - rs) / (2.0 * (1.0 + rs))
                          val part1 = if e1 < ~745.0 then 0.0 else Math.exp e1 / rs
                          val part2 = 1.0 + c * xs * (1.0 + d * xs)
                        in Math.exp asr * (part1 - part2) end
                      else 0.0
                  in remLp (i + 1, acc + RealVector.sub (weights, i) * term) end
              val bvn2 = bvn1 + halfA * remLp (0, 0.0)
            in
              ~bvn2 / twoPi
            end
      in
        if r > 0.0 then
          clampProb (corr + phiCdf (~(Real.max (h, k))))
        else
          let
            val negCorr = ~corr
            val baseDiff =
              if k > h then
                if h >= 0.0 then phiCdf (~h) - phiCdf (~k)
                else phiCdf k - phiCdf h
              else 0.0
          in
            clampProb (negCorr + baseDiff)
          end
      end

  fun bivNormalCdf {x : real, y : real, rho : real} : real =
    let
      val () =
        if Real.isNan x orelse Real.isNan y then
          StatsError.fail (StatsError.NonFiniteInput, "StatsMvProb.bivNormalCdf: x and y must not be NaN")
        else if not (Real.isFinite rho) orelse rho < ~1.0 orelse rho > 1.0 then
          StatsError.fail (StatsError.InvalidInput, "StatsMvProb.bivNormalCdf: rho must lie in [~1.0, 1.0]")
        else ()
    in
      bvnd (~x, ~y, rho)
    end

  fun bivNormalRectCdf {
    lower = (a1, a2),
    upper = (b1, b2),
    mean = (m1, m2),
    cov = ((s11, s12), (s21, s22))
  } : real =
    let
      val () =
        if Real.isNan a1 orelse Real.isNan a2 orelse Real.isNan b1 orelse Real.isNan b2
           orelse not (Real.isFinite m1) orelse not (Real.isFinite m2)
           orelse not (Real.isFinite s11) orelse not (Real.isFinite s12)
           orelse not (Real.isFinite s21) orelse not (Real.isFinite s22) then
          StatsError.fail (StatsError.NonFiniteInput, "StatsMvProb.bivNormalRectCdf: invalid non-finite parameter")
        else if s11 <= 0.0 orelse s22 <= 0.0 then
          StatsError.fail (StatsError.SingularMatrix, "StatsMvProb.bivNormalRectCdf: diagonal variances must be > 0")
        else if Real.abs (s12 - s21) > 1.0e~8 * (1.0 + Real.max (Real.abs s12, Real.abs s21)) then
          StatsError.fail (StatsError.InvalidInput, "StatsMvProb.bivNormalRectCdf: covariance must be symmetric")
        else ()
      val sd1 = Math.sqrt s11
      val sd2 = Math.sqrt s22
      val rho = clamp (~1.0, 1.0, (0.5 * (s12 + s21)) / (sd1 * sd2))
      val () =
        if s11 * s22 - 0.25 * (s12 + s21) * (s12 + s21) < ~1.0e~12 * s11 * s22 then
          StatsError.fail (StatsError.SingularMatrix, "StatsMvProb.bivNormalRectCdf: covariance is not PSD")
        else ()
    in
      if a1 >= b1 orelse a2 >= b2 then 0.0
      else
        let
          fun std (v, mu, sd) =
            if Real.== (v, Real.negInf) then Real.negInf
            else if Real.== (v, Real.posInf) then Real.posInf
            else (v - mu) / sd
          val za1 = std (a1, m1, sd1)
          val zb1 = std (b1, m1, sd1)
          val za2 = std (a2, m2, sd2)
          val zb2 = std (b2, m2, sd2)
          val p =
            bivNormalCdf {x = zb1, y = zb2, rho = rho}
            - bivNormalCdf {x = za1, y = zb2, rho = rho}
            - bivNormalCdf {x = zb1, y = za2, rho = rho}
            + bivNormalCdf {x = za1, y = za2, rho = rho}
        in
          clampProb p
        end
    end

  (* ---- Genz (1992/1999) Pivoted Cholesky Reordering + Randomized Sobol QMC ---- *)

  fun validateMvInputs (name : string, limits : StatsLimits.t,
                        lower : RealVector.vector, upper : RealVector.vector,
                        mean : RealVector.vector, cov : Tensor.f64,
                        nSamples : int, nShifts : int)
      : int * RealVector.vector * RealVector.vector * RealVector.vector * bool =
    let
      val () = StatsLimits.validate limits
      val d = RealVector.length lower
      val () =
        if d <= 0 then
          StatsError.fail (StatsError.EmptyData, name ^ ": dimension must be >= 1")
        else if d > #maxFeatures limits orelse d > 1000 then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": dimension exceeds limit")
        else if RealVector.length upper <> d orelse RealVector.length mean <> d then
          StatsError.fail (StatsError.ShapeMismatch, name ^ ": lower, upper, mean lengths must match")
        else ()
      val () =
        case Tensor.shape cov of
          [r, c] =>
            if r = d andalso c = d then ()
            else StatsError.fail (StatsError.ShapeMismatch, name ^ ": covariance shape must be [d, d]")
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": covariance must be 2-D")
      val () =
        if nSamples < 1 orelse nShifts < 1 then
          StatsError.fail (StatsError.InvalidConfig, name ^ ": nSamples and nShifts must be >= 1")
        else if IntInf.> (IntInf.* (IntInf.fromInt nSamples, IntInf.fromInt nShifts), IntInf.fromInt (#maxDraws limits)) then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": nSamples * nShifts exceeds StatsLimits.maxDraws")
        else ()
      val covRv = Tensor.toRealVector (Tensor.contiguous cov)
      val () =
        if RealVector.all Real.isFinite covRv andalso RealVector.all Real.isFinite mean then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": mean and cov must be finite")
      val isEmpty =
        let
          fun lp i =
            if i >= d then false
            else
              let
                val lo = RealVector.sub (lower, i)
                val hi = RealVector.sub (upper, i)
              in
                if Real.isNan lo orelse Real.isNan hi then
                  StatsError.fail (StatsError.NonFiniteInput, name ^ ": bounds must not be NaN")
                else if lo >= hi then true
                else lp (i + 1)
              end
        in lp 0 end
      val aShift = RealVector.tabulate (d, fn i =>
        let val v = RealVector.sub (lower, i)
        in if Real.isFinite v then v - RealVector.sub (mean, i) else v end)
      val bShift = RealVector.tabulate (d, fn i =>
        let val v = RealVector.sub (upper, i)
        in if Real.isFinite v then v - RealVector.sub (mean, i) else v end)
    in
      (d, aShift, bShift, covRv, isEmpty)
    end

  (* Genz-Bretz (2002) variable reordering with simultaneous Cholesky factorization. *)
  fun genzCholeskyReorder (d : int, aIn : RealVector.vector, bIn : RealVector.vector, covRv : RealVector.vector)
      : RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val cArr = RealArray.tabulate (d * d, fn idx =>
        let val i = idx div d val j = idx mod d
        in 0.5 * (RealVector.sub (covRv, i * d + j) + RealVector.sub (covRv, j * d + i)) end)
      val aArr = RealArray.tabulate (d, fn i => RealVector.sub (aIn, i))
      val bArr = RealArray.tabulate (d, fn i => RealVector.sub (bIn, i))
      val yEst = RealArray.array (d, 0.0)
      val lArr = RealArray.array (d * d, 0.0)

      fun swapIdx (i : int, j : int) : unit =
        if i = j then ()
        else
          let
            val ta = RealArray.sub (aArr, i)
            val tb = RealArray.sub (bArr, i)
            val () = (RealArray.update (aArr, i, RealArray.sub (aArr, j)); RealArray.update (aArr, j, ta);
                      RealArray.update (bArr, i, RealArray.sub (bArr, j)); RealArray.update (bArr, j, tb))
            (* Swap rows/cols i and j in remaining covariance C and already-computed rows of L *)
            fun swapRows k =
              if k >= d then ()
              else
                let val tmp = RealArray.sub (cArr, i * d + k)
                in RealArray.update (cArr, i * d + k, RealArray.sub (cArr, j * d + k)); RealArray.update (cArr, j * d + k, tmp); swapRows (k + 1) end
            fun swapCols k =
              if k >= d then ()
              else
                let val tmp = RealArray.sub (cArr, k * d + i)
                in RealArray.update (cArr, k * d + i, RealArray.sub (cArr, k * d + j)); RealArray.update (cArr, k * d + j, tmp); swapCols (k + 1) end
            fun swapL k =
              if k >= i then ()
              else
                let val tmp = RealArray.sub (lArr, i * d + k)
                in RealArray.update (lArr, i * d + k, RealArray.sub (lArr, j * d + k)); RealArray.update (lArr, j * d + k, tmp); swapL (k + 1) end
          in
            swapRows 0; swapCols 0; swapL 0
          end

      fun step i =
        if i >= d then ()
        else
          let
            (* Choose pivot j >= i minimizing expected univariate interval probability. *)
            fun pickPivot (j, bestJ, bestProb) =
              if j >= d then bestJ
              else
                let
                  fun sumL2 (k, s) = if k >= i then s else let val v = RealArray.sub (lArr, j * d + k) in sumL2 (k + 1, s + v * v) end
                  fun sumLy (k, s) = if k >= i then s else sumLy (k + 1, s + RealArray.sub (lArr, j * d + k) * RealArray.sub (yEst, k))
                  val remVar = RealArray.sub (cArr, j * d + j) - sumL2 (0, 0.0)
                  val sd = if remVar > 0.0 then Math.sqrt remVar else 1.0e~15
                  val mu = sumLy (0, 0.0)
                  val aj = RealArray.sub (aArr, j)
                  val bj = RealArray.sub (bArr, j)
                  val dj = if Real.isFinite aj then phiCdf ((aj - mu) / sd) else 0.0
                  val ej = if Real.isFinite bj then phiCdf ((bj - mu) / sd) else 1.0
                  val pr = Real.max (0.0, ej - dj)
                in
                  if pr < bestProb then pickPivot (j + 1, j, pr) else pickPivot (j + 1, bestJ, bestProb)
                end
            val piv = pickPivot (i, i, 2.0)
            val () = swapIdx (i, piv)
            fun sumL2i (k, s) = if k >= i then s else let val v = RealArray.sub (lArr, i * d + k) in sumL2i (k + 1, s + v * v) end
            val diagVar = RealArray.sub (cArr, i * d + i) - sumL2i (0, 0.0)
            val () =
              if diagVar <= 1.0e~14 * Real.max (1.0, RealArray.sub (cArr, i * d + i)) then
                StatsError.fail (StatsError.SingularMatrix,
                  "StatsMvProb: covariance/scale matrix is not positive definite")
              else ()
            val lii = Math.sqrt diagVar
            val () = RealArray.update (lArr, i * d + i, lii)
            (* Compute remaining column L[j, i] for j > i *)
            fun fillCol j =
              if j >= d then ()
              else
                let
                  fun dotL (k, s) = if k >= i then s else dotL (k + 1, s + RealArray.sub (lArr, j * d + k) * RealArray.sub (lArr, i * d + k))
                  val lji = (RealArray.sub (cArr, j * d + i) - dotL (0, 0.0)) / lii
                in
                  RealArray.update (lArr, j * d + i, lji);
                  fillCol (j + 1)
                end
            val () = fillCol (i + 1)
            (* Expected truncated-normal draw yEst[i] for next pivot selection *)
            fun sumLyi (k, s) = if k >= i then s else sumLyi (k + 1, s + RealArray.sub (lArr, i * d + k) * RealArray.sub (yEst, k))
            val muI = sumLyi (0, 0.0)
            val ai = RealArray.sub (aArr, i)
            val bi = RealArray.sub (bArr, i)
            val za = if Real.isFinite ai then (ai - muI) / lii else Real.negInf
            val zb = if Real.isFinite bi then (bi - muI) / lii else Real.posInf
            val di = phiCdf za
            val ei = phiCdf zb
            val yVal =
              if ei - di > 1.0e~12 then
                let
                  val pa = if Real.isFinite za andalso Real.abs za < 38.0 then invSqrtTwoPi * Math.exp (~0.5 * za * za) else 0.0
                  val pb = if Real.isFinite zb andalso Real.abs zb < 38.0 then invSqrtTwoPi * Math.exp (~0.5 * zb * zb) else 0.0
                in (pa - pb) / (ei - di) end
              else if Real.isFinite za andalso Real.isFinite zb then 0.5 * (za + zb)
              else 0.0
            val () = RealArray.update (yEst, i, yVal)
          in
            step (i + 1)
          end
      val () = step 0
    in
      (RealArray.vector aArr, RealArray.vector bArr, RealArray.vector lArr)
    end

  fun evalGenzNormalPoint (d : int, a : RealVector.vector, b : RealVector.vector,
                           l : RealVector.vector, scale : real,
                           u : RealVector.vector, uOffset : int, flip : bool) : real =
    let
      val y = RealArray.array (d, 0.0)
      val l00 = RealVector.sub (l, 0)
      val a0 = RealVector.sub (a, 0)
      val b0 = RealVector.sub (b, 0)
      val d0 = if Real.isFinite a0 then phiCdf (a0 * scale / l00) else 0.0
      val e0 = if Real.isFinite b0 then phiCdf (b0 * scale / l00) else 1.0
      val f0 = Real.max (0.0, e0 - d0)
      fun lp (i, prevD, prevE, fAcc) =
        if i >= d orelse fAcc <= 1.0e~300 then fAcc
        else
          let
            val rawU = RealVector.sub (u, uOffset + i - 1)
            val ui = clamp (1.0e~15, 1.0 - 1.0e~15, if flip then 1.0 - rawU else rawU)
            val pDraw = clamp (1.0e~300, 1.0 - 1.0e~16, prevD + ui * (prevE - prevD))
            val yiPrev = phiInv pDraw
            val () = RealArray.update (y, i - 1, yiPrev)
            fun sumLy (k, s) =
              if k >= i then s
              else sumLy (k + 1, s + RealVector.sub (l, i * d + k) * RealArray.sub (y, k))
            val sLy = sumLy (0, 0.0)
            val lii = RealVector.sub (l, i * d + i)
            val ai = RealVector.sub (a, i)
            val bi = RealVector.sub (b, i)
            val di = if Real.isFinite ai then phiCdf ((ai * scale - sLy) / lii) else 0.0
            val ei = if Real.isFinite bi then phiCdf ((bi * scale - sLy) / lii) else 1.0
            val diff = Real.max (0.0, ei - di)
          in
            lp (i + 1, di, ei, fAcc * diff)
          end
    in
      lp (1, d0, e0, f0)
    end

  fun mvNormalCdf {
    limits : StatsLimits.t,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    cov : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } : mv_prob_result =
    let
      val (d, aShift, bShift, covRv, isEmpty) =
        validateMvInputs ("StatsMvProb.mvNormalCdf", limits, lower, upper, mean, cov, nSamples, nShifts)
    in
      if isEmpty then {probability = 0.0, stdError = 0.0, evaluations = 0, rng = rng}
      else if d = 1 then
        let
          val v = RealVector.sub (covRv, 0)
          val () =
            if v <= 0.0 then StatsError.fail (StatsError.SingularMatrix, "StatsMvProb.mvNormalCdf: variance <= 0")
            else ()
          val sd = Math.sqrt v
          val a0 = RealVector.sub (aShift, 0)
          val b0 = RealVector.sub (bShift, 0)
          val lo = if Real.isFinite a0 then phiCdf (a0 / sd) else 0.0
          val hi = if Real.isFinite b0 then phiCdf (b0 / sd) else 1.0
        in
          {probability = clampProb (hi - lo), stdError = 0.0, evaluations = 1, rng = rng}
        end
      else if d = 2 then
        let
          val p = bivNormalRectCdf {
            lower = (RealVector.sub (lower, 0), RealVector.sub (lower, 1)),
            upper = (RealVector.sub (upper, 0), RealVector.sub (upper, 1)),
            mean = (RealVector.sub (mean, 0), RealVector.sub (mean, 1)),
            cov = ((RealVector.sub (covRv, 0), RealVector.sub (covRv, 1)),
                   (RealVector.sub (covRv, 2), RealVector.sub (covRv, 3)))
          }
        in
          {probability = p, stdError = 0.0, evaluations = 1, rng = rng}
        end
      else
        let
          val (aOrd, bOrd, lOrd) = genzCholeskyReorder (d, aShift, bShift, covRv)
          val qmcDim = d - 1
          val shiftMeans = RealArray.array (nShifts, 0.0)
          fun shiftLp (r, curRng) =
            if r >= nShifts then curRng
            else
              let
                val (gShift, nextRng) = Random.split curRng
                val qState = Qmc.init {
                  sequence = Qmc.Sobol,
                  dim = qmcDim,
                  scrambling = Qmc.DigitalShift gShift,
                  skip = 1
                }
                val (pts, _) = Qmc.take (nSamples, qState)
                fun ptLp (i, acc) =
                  if i >= nSamples then acc / Real.fromInt nSamples
                  else
                    let
                      val u = Vector.sub (pts, i)
                      val v1 = evalGenzNormalPoint (d, aOrd, bOrd, lOrd, 1.0, u, 0, false)
                      val v2 = evalGenzNormalPoint (d, aOrd, bOrd, lOrd, 1.0, u, 0, true)
                    in ptLp (i + 1, acc + 0.5 * (v1 + v2)) end
                val () = RealArray.update (shiftMeans, r, ptLp (0, 0.0))
              in
                shiftLp (r + 1, nextRng)
              end
          val rngFin = shiftLp (0, rng)
          val rS = Real.fromInt nShifts
          val meanEst =
            let fun lp (r, acc) = if r >= nShifts then acc / rS else lp (r + 1, acc + RealArray.sub (shiftMeans, r))
            in lp (0, 0.0) end
          val se =
            if nShifts <= 1 then 0.0
            else
              let
                fun lp (r, ss) =
                  if r >= nShifts then Math.sqrt (ss / (rS * (rS - 1.0)))
                  else let val diff = RealArray.sub (shiftMeans, r) - meanEst in lp (r + 1, ss + diff * diff) end
              in lp (0, 0.0) end
        in
          {
            probability = clampProb meanEst,
            stdError = se,
            evaluations = 2 * nSamples * nShifts,
            rng = rngFin
          }
        end
    end

  fun mvStudentTCdf {
    limits : StatsLimits.t,
    df : real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    scale : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } : mv_prob_result =
    let
      val () =
        if not (Real.isFinite df) orelse df <= 0.0 then
          StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.mvStudentTCdf: df must be finite and > 0")
        else ()
      val (d, aShift, bShift, covRv, isEmpty) =
        validateMvInputs ("StatsMvProb.mvStudentTCdf", limits, lower, upper, mean, scale, nSamples, nShifts)
    in
      if isEmpty then {probability = 0.0, stdError = 0.0, evaluations = 0, rng = rng}
      else if d = 1 then
        let
          val v = RealVector.sub (covRv, 0)
          val () =
            if v <= 0.0 then StatsError.fail (StatsError.SingularMatrix, "StatsMvProb.mvStudentTCdf: scale <= 0")
            else ()
          val sd = Math.sqrt v
          val tDist = Dist.StudentT {df = df}
          val a0 = RealVector.sub (aShift, 0)
          val b0 = RealVector.sub (bShift, 0)
          val lo = if Real.isFinite a0 then Dist.cdf tDist (a0 / sd) else 0.0
          val hi = if Real.isFinite b0 then Dist.cdf tDist (b0 / sd) else 1.0
        in
          {probability = clampProb (hi - lo), stdError = 0.0, evaluations = 1, rng = rng}
        end
      else
        let
          val (aOrd, bOrd, lOrd) = genzCholeskyReorder (d, aShift, bShift, covRv)
          val chiDist = Dist.ChiSquare {df = df}
          val qmcDim = d (* u[0] draws chi scale; u[1..d-1] drive Genz separation *)
          val shiftMeans = RealArray.array (nShifts, 0.0)
          fun chiScale u0 =
            let val uc = clamp (1.0e~12, 1.0 - 1.0e~12, u0)
            in Math.sqrt (Dist.quantile chiDist uc / df) end
          fun shiftLp (r, curRng) =
            if r >= nShifts then curRng
            else
              let
                val (gShift, nextRng) = Random.split curRng
                val qState = Qmc.init {
                  sequence = Qmc.Sobol,
                  dim = qmcDim,
                  scrambling = Qmc.DigitalShift gShift,
                  skip = 1
                }
                val (pts, _) = Qmc.take (nSamples, qState)
                fun ptLp (i, acc) =
                  if i >= nSamples then acc / Real.fromInt nSamples
                  else
                    let
                      val u = Vector.sub (pts, i)
                      val s1 = chiScale (RealVector.sub (u, 0))
                      val s2 = chiScale (1.0 - RealVector.sub (u, 0))
                      val v1 = evalGenzNormalPoint (d, aOrd, bOrd, lOrd, s1, u, 1, false)
                      val v2 = evalGenzNormalPoint (d, aOrd, bOrd, lOrd, s2, u, 1, true)
                    in ptLp (i + 1, acc + 0.5 * (v1 + v2)) end
                val () = RealArray.update (shiftMeans, r, ptLp (0, 0.0))
              in
                shiftLp (r + 1, nextRng)
              end
          val rngFin = shiftLp (0, rng)
          val rS = Real.fromInt nShifts
          val meanEst =
            let fun lp (r, acc) = if r >= nShifts then acc / rS else lp (r + 1, acc + RealArray.sub (shiftMeans, r))
            in lp (0, 0.0) end
          val se =
            if nShifts <= 1 then 0.0
            else
              let
                fun lp (r, ss) =
                  if r >= nShifts then Math.sqrt (ss / (rS * (rS - 1.0)))
                  else let val diff = RealArray.sub (shiftMeans, r) - meanEst in lp (r + 1, ss + diff * diff) end
              in lp (0, 0.0) end
        in
          {
            probability = clampProb meanEst,
            stdError = se,
            evaluations = 2 * nSamples * nShifts,
            rng = rngFin
          }
        end
    end

  (* ---- Studentized Range (Copenhaver-Holland Quadrature, `G01EM`/`G01FM`) ---- *)

  fun gl32Int (a : real, b : real, f : real -> real) : real =
    let
      val half = 0.5 * (b - a)
      val mid = 0.5 * (a + b)
      val nodes = #nodes gl32
      val weights = #weights gl32
      val m = RealVector.length nodes
      fun lp (i, acc) =
        if i >= m then half * acc
        else lp (i + 1, acc + RealVector.sub (weights, i) * f (mid + half * RealVector.sub (nodes, i)))
    in lp (0, 0.0) end

  fun ptukeyInf (q : real, k : int) : real =
    if q <= 0.0 then 0.0
    else if not (Real.isFinite q) then 1.0
    else
      let
        val fk = Real.fromInt k
        fun integrand z =
          let
            val phi = invSqrtTwoPi * Math.exp (~0.5 * z * z)
            val diff = clampProb (phiCdf (z + q) - phiCdf z)
          in
            if diff <= 0.0 then 0.0 else phi * Math.pow (diff, fk - 1.0)
          end
        val total =
          gl32Int (~9.0, ~3.0, integrand)
          + gl32Int (~3.0, 0.0, integrand)
          + gl32Int (0.0, 3.0, integrand)
          + gl32Int (3.0, 9.0, integrand)
      in
        clampProb (fk * total)
      end

  fun studentizedRangeCdf {q : real, nGroups : int, df : real} : real =
    let
      val () =
        if Real.isNan q orelse Real.isNan df then
          StatsError.fail (StatsError.NonFiniteInput, "StatsMvProb.studentizedRangeCdf: NaN argument")
        else if nGroups < 2 then
          StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.studentizedRangeCdf: nGroups must be >= 2")
        else if df <= 0.0 then
          StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.studentizedRangeCdf: df must be > 0")
        else ()
    in
      if q <= 0.0 then 0.0
      else if Real.== (q, Real.posInf) then 1.0
      else if not (Real.isFinite df) orelse df > 1.0e7 then ptukeyInf (q, nGroups)
      else
        let
          val chi = Dist.ChiSquare {df = df}
          val sLo = Math.sqrt (Real.max (1.0e~16, Dist.quantile chi 1.0e~12) / df)
          val sHi = Math.sqrt (Dist.quantile chi (1.0 - 1.0e~12) / df)
          val halfDf = 0.5 * df
          val logNorm = Math.ln 2.0 + halfDf * Math.ln halfDf - Special.lgamma halfDf
          fun fS s =
            if s <= 0.0 then 0.0
            else
              let val lp = logNorm + (df - 1.0) * Math.ln s - 0.5 * df * s * s
              in if lp < ~745.0 then 0.0 else Math.exp lp * ptukeyInf (q * s, nGroups) end
          val sMid = Math.sqrt (Real.max (1.0e~6, (df - 1.0) / df))
          val res =
            if sLo < sMid andalso sMid < sHi then
              gl32Int (sLo, sMid, fS) + gl32Int (sMid, sHi, fS)
            else
              gl32Int (sLo, sHi, fS)
        in
          clampProb res
        end
    end

  fun studentizedRangeQuantile {p : real, nGroups : int, df : real} : real =
    let
      val () =
        if Real.isNan p orelse Real.isNan df then
          StatsError.fail (StatsError.NonFiniteInput, "StatsMvProb.studentizedRangeQuantile: NaN argument")
        else if p < 0.0 orelse p > 1.0 then
          StatsError.fail (StatsError.InvalidInput, "StatsMvProb.studentizedRangeQuantile: p must lie in [0, 1]")
        else if nGroups < 2 then
          StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.studentizedRangeQuantile: nGroups must be >= 2")
        else if df <= 0.0 then
          StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.studentizedRangeQuantile: df must be > 0")
        else ()
    in
      if Real.== (p, 0.0) then 0.0
      else if Real.== (p, 1.0) then Real.posInf
      else
        let
          fun expandHi (h, steps) =
            if studentizedRangeCdf {q = h, nGroups = nGroups, df = df} >= p orelse steps >= 40 then h
            else expandHi (2.0 * h, steps + 1)
          val hi = expandHi (4.0, 0)
        in
          if studentizedRangeCdf {q = hi, nGroups = nGroups, df = df} < p then hi
          else
            #root (Optimize.brent {
              f = fn q => studentizedRangeCdf {q = q, nGroups = nGroups, df = df} - p,
              a = 0.0,
              b = hi,
              tol = 1.0e~10,
              maxIter = 100
            })
        end
    end

  (* ---- Marsaglia-Tsang-Wang (2003) Exact Kolmogorov-Smirnov Distribution ---- *)

  fun ksAsympSf (n : int, d : real) : real =
    let val z = d * Math.sqrt (Real.fromInt n)
    in
      if z <= 0.0 then 1.0
      else if z >= 4.5 then 0.0
      else
        let
          val x = ~2.0 * z * z
          fun lp (k, sgn, acc) =
            if k > 200 then acc
            else
              let
                val fk = Real.fromInt k
                val term = sgn * Math.exp (x * fk * fk)
                val acc' = acc + term
              in
                if Real.abs term <= 1.0e~15 * (Real.abs acc' + 1.0e~300) then acc'
                else lp (k + 1, ~sgn, acc')
              end
        in clampProb (2.0 * lp (1, 1.0, 0.0)) end
    end

  fun matMulArr (a : RealArray.array, b : RealArray.array, out : RealArray.array, m : int) : unit =
    let
      fun iLp i =
        if i >= m then ()
        else
          let
            fun jLp j =
              if j >= m then ()
              else
                let
                  fun kLp (k, s) =
                    if k >= m then s
                    else kLp (k + 1, s + RealArray.sub (a, i * m + k) * RealArray.sub (b, k * m + j))
                in RealArray.update (out, i * m + j, kLp (0, 0.0)); jLp (j + 1) end
          in jLp 0; iLp (i + 1) end
    in iLp 0 end

  fun ksDistCdf {n : int, d : real} : real =
    let
      val () =
        if n < 1 then StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.ksDistCdf: n must be >= 1")
        else if Real.isNan d then StatsError.fail (StatsError.NonFiniteInput, "StatsMvProb.ksDistCdf: d is NaN")
        else ()
      val fnr = Real.fromInt n
      val s = fnr * d * d
    in
      if d <= 0.0 then 0.0
      else if d >= 1.0 then 1.0
      else if (n > 140 andalso s > 7.546) orelse n > 2000 then clampProb (1.0 - ksAsympSf (n, d))
      else
        let
          val k = Real.floor (fnr * d) + 1
          val h = Real.fromInt k - fnr * d
          val m = 2 * k - 1
        in
          if m > 350 then clampProb (1.0 - ksAsympSf (n, d))
          else
            let
              val H = RealArray.array (m * m, 0.0)
              val Q = RealArray.array (m * m, 0.0)
              val tmp = RealArray.array (m * m, 0.0)
              val () =
                let
                  fun iLp i =
                    if i >= m then ()
                    else
                      let fun jLp j =
                        if j >= m then ()
                        else (if i - j + 1 >= 0 then RealArray.update (H, i * m + j, 1.0) else (); jLp (j + 1))
                      in jLp 0; iLp (i + 1) end
                in iLp 0 end
              val () =
                let
                  fun subPow (i, hp) =
                    if i >= m then ()
                    else
                      let val hp' = hp * h
                      in
                        RealArray.update (H, i * m, RealArray.sub (H, i * m) - hp');
                        RealArray.update (H, (m - 1) * m + (m - 1 - i),
                          RealArray.sub (H, (m - 1) * m + (m - 1 - i)) - hp');
                        subPow (i + 1, hp')
                      end
                in subPow (0, 1.0) end
              val () =
                if 2.0 * h - 1.0 > 0.0 then
                  RealArray.update (H, (m - 1) * m,
                    RealArray.sub (H, (m - 1) * m) + Math.pow (2.0 * h - 1.0, Real.fromInt m))
                else ()
              val () =
                let
                  fun iLp i =
                    if i >= m then ()
                    else
                      let fun jLp j =
                        if j >= m then ()
                        else
                          let val diff = i - j + 1
                          in
                            if diff > 1 then
                              let fun dLp (t, v) = if t > diff then v else dLp (t + 1, v / Real.fromInt t)
                              in RealArray.update (H, i * m + j, dLp (2, RealArray.sub (H, i * m + j))) end
                            else ();
                            jLp (j + 1)
                          end
                      in jLp 0; iLp (i + 1) end
                in iLp 0 end
              val () =
                let fun initQ i = if i >= m then () else (RealArray.update (Q, i * m + i, 1.0); initQ (i + 1))
                in initQ 0 end
              fun maybeScale (mat, eMat) =
                let val mid = RealArray.sub (mat, (k - 1) * m + (k - 1))
                in
                  if mid > 1.0e140 then
                    (let fun lp idx = if idx >= m * m then () else (RealArray.update (mat, idx, RealArray.sub (mat, idx) * 1.0e~140); lp (idx + 1)) in lp 0 end;
                     eMat + 140)
                  else if mid > 0.0 andalso mid < 1.0e~140 then
                    (let fun lp idx = if idx >= m * m then () else (RealArray.update (mat, idx, RealArray.sub (mat, idx) * 1.0e140); lp (idx + 1)) in lp 0 end;
                     eMat - 140)
                  else eMat
                end
              fun copyArr (src, dst) =
                let fun lp idx = if idx >= m * m then () else (RealArray.update (dst, idx, RealArray.sub (src, idx)); lp (idx + 1))
                in lp 0 end
              fun matPow (p, eH, eQ) =
                if p = 0 then eQ
                else
                  let
                    val eQ' =
                      if p mod 2 = 1 then (matMulArr (Q, H, tmp, m); copyArr (tmp, Q); maybeScale (Q, eQ + eH))
                      else eQ
                    val pNext = p div 2
                  in
                    if pNext = 0 then eQ'
                    else (matMulArr (H, H, tmp, m); copyArr (tmp, H); matPow (pNext, maybeScale (H, 2 * eH), eQ'))
                  end
              val eQ = matPow (n, 0, 0)
              fun mulFact (i, v, e) =
                if i > n then (v, e)
                else
                  let val v' = v * (Real.fromInt i / fnr)
                  in if v' < 1.0e~140 then mulFact (i + 1, v' * 1.0e140, e - 140) else mulFact (i + 1, v', e) end
              val (sFin, eFin) = mulFact (1, RealArray.sub (Q, (k - 1) * m + (k - 1)), eQ)
            in
              clampProb (sFin * Math.pow (10.0, Real.fromInt eFin))
            end
        end
    end

  fun ksDistSf spec = clampProb (1.0 - ksDistCdf spec)

  fun ksDistOneSidedSf {n : int, d : real} : real =
    let
      val () =
        if n < 1 then StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.ksDistOneSidedSf: n must be >= 1")
        else if Real.isNan d then StatsError.fail (StatsError.NonFiniteInput, "StatsMvProb.ksDistOneSidedSf: d is NaN")
        else ()
    in
      if d <= 0.0 then 1.0
      else if d >= 1.0 then 0.0
      else if n > 500 then clampProb (Math.exp (~2.0 * Real.fromInt n * d * d))
      else
        let
          val fnr = Real.fromInt n
          val jMax = Real.floor (fnr * (1.0 - d))
          fun term j =
            let
              val fj = Real.fromInt j
              val a = 1.0 - d - fj / fnr
              val b = d + fj / fnr
            in
              if a <= 0.0 orelse b <= 0.0 then 0.0
              else
                let
                  val lbc = Special.lgamma (fnr + 1.0) - Special.lgamma (fj + 1.0) - Special.lgamma (fnr - fj + 1.0)
                  val lp = lbc + (fnr - fj) * Math.ln a + (fj - 1.0) * Math.ln b
                in Math.exp lp end
            end
          fun sumLp (j, acc) = if j > jMax then acc else sumLp (j + 1, acc + term j)
        in
          clampProb (d * sumLp (0, 0.0))
        end
    end

  fun ksDistOneSidedCdf spec = clampProb (1.0 - ksDistOneSidedSf spec)

  (* ---- Marsaglia & Marsaglia (2004) Exact Anderson-Darling Distribution ---- *)

  fun adInf (z : real) : real =
    if z <= 0.0 then 0.0
    else if not (Real.isFinite z) then 1.0
    else if z < 2.0 then
      Math.exp (~1.2337141 / z) / Math.sqrt z
      * (2.00012 + (0.247105 - (0.0649821 - (0.0347962 - (0.011672 - 0.00168691 * z) * z) * z) * z) * z)
    else
      Math.exp (~(Math.exp (1.0776 - (2.30695 - (0.43424 - (0.082433 - (0.008056 - 0.0003146 * z) * z) * z) * z) * z)))

  fun adErrFix (n : int, x : real) : real =
    let
      val fnr = Real.fromInt n
    in
      if x > 0.8 then
        x + (~130.2137 + (745.2337 - (1705.091 - (1950.646 - (1116.360 - 255.7844 * x) * x) * x) * x) * x) / fnr
      else
        let
          val c = 0.01265 + 0.1757 / fnr
        in
          if x < c then
            let
              val t = x / c
              val g1 = Math.sqrt t * (1.0 - t) * (49.0 * t - 102.0)
            in
              x + g1 * (0.0037 / (fnr * fnr) + 0.00078 / fnr + 0.00006) / fnr
            end
          else
            let
              val t = (x - c) / (0.8 - c)
              val g2 = ~0.00022633 + (6.54034 - (14.6538 - (14.458 - (8.259 - 1.91864 * t) * t) * t) * t) * t
            in
              x + g2 * (0.04213 + 0.01365 / fnr) / fnr
            end
        end
    end

  fun andersonDarlingCdf {n : int option, a2 : real} : real =
    let
      val () =
        if Real.isNan a2 then
          StatsError.fail (StatsError.NonFiniteInput, "StatsMvProb.andersonDarlingCdf: a2 is NaN")
        else
          case n of
            NONE => ()
          | SOME m =>
              if m < 1 then
                StatsError.fail (StatsError.InvalidDistribution, "StatsMvProb.andersonDarlingCdf: n must be >= 1")
              else ()
    in
      if a2 <= 0.0 then 0.0
      else if Real.== (a2, Real.posInf) then 1.0
      else
        let val x = clampProb (adInf a2)
        in
          case n of
            NONE => x
          | SOME m => clampProb (adErrFix (m, x))
        end
    end

  fun andersonDarlingSf spec = clampProb (1.0 - andersonDarlingCdf spec)
end
