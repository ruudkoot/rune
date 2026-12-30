(* Stochastic simulation (`G05`, docs/plans/math/nag/stats-g.md, P8.M4):
   `RandomEngine`- and `Qmc`-backed samplers, dyadic Brownian bridge, correlated
   GBM/OU/CIR SDEs, 1D/2D FFT circulant-embedding Gaussian random fields & fBm,
   and ARMA/VARMA/GARCH path simulators.

   Implements: STATS_SIM *)
structure StatsSim :> STATS_SIM =
struct
  datatype cov_kernel =
      KernelSqExp of {lengthScale : real, variance : real}
    | KernelExp of {lengthScale : real, variance : real}
    | KernelMatern of {nu : real, lengthScale : real, variance : real}
    | KernelPowerLaw of {alpha : real, scale : real, variance : real}
    | KernelCustom of real -> real

  type grf_result = {
    samples : Tensor.f64,
    embeddingSize : int list,
    minEigenvalue : real,
    exactEmbedding : bool,
    engine : RandomEngine.state
  }

  val twoPi = 2.0 * Math.pi
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val translateBoundary = StatsInternal.translateBoundary

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun nextPow2AtLeast (m : int) : int =
    let
      fun lp p = if p >= m then p else lp (2 * p)
    in lp 1 end

  (* Box-Muller pair directly from RandomEngine.state *)
  fun engNormalPair (eng : RandomEngine.state) : real * real * RandomEngine.state =
    let
      val (u1, e1) = RandomEngine.realOpen eng
      val (u2, e2) = RandomEngine.real e1
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val th = twoPi * u2
    in (r * Math.cos th, r * Math.sin th, e2) end

  fun engNormal (eng : RandomEngine.state) : real * RandomEngine.state =
    let val (z, _, e') = engNormalPair eng in (z, e') end

  fun engNormals (n : int, eng : RandomEngine.state) : RealVector.vector * RandomEngine.state =
    let
      val arr = RealArray.array (n, 0.0)
      fun lp (i, e) =
        if i >= n then e
        else if i + 1 < n then
          let val (z1, z2, e') = engNormalPair e
          in RealArray.update (arr, i, z1); RealArray.update (arr, i + 1, z2); lp (i + 2, e') end
        else
          let val (z1, e') = engNormal e
          in RealArray.update (arr, i, z1); e' end
      val eFin = lp (0, eng)
    in (RealArray.vector arr, eFin) end

  (* ---- 1. RandomEngine & Qmc Distribution and Copula Samplers ---- *)

  fun sampleDist (d : Dist.t) (eng : RandomEngine.state) : real * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val (g, eng') = RandomEngine.toRandomGen eng
        val (x, _) = Dist.sample d g
      in (x, eng') end)

  fun sampleDistN (d : Dist.t) (n : int, eng : RandomEngine.state) : RealVector.vector * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidInput, "StatsSim.sampleDistN: n must be >= 0")
          else if n > #maxSamples StatsLimits.default then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.sampleDistN: n exceeds maxSamples")
          else ()
        val (g, eng') = RandomEngine.toRandomGen eng
        val (v, _) = Dist.sampleN d (n, g)
      in (v, eng') end)

  fun sampleDistQmc (d : Dist.t) (n : int, qmc : Qmc.state) : RealVector.vector * Qmc.state =
    translateBoundary (fn () =>
      let
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidInput, "StatsSim.sampleDistQmc: n must be >= 0")
          else if n > #maxSamples StatsLimits.default then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.sampleDistQmc: n exceeds maxSamples")
          else ()
        val (pts, qmc') = Qmc.take (n, qmc)
        val out = RealVector.tabulate (n, fn i =>
          let val u = clamp (1.0e~15, 1.0 - 1.0e~15, RealVector.sub (Vector.sub (pts, i), 0))
          in Dist.quantile d u end)
      in (out, qmc') end)

  fun sampleDiscrete (d : Dist.discrete_t) (eng : RandomEngine.state) : int * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val (g, eng') = RandomEngine.toRandomGen eng
        val (k, _) = Dist.sampleDiscrete d g
      in (k, eng') end)

  fun sampleDiscreteN (d : Dist.discrete_t) (n : int, eng : RandomEngine.state) : int vector * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidInput, "StatsSim.sampleDiscreteN: n must be >= 0")
          else if n > #maxSamples StatsLimits.default then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.sampleDiscreteN: n exceeds maxSamples")
          else ()
        val (g, eng') = RandomEngine.toRandomGen eng
        val (v, _) = Dist.sampleDiscreteN d (n, g)
      in (v, eng') end)

  fun checkMeanCov (name : string, mean : Tensor.f64, cov : Tensor.f64)
      : int * RealVector.vector * RealVector.vector =
    let
      val d =
        case Tensor.shape mean of
          [k] => k
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": mean must be 1-D [d]")
      val () =
        if d < 1 then StatsError.fail (StatsError.EmptyData, name ^ ": mean must be non-empty")
        else
          case Tensor.shape cov of
            [r, c] => if r = d andalso c = d then () else StatsError.fail (StatsError.ShapeMismatch, name ^ ": cov must be [d, d]")
          | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": cov must be 2-D")
      val mRv = Tensor.toRealVector (Tensor.contiguous mean)
      val cRv = Tensor.toRealVector (Tensor.contiguous cov)
      val () =
        if RealVector.all Real.isFinite mRv andalso RealVector.all Real.isFinite cRv then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite mean or cov")
      val chol =
        Lapack.cholesky {uplo = Lapack.Lower} cov
        handle TensorError.TensorError _ =>
          StatsError.fail (StatsError.SingularMatrix, name ^ ": covariance/scale matrix is not positive definite")
    in (d, mRv, Tensor.toRealVector (Tensor.contiguous chol)) end

  fun sampleMvNormal {mean : Tensor.f64, cov : Tensor.f64, n : int, engine : RandomEngine.state}
      : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val (d, mRv, lRv) = checkMeanCov ("StatsSim.sampleMvNormal", mean, cov)
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidInput, "StatsSim.sampleMvNormal: n must be >= 0")
          else if n > #maxSamples StatsLimits.default then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.sampleMvNormal: n exceeds maxSamples")
          else ()
        val (zAll, eng') = engNormals (n * d, engine)
        val out = RealArray.array (n * d, 0.0)
        val () =
          let
            fun iLp i =
              if i >= n then ()
              else
                let
                  fun jLp j =
                    if j >= d then ()
                    else
                      let
                        fun kLp (k, acc) =
                          if k > j then acc
                          else kLp (k + 1, acc + RealVector.sub (lRv, j * d + k) * RealVector.sub (zAll, i * d + k))
                      in
                        RealArray.update (out, i * d + j, RealVector.sub (mRv, j) + kLp (0, 0.0));
                        jLp (j + 1)
                      end
                in jLp 0; iLp (i + 1) end
          in iLp 0 end
      in (Tensor.fromRealVector ([n, d], RealArray.vector out), eng') end)

  fun sampleMvNormalQmc {mean : Tensor.f64, cov : Tensor.f64, n : int, qmc : Qmc.state}
      : Tensor.f64 * Qmc.state =
    translateBoundary (fn () =>
      let
        val (d, mRv, lRv) = checkMeanCov ("StatsSim.sampleMvNormalQmc", mean, cov)
        val () =
          if Qmc.dim qmc <> d then
            StatsError.fail (StatsError.ShapeMismatch, "StatsSim.sampleMvNormalQmc: QMC dim <> d")
          else if n < 0 then StatsError.fail (StatsError.InvalidInput, "StatsSim.sampleMvNormalQmc: n must be >= 0")
          else ()
        val (pts, qmc') = Qmc.take (n, qmc)
        val out = RealArray.array (n * d, 0.0)
        val zBuf = RealArray.array (d, 0.0)
        val () =
          let
            fun iLp i =
              if i >= n then ()
              else
                let
                  val pt = Vector.sub (pts, i)
                  fun fillZ k =
                    if k >= d then ()
                    else (RealArray.update (zBuf, k, Dist.quantile stdNormal (clamp (1.0e~15, 1.0 - 1.0e~15, RealVector.sub (pt, k)))); fillZ (k + 1))
                  val () = fillZ 0
                  fun jLp j =
                    if j >= d then ()
                    else
                      let
                        fun kLp (k, acc) =
                          if k > j then acc
                          else kLp (k + 1, acc + RealVector.sub (lRv, j * d + k) * RealArray.sub (zBuf, k))
                      in RealArray.update (out, i * d + j, RealVector.sub (mRv, j) + kLp (0, 0.0)); jLp (j + 1) end
                in jLp 0; iLp (i + 1) end
          in iLp 0 end
      in (Tensor.fromRealVector ([n, d], RealArray.vector out), qmc') end)

  fun sampleMvStudentT {df : real, mean : Tensor.f64, scale : Tensor.f64, n : int, engine : RandomEngine.state}
      : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite df) orelse df <= 0.0 then
            StatsError.fail (StatsError.InvalidDistribution, "StatsSim.sampleMvStudentT: df must be finite and > 0")
          else ()
        val (d, mRv, lRv) = checkMeanCov ("StatsSim.sampleMvStudentT", mean, scale)
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidInput, "StatsSim.sampleMvStudentT: n must be >= 0")
          else ()
        val (zAll, e1) = engNormals (n * d, engine)
        val (chiAll, e2) = sampleDistN (Dist.ChiSquare {df = df}) (n, e1)
        val out = RealArray.array (n * d, 0.0)
        val () =
          let
            fun iLp i =
              if i >= n then ()
              else
                let
                  val sc = Math.sqrt (df / Real.max (1.0e~300, RealVector.sub (chiAll, i)))
                  fun jLp j =
                    if j >= d then ()
                    else
                      let
                        fun kLp (k, acc) =
                          if k > j then acc
                          else kLp (k + 1, acc + RealVector.sub (lRv, j * d + k) * RealVector.sub (zAll, i * d + k))
                      in RealArray.update (out, i * d + j, RealVector.sub (mRv, j) + sc * kLp (0, 0.0)); jLp (j + 1) end
                in jLp 0; iLp (i + 1) end
          in iLp 0 end
      in (Tensor.fromRealVector ([n, d], RealArray.vector out), e2) end)

  fun sampleCopula {copula : StatsDist.copula_t, n : int, engine : RandomEngine.state}
      : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val (g, eng') = RandomEngine.toRandomGen engine
        val (u, _) = StatsDist.sampleCopula copula (n, g)
      in (u, eng') end)

  fun sampleCopulaQmc {copula : StatsDist.copula_t, n : int, qmc : Qmc.state}
      : Tensor.f64 * Qmc.state =
    translateBoundary (fn () =>
      let
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidInput, "StatsSim.sampleCopulaQmc: n must be >= 0")
          else ()
      in
        case copula of
          StatsDist.GaussianCopula {corr} =>
            let
              val d = case Tensor.shape corr of [r, _] => r | _ => StatsError.fail (StatsError.ShapeMismatch, "GaussianCopula: non-2D corr")
              val (zT, qmc') = sampleMvNormalQmc {mean = Tensor.zeros TensorDtype.f64 [d], cov = corr, n = n, qmc = qmc}
              val zRv = Tensor.toRealVector (Tensor.contiguous zT)
              val uRv = RealVector.map (Dist.cdf stdNormal) zRv
            in (Tensor.fromRealVector ([n, d], uRv), qmc') end
        | StatsDist.TCopula {df, corr} =>
            let
              val d = case Tensor.shape corr of [r, _] => r | _ => StatsError.fail (StatsError.ShapeMismatch, "TCopula: non-2D corr")
              val () =
                if Qmc.dim qmc < d + 1 then
                  StatsError.fail (StatsError.ShapeMismatch, "StatsSim.sampleCopulaQmc: TCopula requires QMC dim >= d + 1")
                else ()
              val (_, _, lRv) = checkMeanCov ("StatsSim.sampleCopulaQmc", Tensor.zeros TensorDtype.f64 [d], corr)
              val (pts, qmc') = Qmc.take (n, qmc)
              val chiD = Dist.ChiSquare {df = df}
              val tD = Dist.StudentT {df = df}
              val out = RealArray.array (n * d, 0.0)
              val zBuf = RealArray.array (d, 0.0)
              val () =
                let
                  fun iLp i =
                    if i >= n then ()
                    else
                      let
                        val pt = Vector.sub (pts, i)
                        val w = Dist.quantile chiD (clamp (1.0e~12, 1.0 - 1.0e~12, RealVector.sub (pt, d)))
                        val sc = Math.sqrt (df / Real.max (1.0e~300, w))
                        fun fz k =
                          if k >= d then ()
                          else (RealArray.update (zBuf, k, Dist.quantile stdNormal (clamp (1.0e~15, 1.0 - 1.0e~15, RealVector.sub (pt, k)))); fz (k + 1))
                        val () = fz 0
                        fun jLp j =
                          if j >= d then ()
                          else
                            let
                              fun kLp (k, s) = if k > j then s else kLp (k + 1, s + RealVector.sub (lRv, j * d + k) * RealArray.sub (zBuf, k))
                            in RealArray.update (out, i * d + j, Dist.cdf tD (sc * kLp (0, 0.0))); jLp (j + 1) end
                      in jLp 0; iLp (i + 1) end
                in iLp 0 end
            in (Tensor.fromRealVector ([n, d], RealArray.vector out), qmc') end
        | StatsDist.Clayton {theta} =>
            let
              val () =
                if not (Real.isFinite theta) orelse theta <= 0.0 then
                  StatsError.fail (StatsError.InvalidDistribution, "StatsSim.sampleCopulaQmc: Clayton theta <= 0")
                else if Qmc.dim qmc < 2 then
                  StatsError.fail (StatsError.ShapeMismatch, "StatsSim.sampleCopulaQmc: Clayton requires QMC dim >= 2")
                else ()
              val (pts, qmc') = Qmc.take (n, qmc)
              val out = RealArray.array (n * 2, 0.0)
              val () =
                let
                  fun iLp i =
                    if i >= n then ()
                    else
                      let
                        val pt = Vector.sub (pts, i)
                        val u1 = clamp (1.0e~12, 1.0 - 1.0e~12, RealVector.sub (pt, 0))
                        val v = clamp (1.0e~12, 1.0 - 1.0e~12, RealVector.sub (pt, 1))
                        val inner = Math.pow (u1, ~theta) * (Math.pow (v, ~theta / (1.0 + theta)) - 1.0) + 1.0
                        val u2 = clamp (1.0e~12, 1.0 - 1.0e~12, Math.pow (Real.max (1.0e~300, inner), ~1.0 / theta))
                      in
                        RealArray.update (out, 2 * i, u1);
                        RealArray.update (out, 2 * i + 1, u2);
                        iLp (i + 1)
                      end
                in iLp 0 end
            in (Tensor.fromRealVector ([n, 2], RealArray.vector out), qmc') end
        | StatsDist.Frank {theta} =>
            let
              val () =
                if not (Real.isFinite theta) orelse Real.== (theta, 0.0) then
                  StatsError.fail (StatsError.InvalidDistribution, "StatsSim.sampleCopulaQmc: Frank theta must be non-zero")
                else if Qmc.dim qmc < 2 then
                  StatsError.fail (StatsError.ShapeMismatch, "StatsSim.sampleCopulaQmc: Frank requires QMC dim >= 2")
                else ()
              val (pts, qmc') = Qmc.take (n, qmc)
              val out = RealArray.array (n * 2, 0.0)
              val emt = Math.exp (~theta)
              val () =
                let
                  fun iLp i =
                    if i >= n then ()
                    else
                      let
                        val pt = Vector.sub (pts, i)
                        val u1 = clamp (1.0e~12, 1.0 - 1.0e~12, RealVector.sub (pt, 0))
                        val v = clamp (1.0e~12, 1.0 - 1.0e~12, RealVector.sub (pt, 1))
                        val eu = Math.exp (~theta * u1)
                        val num = v * (1.0 - emt)
                        val den = v * (eu - 1.0) - eu
                        val u2 = clamp (1.0e~12, 1.0 - 1.0e~12, ~(1.0 / theta) * Math.ln (Real.max (1.0e~300, 1.0 + num / den)))
                      in
                        RealArray.update (out, 2 * i, u1);
                        RealArray.update (out, 2 * i + 1, u2);
                        iLp (i + 1)
                      end
                in iLp 0 end
            in (Tensor.fromRealVector ([n, 2], RealArray.vector out), qmc') end
        | StatsDist.Gumbel {theta} =>
            let
              val () =
                if not (Real.isFinite theta) orelse theta < 1.0 then
                  StatsError.fail (StatsError.InvalidDistribution, "StatsSim.sampleCopulaQmc: Gumbel theta must be >= 1")
                else if Qmc.dim qmc < 2 then
                  StatsError.fail (StatsError.ShapeMismatch, "StatsSim.sampleCopulaQmc: Gumbel requires QMC dim >= 2")
                else ()
              val (pts, qmc') = Qmc.take (n, qmc)
              val out = RealArray.array (n * 2, 0.0)
              (* Invert conditional CDF dC/du1(u1, u2) = v via Brent on u2 in (0, 1). *)
              val () =
                let
                  fun iLp i =
                    if i >= n then ()
                    else
                      let
                        val pt = Vector.sub (pts, i)
                        val u1 = clamp (1.0e~12, 1.0 - 1.0e~12, RealVector.sub (pt, 0))
                        val v = clamp (1.0e~12, 1.0 - 1.0e~12, RealVector.sub (pt, 1))
                        val u2 =
                          if Real.<= (theta, 1.0 + 1.0e~12) then v
                          else
                            let
                              val x1 = ~(Math.ln u1)
                              val x1t = Math.pow (x1, theta)
                              fun condCdf u =
                                let
                                  val x2 = ~(Math.ln u)
                                  val s = x1t + Math.pow (x2, theta)
                                  val a = Math.pow (s, 1.0 / theta)
                                in Math.exp (~a) * Math.pow (x1 / a, theta - 1.0) / u1 end
                            in
                              #root (Optimize.brent {
                                f = fn u => condCdf u - v,
                                a = 1.0e~12,
                                b = 1.0 - 1.0e~12,
                                tol = 1.0e~10,
                                maxIter = 80
                              })
                              handle MathError.Error _ => v
                            end
                      in
                        RealArray.update (out, 2 * i, u1);
                        RealArray.update (out, 2 * i + 1, clamp (1.0e~12, 1.0 - 1.0e~12, u2));
                        iLp (i + 1)
                      end
                in iLp 0 end
            in (Tensor.fromRealVector ([n, 2], RealArray.vector out), qmc') end
      end)

  (* ---- 2. Dyadic Brownian Bridge & Correlated SDEs (`G05XA`-`G05XE`) ---- *)

  fun validateTimes (name : string, times : RealVector.vector) : int =
    let
      val m = RealVector.length times
      val () =
        if m < 2 then StatsError.fail (StatsError.InvalidInput, name ^ ": times must have at least 2 points")
        else ()
      fun chk i =
        if i >= m then ()
        else
          let val ti = RealVector.sub (times, i)
          in
            if not (Real.isFinite ti) then StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite time")
            else if i > 0 andalso ti <= RealVector.sub (times, i - 1) then
              StatsError.fail (StatsError.InvalidInput, name ^ ": times must be strictly increasing")
            else chk (i + 1)
          end
      val () = chk 0
    in m end

  fun brownianBridge {
    times : RealVector.vector,
    startVal : real,
    endVal : real,
    sigma : real,
    zDraws : RealVector.vector
  } : RealVector.vector =
    translateBoundary (fn () =>
      let
        val m = validateTimes ("StatsSim.brownianBridge", times)
        val () =
          if not (Real.isFinite startVal) orelse not (Real.isFinite endVal) orelse not (Real.isFinite sigma) then
            StatsError.fail (StatsError.NonFiniteInput, "StatsSim.brownianBridge: non-finite parameters")
          else if sigma < 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.brownianBridge: sigma must be >= 0")
          else if RealVector.length zDraws <> m - 2 then
            StatsError.fail (StatsError.ShapeMismatch, "StatsSim.brownianBridge: zDraws length must be length(times) - 2")
          else if RealVector.all Real.isFinite zDraws then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StatsSim.brownianBridge: non-finite zDraws")
        val path = RealArray.array (m, 0.0)
        val () = (RealArray.update (path, 0, startVal); RealArray.update (path, m - 1, endVal))
        (* BFS dyadic bisection queue: fill midpoints level-by-level so zDraws[0..] match coarse-to-fine modes *)
        fun bfs ([], [], _) = ()
          | bfs ([], revNext, zIdx) = bfs (List.rev revNext, [], zIdx)
          | bfs ((lo, hi) :: rest, nextAcc, zIdx) =
              if hi - lo <= 1 then bfs (rest, nextAcc, zIdx)
              else
                let
                  val mid = (lo + hi) div 2
                  val tL = RealVector.sub (times, lo)
                  val tR = RealVector.sub (times, hi)
                  val tM = RealVector.sub (times, mid)
                  val wL = RealArray.sub (path, lo)
                  val wR = RealArray.sub (path, hi)
                  val dt = tR - tL
                  val mu = ((tR - tM) * wL + (tM - tL) * wR) / dt
                  val sd = sigma * Math.sqrt ((tM - tL) * (tR - tM) / dt)
                  val z = RealVector.sub (zDraws, zIdx)
                  val () = RealArray.update (path, mid, mu + sd * z)
                  val n1 = if mid - lo > 1 then (lo, mid) :: nextAcc else nextAcc
                  val n2 = if hi - mid > 1 then (mid, hi) :: n1 else n1
                in
                  bfs (rest, n2, zIdx + 1)
                end
        val () = if m > 2 then bfs ([(0, m - 1)], [], 0) else ()
      in
        RealArray.vector path
      end)

  fun brownianBridgePaths {
    times : RealVector.vector,
    startVal : real,
    endVal : real,
    sigma : real,
    nPaths : int,
    engine : RandomEngine.state
  } : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val m = validateTimes ("StatsSim.brownianBridgePaths", times)
        val () =
          if nPaths < 1 then StatsError.fail (StatsError.InvalidConfig, "StatsSim.brownianBridgePaths: nPaths < 1")
          else if nPaths * m > #maxSamples StatsLimits.default then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.brownianBridgePaths: output size exceeds maxSamples")
          else ()
        val out = RealArray.array (nPaths * m, 0.0)
        fun pLp (p, eng) =
          if p >= nPaths then eng
          else
            let
              val (zs, eng') = engNormals (m - 2, eng)
              val path = brownianBridge {times = times, startVal = startVal, endVal = endVal, sigma = sigma, zDraws = zs}
              fun cLp j =
                if j >= m then ()
                else (RealArray.update (out, p * m + j, RealVector.sub (path, j)); cLp (j + 1))
              val () = cLp 0
            in pLp (p + 1, eng') end
        val engFin = pLp (0, engine)
      in (Tensor.fromRealVector ([nPaths, m], RealArray.vector out), engFin) end)

  fun simulateGbm {
    limits : StatsLimits.t,
    s0 : RealVector.vector,
    drift : RealVector.vector,
    vol : RealVector.vector,
    corr : Tensor.f64,
    dt : real,
    nSteps : int,
    nPaths : int,
    engine : RandomEngine.state
  } : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val d = RealVector.length s0
        val () =
          if d < 1 then StatsError.fail (StatsError.EmptyData, "StatsSim.simulateGbm: d < 1")
          else if RealVector.length drift <> d orelse RealVector.length vol <> d then
            StatsError.fail (StatsError.ShapeMismatch, "StatsSim.simulateGbm: drift/vol length <> d")
          else if not (Real.isFinite dt) orelse dt <= 0.0 orelse nSteps < 1 orelse nPaths < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateGbm: invalid dt, nSteps, or nPaths")
          else if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt nPaths, IntInf.fromInt (nSteps + 1)), IntInf.fromInt d),
                            IntInf.fromInt (#maxSamples limits)) then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.simulateGbm: path tensor exceeds maxSamples")
          else if RealVector.all (fn s => Real.isFinite s andalso s > 0.0) s0
                  andalso RealVector.all Real.isFinite drift
                  andalso RealVector.all (fn v => Real.isFinite v andalso v >= 0.0) vol then ()
          else StatsError.fail (StatsError.InvalidInput, "StatsSim.simulateGbm: invalid s0/drift/vol")
        val (_, _, lRv) = checkMeanCov ("StatsSim.simulateGbm", Tensor.zeros TensorDtype.f64 [d], corr)
        val sqrtDt = Math.sqrt dt
        val driftStep = RealVector.tabulate (d, fn j =>
          let val v = RealVector.sub (vol, j)
          in (RealVector.sub (drift, j) - 0.5 * v * v) * dt end)
        val strideP = (nSteps + 1) * d
        val out = RealArray.array (nPaths * strideP, 0.0)
        fun pathLp (p, eng) =
          if p >= nPaths then eng
          else
            let
              val pOff = p * strideP
              val () =
                let fun jLp j = if j >= d then () else (RealArray.update (out, pOff + j, RealVector.sub (s0, j)); jLp (j + 1))
                in jLp 0 end
              fun stepLp (t, curE) =
                if t >= nSteps then curE
                else
                  let
                    val (zs, e') = engNormals (d, curE)
                    val prevOff = pOff + t * d
                    val nextOff = pOff + (t + 1) * d
                    fun jLp j =
                      if j >= d then ()
                      else
                        let
                          fun kLp (k, s) = if k > j then s else kLp (k + 1, s + RealVector.sub (lRv, j * d + k) * RealVector.sub (zs, k))
                          val dW = sqrtDt * kLp (0, 0.0)
                          val prev = RealArray.sub (out, prevOff + j)
                          val next = prev * Math.exp (RealVector.sub (driftStep, j) + RealVector.sub (vol, j) * dW)
                        in RealArray.update (out, nextOff + j, next); jLp (j + 1) end
                    val () = jLp 0
                  in stepLp (t + 1, e') end
            in pathLp (p + 1, stepLp (0, eng)) end
        val engFin = pathLp (0, engine)
      in (Tensor.fromRealVector ([nPaths, nSteps + 1, d], RealArray.vector out), engFin) end)

  fun simulateOu {
    limits : StatsLimits.t,
    x0 : real, theta : real, kappa : real, sigma : real,
    dt : real, nSteps : int, nPaths : int, engine : RandomEngine.state
  } : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val () =
          if not (Real.isFinite x0) orelse not (Real.isFinite theta) orelse not (Real.isFinite kappa)
             orelse not (Real.isFinite sigma) orelse not (Real.isFinite dt) then
            StatsError.fail (StatsError.NonFiniteInput, "StatsSim.simulateOu: non-finite parameters")
          else if kappa <= 0.0 orelse sigma < 0.0 orelse dt <= 0.0 orelse nSteps < 1 orelse nPaths < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateOu: invalid parameters")
          else if nPaths * (nSteps + 1) > #maxSamples limits then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.simulateOu: output size exceeds maxSamples")
          else ()
        val decay = Math.exp (~kappa * dt)
        val sdStep = sigma * Math.sqrt (~(Special.expm1 (~2.0 * kappa * dt)) / (2.0 * kappa))
        val m = nSteps + 1
        val out = RealArray.array (nPaths * m, 0.0)
        fun pLp (p, eng) =
          if p >= nPaths then eng
          else
            let
              val (zs, eng') = engNormals (nSteps, eng)
              val off = p * m
              val () = RealArray.update (out, off, x0)
              fun tLp t =
                if t >= nSteps then ()
                else
                  let
                    val cur = RealArray.sub (out, off + t)
                    val nxt = theta + (cur - theta) * decay + sdStep * RealVector.sub (zs, t)
                  in RealArray.update (out, off + t + 1, nxt); tLp (t + 1) end
              val () = tLp 0
            in pLp (p + 1, eng') end
        val engFin = pLp (0, engine)
      in (Tensor.fromRealVector ([nPaths, m], RealArray.vector out), engFin) end)

  fun simulateCir {
    limits : StatsLimits.t,
    x0 : real, theta : real, kappa : real, sigma : real,
    dt : real, nSteps : int, nPaths : int, engine : RandomEngine.state
  } : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val () =
          if not (Real.isFinite x0) orelse not (Real.isFinite theta) orelse not (Real.isFinite kappa)
             orelse not (Real.isFinite sigma) orelse not (Real.isFinite dt) then
            StatsError.fail (StatsError.NonFiniteInput, "StatsSim.simulateCir: non-finite parameters")
          else if x0 < 0.0 orelse theta < 0.0 orelse kappa <= 0.0 orelse sigma < 0.0 orelse dt <= 0.0
                  orelse nSteps < 1 orelse nPaths < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateCir: invalid parameters")
          else if nPaths * (nSteps + 1) > #maxSamples limits then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.simulateCir: output size exceeds maxSamples")
          else ()
        val decay = Math.exp (~kappa * dt)
        val m = nSteps + 1
        val out = RealArray.array (nPaths * m, 0.0)
        val (g0, engFin) = RandomEngine.toRandomGen engine
        val () =
          if Real.== (sigma, 0.0) then
            let
              fun pLp p =
                if p >= nPaths then ()
                else (
                  RealArray.update (out, p * m, x0);
                  let fun tLp t =
                    if t >= nSteps then ()
                    else (RealArray.update (out, p * m + t + 1, theta + (RealArray.sub (out, p * m + t) - theta) * decay); tLp (t + 1))
                  in tLp 0 end;
                  pLp (p + 1)
                )
            in pLp 0 end
          else
            let
              val c = (sigma * sigma * (~(Special.expm1 (~kappa * dt)))) / (4.0 * kappa)
              val df = (4.0 * kappa * theta) / (sigma * sigma)
              (* Exact noncentral chi-square draw via Poisson-Gamma mixture when df > 0 *)
              fun drawNcx2 (ncp : real, g : Random.gen) : real * Random.gen =
                let
                  val (kPois, g1) = Dist.sampleDiscrete (Dist.Poisson {lambda = 0.5 * ncp}) g
                  val shape = 0.5 * df + Real.fromInt kPois
                in
                  if shape <= 1.0e~12 then (0.0, g1)
                  else Dist.sample (Dist.GammaDist {shape = shape, rate = 0.5}) g1
                end
              fun pLp (p, g) =
                if p >= nPaths then ()
                else
                  let
                    val off = p * m
                    val () = RealArray.update (out, off, x0)
                    fun tLp (t, curG) =
                      if t >= nSteps then curG
                      else
                        let
                          val cur = Real.max (0.0, RealArray.sub (out, off + t))
                          val ncp = (cur * decay) / c
                          val (w, g') = drawNcx2 (ncp, curG)
                        in
                          RealArray.update (out, off + t + 1, Real.max (0.0, c * w));
                          tLp (t + 1, g')
                        end
                    val gNext = tLp (0, g)
                  in pLp (p + 1, gNext) end
            in pLp (0, g0) end
      in (Tensor.fromRealVector ([nPaths, m], RealArray.vector out), engFin) end)

  (* ---- 3. Dietrich-Newsam / Wood-Chan 1D & 2D Circulant Embedding & fBm (`G05ZM`-`G05ZT`) ---- *)

  fun evalKernel (kern : cov_kernel) (r : real) : real =
    let val d = Real.abs r
    in
      case kern of
        KernelSqExp {lengthScale, variance} =>
          let
            val () =
              if not (Real.isFinite lengthScale) orelse lengthScale <= 0.0
                 orelse not (Real.isFinite variance) orelse variance <= 0.0 then
                StatsError.fail (StatsError.InvalidConfig, "StatsSim: invalid KernelSqExp parameters")
              else ()
            val u = d / lengthScale
          in variance * Math.exp (~0.5 * u * u) end
      | KernelExp {lengthScale, variance} =>
          let
            val () =
              if not (Real.isFinite lengthScale) orelse lengthScale <= 0.0
                 orelse not (Real.isFinite variance) orelse variance <= 0.0 then
                StatsError.fail (StatsError.InvalidConfig, "StatsSim: invalid KernelExp parameters")
              else ()
          in variance * Math.exp (~d / lengthScale) end
      | KernelMatern {nu, lengthScale, variance} =>
          let
            val () =
              if not (Real.isFinite nu) orelse nu <= 0.0
                 orelse not (Real.isFinite lengthScale) orelse lengthScale <= 0.0
                 orelse not (Real.isFinite variance) orelse variance <= 0.0 then
                StatsError.fail (StatsError.InvalidConfig, "StatsSim: invalid KernelMatern parameters")
              else ()
          in
            if d <= 1.0e~15 then variance
            else if Real.abs (nu - 0.5) < 1.0e~12 then variance * Math.exp (~d / lengthScale)
            else if Real.abs (nu - 1.5) < 1.0e~12 then
              let val s = Math.sqrt 3.0 * d / lengthScale in variance * (1.0 + s) * Math.exp (~s) end
            else if Real.abs (nu - 2.5) < 1.0e~12 then
              let val s = Math.sqrt 5.0 * d / lengthScale in variance * (1.0 + s + s * s / 3.0) * Math.exp (~s) end
            else
              let
                val z = Math.sqrt (2.0 * nu) * d / lengthScale
                val logCoeff = (1.0 - nu) * Math.ln 2.0 - Special.lgamma nu + nu * Math.ln z
                val kv = Special.besselK (nu, z)
              in
                if not (Real.isFinite kv) orelse kv <= 0.0 then 0.0
                else variance * Math.exp logCoeff * kv
              end
          end
      | KernelPowerLaw {alpha, scale, variance} =>
          let
            val () =
              if not (Real.isFinite alpha) orelse alpha <= 0.0
                 orelse not (Real.isFinite scale) orelse scale <= 0.0
                 orelse not (Real.isFinite variance) orelse variance <= 0.0 then
                StatsError.fail (StatsError.InvalidConfig, "StatsSim: invalid KernelPowerLaw parameters")
              else ()
            val u = d / scale
          in variance * Math.pow (1.0 + u * u, ~0.5 * alpha) end
      | KernelCustom f =>
          let val v = f d
          in
            if Real.isFinite v then v
            else StatsError.fail (StatsError.NonFiniteInput, "StatsSim: KernelCustom returned non-finite value")
          end
    end

  fun circulantEmbed1d {
    limits : StatsLimits.t,
    n : int,
    dx : real,
    kernel : cov_kernel,
    nSamples : int,
    maxPadFactor : int,
    engine : RandomEngine.state
  } : grf_result =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val () =
          if n < 2 then StatsError.fail (StatsError.InvalidConfig, "StatsSim.circulantEmbed1d: n must be >= 2")
          else if not (Real.isFinite dx) orelse dx <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.circulantEmbed1d: dx must be > 0")
          else if nSamples < 1 orelse maxPadFactor < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.circulantEmbed1d: invalid nSamples or maxPadFactor")
          else if nSamples * n > #maxSamples limits then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.circulantEmbed1d: output size exceeds maxSamples")
          else ()
        val kFn = evalKernel kernel
        val c0 = kFn 0.0
        val baseM = nextPow2AtLeast (2 * (n - 1))
        val maxM = Int.min (#maxSamples limits, baseM * nextPow2AtLeast maxPadFactor)

        fun buildAndCheck (m : int) : int * RealVector.vector * real * bool =
          let
            val half = m div 2
            val cRow = RealVector.tabulate (m, fn i =>
              let val lag = if i <= half then i else m - i
              in kFn (Real.fromInt lag * dx) end)
            val cTen = Tensor.fromRealVector ([m], cRow)
            val spec = Fft.rfft cTen (* length half + 1 *)
            val specV = Tensor.toVector (Tensor.contiguous spec)
            val eigsFull = RealVector.tabulate (m, fn k =>
              let val idx = if k <= half then k else m - k
              in #re (Vector.sub (specV, idx)) end)
            val minEig = RealVector.foldl Real.min Real.posInf eigsFull
          in
            if minEig >= ~1.0e~11 * Real.max (1.0, Real.abs c0) then
              (m, RealVector.map (fn v => Real.max (0.0, v)) eigsFull, minEig, true)
            else if 2 * m <= maxM then
              buildAndCheck (2 * m)
            else
              (m, RealVector.map (fn v => Real.max (0.0, v)) eigsFull, minEig, false)
          end

        val (mEmb, eigs, minEig, exactFlag) = buildAndCheck baseM
        val invSqrtM = 1.0 / Math.sqrt (Real.fromInt mEmb)
        val sqrtLam = RealVector.map (fn lam => Math.sqrt lam * invSqrtM) eigs
        val out = RealArray.array (nSamples * n, 0.0)

        (* Each FFT produces TWO independent real stationary GRF realizations (Re and Im). *)
        fun genLoop (sIdx : int, eng : RandomEngine.state) : RandomEngine.state =
          if sIdx >= nSamples then eng
          else
            let
              val (zRe, e1) = engNormals (mEmb, eng)
              val (zIm, e2) = engNormals (mEmb, e1)
              val wList = List.tabulate (mEmb, fn k =>
                let val sc = RealVector.sub (sqrtLam, k)
                in {re = sc * RealVector.sub (zRe, k), im = sc * RealVector.sub (zIm, k)} end)
              val wTen = Tensor.fromList TensorDtype.c128 ([mEmb], wList)
              val yTen = Fft.fft wTen
              val yVec = Tensor.toVector (Tensor.contiguous yTen)
              val () =
                let
                  fun iLp i =
                    if i >= n then ()
                    else
                      let val {re = reV, im = imV} = Vector.sub (yVec, i)
                      in
                        RealArray.update (out, sIdx * n + i, reV);
                        if sIdx + 1 < nSamples then
                          RealArray.update (out, (sIdx + 1) * n + i, imV)
                        else ();
                        iLp (i + 1)
                      end
                in iLp 0 end
            in genLoop (sIdx + 2, e2) end
        val engFin = genLoop (0, engine)
      in
        {
          samples = Tensor.fromRealVector ([nSamples, n], RealArray.vector out),
          embeddingSize = [mEmb],
          minEigenvalue = minEig,
          exactEmbedding = exactFlag,
          engine = engFin
        }
      end)

  fun circulantEmbed2d {
    limits : StatsLimits.t,
    nx : int, ny : int,
    dx : real, dy : real,
    kernel : cov_kernel,
    nSamples : int,
    maxPadFactor : int,
    engine : RandomEngine.state
  } : grf_result =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val () =
          if nx < 2 orelse ny < 2 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.circulantEmbed2d: nx and ny must be >= 2")
          else if not (Real.isFinite dx) orelse dx <= 0.0 orelse not (Real.isFinite dy) orelse dy <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.circulantEmbed2d: dx and dy must be > 0")
          else if nSamples < 1 orelse maxPadFactor < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.circulantEmbed2d: invalid nSamples or maxPadFactor")
          else if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt nSamples, IntInf.fromInt nx), IntInf.fromInt ny),
                            IntInf.fromInt (#maxSamples limits)) then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.circulantEmbed2d: output size exceeds maxSamples")
          else ()
        val kFn = evalKernel kernel
        val c0 = kFn 0.0
        val baseMx = nextPow2AtLeast (2 * (nx - 1))
        val baseMy = nextPow2AtLeast (2 * (ny - 1))
        val padPow = nextPow2AtLeast maxPadFactor

        fun buildAndCheck (mx : int, my : int) : int * int * RealVector.vector * real * bool =
          let
            val mTot = mx * my
            val () =
              if mTot > #maxSamples limits then
                StatsError.fail (StatsError.LimitExceeded, "StatsSim.circulantEmbed2d: embedding grid exceeds maxSamples")
              else ()
            val hx = mx div 2
            val hy = my div 2
            val cGrid = List.tabulate (mTot, fn idx =>
              let
                val i = idx div my
                val j = idx mod my
                val lx = Real.fromInt (if i <= hx then i else mx - i) * dx
                val ly = Real.fromInt (if j <= hy then j else my - j) * dy
              in {re = kFn (Math.sqrt (lx * lx + ly * ly)), im = 0.0} end)
            val cTen = Tensor.fromList TensorDtype.c128 ([mx, my], cGrid)
            val spec = Fft.fft2 cTen
            val specV = Tensor.toVector (Tensor.contiguous spec)
            val eigs = RealVector.tabulate (mTot, fn idx => #re (Vector.sub (specV, idx)))
            val minEig = RealVector.foldl Real.min Real.posInf eigs
          in
            if minEig >= ~1.0e~10 * Real.max (1.0, Real.abs c0) then
              (mx, my, RealVector.map (fn v => Real.max (0.0, v)) eigs, minEig, true)
            else if 2 * mx <= baseMx * padPow andalso 2 * my <= baseMy * padPow
                    andalso 4 * mTot <= #maxSamples limits then
              buildAndCheck (2 * mx, 2 * my)
            else
              (mx, my, RealVector.map (fn v => Real.max (0.0, v)) eigs, minEig, false)
          end

        val (mx, my, eigs, minEig, exactFlag) = buildAndCheck (baseMx, baseMy)
        val mTot = mx * my
        val invSqrtM = 1.0 / Math.sqrt (Real.fromInt mTot)
        val sqrtLam = RealVector.map (fn lam => Math.sqrt lam * invSqrtM) eigs
        val planeSz = nx * ny
        val out = RealArray.array (nSamples * planeSz, 0.0)

        fun genLoop (sIdx : int, eng : RandomEngine.state) : RandomEngine.state =
          if sIdx >= nSamples then eng
          else
            let
              val (zRe, e1) = engNormals (mTot, eng)
              val (zIm, e2) = engNormals (mTot, e1)
              val wList = List.tabulate (mTot, fn idx =>
                let val sc = RealVector.sub (sqrtLam, idx)
                in {re = sc * RealVector.sub (zRe, idx), im = sc * RealVector.sub (zIm, idx)} end)
              val wTen = Tensor.fromList TensorDtype.c128 ([mx, my], wList)
              val yTen = Fft.fft2 wTen
              val yVec = Tensor.toVector (Tensor.contiguous yTen)
              val () =
                let
                  fun iLp i =
                    if i >= nx then ()
                    else
                      let
                        fun jLp j =
                          if j >= ny then ()
                          else
                            let val {re = reV, im = imV} = Vector.sub (yVec, i * my + j)
                            in
                              RealArray.update (out, sIdx * planeSz + i * ny + j, reV);
                              if sIdx + 1 < nSamples then
                                RealArray.update (out, (sIdx + 1) * planeSz + i * ny + j, imV)
                              else ();
                              jLp (j + 1)
                            end
                      in jLp 0; iLp (i + 1) end
                in iLp 0 end
            in genLoop (sIdx + 2, e2) end
        val engFin = genLoop (0, engine)
      in
        {
          samples = Tensor.fromRealVector ([nSamples, nx, ny], RealArray.vector out),
          embeddingSize = [mx, my],
          minEigenvalue = minEig,
          exactEmbedding = exactFlag,
          engine = engFin
        }
      end)

  fun simulateFbm {
    limits : StatsLimits.t,
    n : int,
    hurst : real,
    horizon : real,
    nPaths : int,
    engine : RandomEngine.state
  } : Tensor.f64 * RandomEngine.state =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val () =
          if n < 2 then StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateFbm: n must be >= 2")
          else if not (Real.isFinite hurst) orelse hurst <= 0.0 orelse hurst >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateFbm: hurst must lie in (0, 1)")
          else if not (Real.isFinite horizon) orelse horizon <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateFbm: horizon must be > 0")
          else if nPaths < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateFbm: nPaths must be >= 1")
          else ()
        val twoH = 2.0 * hurst
        fun fgnCov (lagR : real) : real =
          let val k = Real.abs lagR
          in
            if k <= 1.0e~12 then 1.0
            else 0.5 * (Math.pow (k + 1.0, twoH) - 2.0 * Math.pow (k, twoH) + Math.pow (Real.abs (k - 1.0), twoH))
          end
        val grf = circulantEmbed1d {
          limits = limits,
          n = n,
          dx = 1.0,
          kernel = KernelCustom fgnCov,
          nSamples = nPaths,
          maxPadFactor = 4,
          engine = engine
        }
        val incRv = Tensor.toRealVector (Tensor.contiguous (#samples grf))
        val scaleH = Math.pow (horizon / Real.fromInt n, hurst)
        val m = n + 1
        val out = RealArray.array (nPaths * m, 0.0)
        val () =
          let
            fun pLp p =
              if p >= nPaths then ()
              else (
                RealArray.update (out, p * m, 0.0);
                let
                  fun tLp (t, acc) =
                    if t >= n then ()
                    else
                      let val acc' = acc + scaleH * RealVector.sub (incRv, p * n + t)
                      in RealArray.update (out, p * m + t + 1, acc'); tLp (t + 1, acc') end
                in tLp (0, 0.0) end;
                pLp (p + 1)
              )
          in pLp 0 end
      in (Tensor.fromRealVector ([nPaths, m], RealArray.vector out), #engine grf) end)

  (* ---- 4. ARMA, VARMA & GARCH Path Simulators (`G05P*`) ---- *)

  fun simulateArma {
    n : int, burnIn : int, mu : real,
    ar : RealVector.vector, ma : RealVector.vector,
    sigma : real, engine : RandomEngine.state
  } =
    translateBoundary (fn () =>
      let
        val () =
          if n < 1 orelse burnIn < 0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateArma: require n >= 1 and burnIn >= 0")
          else if not (Real.isFinite mu) orelse not (Real.isFinite sigma) orelse sigma < 0.0
                  orelse not (RealVector.all Real.isFinite ar) orelse not (RealVector.all Real.isFinite ma) then
            StatsError.fail (StatsError.NonFiniteInput, "StatsSim.simulateArma: invalid or non-finite parameters")
          else ()
        val p = RealVector.length ar
        val q = RealVector.length ma
        val tot = n + burnIn
        val (zs, engFin) = engNormals (tot, engine)
        val eps = RealVector.map (fn z => sigma * z) zs
        val yArr = RealArray.array (tot, 0.0)
        val () =
          let
            fun tLp t =
              if t >= tot then ()
              else
                let
                  fun arSum (i, acc) =
                    if i >= p orelse t - i - 1 < 0 then acc
                    else arSum (i + 1, acc + RealVector.sub (ar, i) * RealArray.sub (yArr, t - i - 1))
                  fun maSum (j, acc) =
                    if j >= q orelse t - j - 1 < 0 then acc
                    else maSum (j + 1, acc + RealVector.sub (ma, j) * RealVector.sub (eps, t - j - 1))
                  val yt = arSum (0, 0.0) + RealVector.sub (eps, t) + maSum (0, 0.0)
                in RealArray.update (yArr, t, yt); tLp (t + 1) end
          in tLp 0 end
        val yOut = RealVector.tabulate (n, fn i => mu + RealArray.sub (yArr, burnIn + i))
        val eOut = RealVector.tabulate (n, fn i => RealVector.sub (eps, burnIn + i))
      in
        {
          y = Tensor.fromRealVector ([n], yOut),
          innovations = Tensor.fromRealVector ([n], eOut),
          engine = engFin
        }
      end)

  fun simulateVarma {
    limits : StatsLimits.t,
    n : int, burnIn : int,
    mu : RealVector.vector,
    ar : Tensor.f64 option,
    ma : Tensor.f64 option,
    cov : Tensor.f64,
    engine : RandomEngine.state
  } =
    translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val k = RealVector.length mu
        val () =
          if n < 1 orelse burnIn < 0 orelse k < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateVarma: invalid n, burnIn, or k")
          else if (n + burnIn) * k > #maxSamples limits then
            StatsError.fail (StatsError.LimitExceeded, "StatsSim.simulateVarma: output exceeds maxSamples")
          else ()
        val (_, _, lRv) = checkMeanCov ("StatsSim.simulateVarma", Tensor.fromRealVector ([k], mu), cov)
        val (p, arRv) =
          case ar of
            NONE => (0, RealVector.fromList [])
          | SOME a =>
              (case Tensor.shape a of
                 [pLag, r, c] =>
                   if r = k andalso c = k then
                     let val rv = Tensor.toRealVector (Tensor.contiguous a)
                     in
                       if RealVector.all Real.isFinite rv then (pLag, rv)
                       else StatsError.fail (StatsError.NonFiniteInput, "StatsSim.simulateVarma: non-finite AR")
                     end
                   else StatsError.fail (StatsError.ShapeMismatch, "StatsSim.simulateVarma: AR shape must be [p, k, k]")
               | _ => StatsError.fail (StatsError.ShapeMismatch, "StatsSim.simulateVarma: AR must be 3-D [p, k, k]"))
        val (q, maRv) =
          case ma of
            NONE => (0, RealVector.fromList [])
          | SOME m =>
              (case Tensor.shape m of
                 [qLag, r, c] =>
                   if r = k andalso c = k then
                     let val rv = Tensor.toRealVector (Tensor.contiguous m)
                     in
                       if RealVector.all Real.isFinite rv then (qLag, rv)
                       else StatsError.fail (StatsError.NonFiniteInput, "StatsSim.simulateVarma: non-finite MA")
                     end
                   else StatsError.fail (StatsError.ShapeMismatch, "StatsSim.simulateVarma: MA shape must be [q, k, k]")
               | _ => StatsError.fail (StatsError.ShapeMismatch, "StatsSim.simulateVarma: MA must be 3-D [q, k, k]"))
        val tot = n + burnIn
        val (zAll, engFin) = engNormals (tot * k, engine)
        val epsArr = RealArray.array (tot * k, 0.0)
        val () =
          let
            fun tLp t =
              if t >= tot then ()
              else
                let
                  fun iLp i =
                    if i >= k then ()
                    else
                      let fun jLp (j, s) = if j > i then s else jLp (j + 1, s + RealVector.sub (lRv, i * k + j) * RealVector.sub (zAll, t * k + j))
                      in RealArray.update (epsArr, t * k + i, jLp (0, 0.0)); iLp (i + 1) end
                in iLp 0; tLp (t + 1) end
          in tLp 0 end
        val yArr = RealArray.array (tot * k, 0.0)
        val () =
          let
            fun tLp t =
              if t >= tot then ()
              else
                let
                  fun iLp i =
                    if i >= k then ()
                    else
                      let
                        fun arSum (lag, acc) =
                          if lag >= p orelse t - lag - 1 < 0 then acc
                          else
                            let
                              val aBase = (lag * k + i) * k
                              val yBase = (t - lag - 1) * k
                              fun jLp (j, s) =
                                if j >= k then s
                                else jLp (j + 1, s + RealVector.sub (arRv, aBase + j) * RealArray.sub (yArr, yBase + j))
                            in arSum (lag + 1, acc + jLp (0, 0.0)) end
                        fun maSum (lag, acc) =
                          if lag >= q orelse t - lag - 1 < 0 then acc
                          else
                            let
                              val mBase = (lag * k + i) * k
                              val eBase = (t - lag - 1) * k
                              fun jLp (j, s) =
                                if j >= k then s
                                else jLp (j + 1, s + RealVector.sub (maRv, mBase + j) * RealArray.sub (epsArr, eBase + j))
                            in maSum (lag + 1, acc + jLp (0, 0.0)) end
                        val valT = arSum (0, 0.0) + RealArray.sub (epsArr, t * k + i) + maSum (0, 0.0)
                      in RealArray.update (yArr, t * k + i, valT); iLp (i + 1) end
                in iLp 0; tLp (t + 1) end
          in tLp 0 end
        val yOut = RealVector.tabulate (n * k, fn idx =>
          let val t = idx div k val j = idx mod k
          in RealVector.sub (mu, j) + RealArray.sub (yArr, (burnIn + t) * k + j) end)
        val eOut = RealVector.tabulate (n * k, fn idx =>
          let val t = idx div k val j = idx mod k
          in RealArray.sub (epsArr, (burnIn + t) * k + j) end)
      in
        {
          y = Tensor.fromRealVector ([n, k], yOut),
          innovations = Tensor.fromRealVector ([n, k], eOut),
          engine = engFin
        }
      end)

  fun simulateGarch {
    n : int, burnIn : int, mu : real, omega : real,
    alpha : RealVector.vector, beta : RealVector.vector,
    gamma : RealVector.vector option, engine : RandomEngine.state
  } =
    translateBoundary (fn () =>
      let
        val p = RealVector.length alpha
        val q = RealVector.length beta
        val gam =
          case gamma of
            NONE => RealVector.tabulate (p, fn _ => 0.0)
          | SOME g =>
              if RealVector.length g <> p then
                StatsError.fail (StatsError.ShapeMismatch, "StatsSim.simulateGarch: gamma length <> alpha length")
              else g
        val () =
          if n < 1 orelse burnIn < 0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateGarch: invalid n or burnIn")
          else if not (Real.isFinite mu) orelse not (Real.isFinite omega) orelse omega <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateGarch: omega must be finite and > 0")
          else if not (RealVector.all (fn v => Real.isFinite v andalso v >= 0.0) alpha)
                  orelse not (RealVector.all (fn v => Real.isFinite v andalso v >= 0.0) beta)
                  orelse not (RealVector.all (fn v => Real.isFinite v andalso v >= 0.0) gam) then
            StatsError.fail (StatsError.InvalidConfig, "StatsSim.simulateGarch: alpha/beta/gamma must be finite and >= 0")
          else ()
        val pers = RealVector.foldl (op +) 0.0 alpha + 0.5 * RealVector.foldl (op +) 0.0 gam + RealVector.foldl (op +) 0.0 beta
        val () =
          if pers >= 1.0 then
            StatsError.fail (StatsError.NonStationary, "StatsSim.simulateGarch: persistence >= 1.0")
          else ()
        val uncVar = omega / (1.0 - pers)
        val tot = n + burnIn
        val (zs, engFin) = engNormals (tot, engine)
        val hArr = RealArray.array (tot, uncVar)
        val eArr = RealArray.array (tot, 0.0)
        val () =
          let
            fun tLp t =
              if t >= tot then ()
              else
                let
                  fun aSum (i, acc) =
                    if i >= p then acc
                    else
                      let
                        val ePrev = if t - i - 1 >= 0 then RealArray.sub (eArr, t - i - 1) else 0.0
                        val e2 = if t - i - 1 >= 0 then ePrev * ePrev else uncVar
                        val ind = if t - i - 1 >= 0 andalso ePrev < 0.0 then 1.0 else if t - i - 1 < 0 then 0.5 else 0.0
                      in aSum (i + 1, acc + (RealVector.sub (alpha, i) + ind * RealVector.sub (gam, i)) * e2) end
                  fun bSum (j, acc) =
                    if j >= q then acc
                    else
                      let val hPrev = if t - j - 1 >= 0 then RealArray.sub (hArr, t - j - 1) else uncVar
                      in bSum (j + 1, acc + RealVector.sub (beta, j) * hPrev) end
                  val ht = Real.max (1.0e~24, omega + aSum (0, 0.0) + bSum (0, 0.0))
                  val et = Math.sqrt ht * RealVector.sub (zs, t)
                in
                  RealArray.update (hArr, t, ht);
                  RealArray.update (eArr, t, et);
                  tLp (t + 1)
                end
          in tLp 0 end
        val yOut = RealVector.tabulate (n, fn i => mu + RealArray.sub (eArr, burnIn + i))
        val sOut = RealVector.tabulate (n, fn i => Math.sqrt (RealArray.sub (hArr, burnIn + i)))
      in
        {
          y = Tensor.fromRealVector ([n], yOut),
          sigma = Tensor.fromRealVector ([n], sOut),
          engine = engFin
        }
      end)
end
