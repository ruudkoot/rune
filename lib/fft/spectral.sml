(* Spectral estimation (`periodogram`, `welch`, `csd`, `coherence`, `tfestimate`,
   `multitaperPsd`), unevenly sampled periodograms (`lombScargle`,
   `lombScargleFast`, `lombScargleFap`), analytic signals (`hilbert`, `envelope`,
   `instantaneousFreq`), cepstral and phase tools (`realCepstrum`,
   `complexCepstrum`, `minimumPhase`, `unwrap`, `groupDelay`, `resample`), and
   spectral descriptors (`spectralCentroid`, `spectralBandwidth`,
   `spectralRolloff`, `spectralFlatness`, `spectralEntropy`).

   Implements: SPECTRAL *)
structure Spectral :> SPECTRAL =
struct
  datatype psd_scaling =
      Density
    | Spectrum

  datatype detrend_mode =
      DetrendNone
    | DetrendConstant
    | DetrendLinear

  datatype avg_mode =
      AvgMean
    | AvgMedian

  datatype mt_weighting =
      MtUniform
    | MtAdaptive

  datatype tf_estimator =
      H1
    | H2

  datatype min_phase_method =
      Homomorphic
    | Hilbert

  type periodogram_opts = {
    fs : real,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    axis : int,
    limits : FftError.limits
  }

  type welch_opts = {
    fs : real,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    nperseg : int option,
    noverlap : int option,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    average : avg_mode,
    ciAlpha : real option,
    axis : int,
    limits : FftError.limits
  }

  type csd_opts = {
    fs : real,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    nperseg : int option,
    noverlap : int option,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    average : avg_mode,
    axis : int,
    limits : FftError.limits
  }

  type multitaper_opts = {
    fs : real,
    nw : real,
    kmax : int option,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    weighting : mt_weighting,
    computeFTest : bool,
    axis : int,
    limits : FftError.limits
  }

  type lomb_scargle_opts = {
    precenter : bool,
    fitMean : bool,
    normalize : bool,
    limits : FftError.limits
  }

  type lomb_scargle_fast_opts = {
    precenter : bool,
    fitMean : bool,
    normalize : bool,
    oversampling : int,
    macc : int,
    limits : FftError.limits
  }

  val defaultPeriodogramOpts : periodogram_opts = {
    fs = 1.0,
    window = SpectralWindow.Boxcar,
    windowSym = SpectralWindow.Periodic,
    nfft = NONE,
    detrend = DetrendConstant,
    onesided = true,
    scaling = Density,
    axis = ~1,
    limits = FftError.defaultLimits
  }

  val defaultWelchOpts : welch_opts = {
    fs = 1.0,
    window = SpectralWindow.Hann,
    windowSym = SpectralWindow.Periodic,
    nperseg = NONE,
    noverlap = NONE,
    nfft = NONE,
    detrend = DetrendConstant,
    onesided = true,
    scaling = Density,
    average = AvgMean,
    ciAlpha = NONE,
    axis = ~1,
    limits = FftError.defaultLimits
  }

  val defaultCsdOpts : csd_opts = {
    fs = 1.0,
    window = SpectralWindow.Hann,
    windowSym = SpectralWindow.Periodic,
    nperseg = NONE,
    noverlap = NONE,
    nfft = NONE,
    detrend = DetrendConstant,
    onesided = true,
    scaling = Density,
    average = AvgMean,
    axis = ~1,
    limits = FftError.defaultLimits
  }

  val defaultMultitaperOpts : multitaper_opts = {
    fs = 1.0,
    nw = 4.0,
    kmax = NONE,
    nfft = NONE,
    detrend = DetrendConstant,
    onesided = true,
    scaling = Density,
    weighting = MtAdaptive,
    computeFTest = false,
    axis = ~1,
    limits = FftError.defaultLimits
  }

  val defaultLombScargleOpts : lomb_scargle_opts = {
    precenter = true,
    fitMean = false,
    normalize = false,
    limits = FftError.defaultLimits
  }

  val defaultLombScargleFastOpts : lomb_scargle_fast_opts = {
    precenter = true,
    fitMean = false,
    normalize = false,
    oversampling = 16,
    macc = 8,
    limits = FftError.defaultLimits
  }

  val twoPi : real = 2.0 * Math.pi
  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen
  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen

  (* ---- Validation, Limits & Axis Helpers ---- *)

  fun checkFiniteReal (ctx : string, label : string, x : real) : unit =
    if Real.isFinite x then ()
    else FftError.fail (FftError.NonFiniteInput, ctx, label ^ " must be finite")

  fun checkFinitePosReal (ctx : string, label : string, x : real) : unit =
    let
      val () = checkFiniteReal (ctx, label, x)
    in
      if x > 0.0 then ()
      else FftError.fail (FftError.InvalidArgument, ctx, label ^ " must be positive")
    end

  fun checkFiniteVec (ctx : string, label : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun lp i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then lp (i + 1)
        else FftError.fail (FftError.NonFiniteInput, ctx,
          label ^ " contains non-finite value at index " ^ Int.toString i)
    in
      lp 0
    end

  fun prodShapeInf (shp : int list) : IntInf.int =
    List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp

  fun checkRankLim (ctx : string, lim : FftError.limits, rk : int) : unit =
    if rk > #maxRank lim then
      FftError.fail (FftError.LimitExceeded, ctx,
        "rank " ^ Int.toString rk ^ " exceeds maxRank (" ^ Int.toString (#maxRank lim) ^ ")")
    else ()

  fun checkSegmentsLim (ctx : string, lim : FftError.limits, nSegInf : IntInf.int) : int =
    if IntInf.> (nSegInf, IntInf.fromInt (#maxSegments lim)) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "segment count " ^ IntInf.toString nSegInf ^ " exceeds maxSegments ("
        ^ Int.toString (#maxSegments lim) ^ ")")
    else if IntInf.> (nSegInf, maxIntInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "segment count " ^ IntInf.toString nSegInf ^ " exceeds machine int range")
    else IntInf.toInt nSegInf

  fun checkOutElemsLim (ctx : string, lim : FftError.limits, shp : int list, realsPerElem : int) : int =
    let
      val () = checkRankLim (ctx, lim, List.length shp)
      val elemsInf = prodShapeInf shp
      val () =
        if IntInf.> (elemsInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else if IntInf.> (elemsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds machine int range")
        else ()
      val realsInf = IntInf.* (IntInf.fromInt realsPerElem, elemsInf)
      val () =
        if IntInf.> (realsInf, maxRealArrInf) orelse IntInf.> (realsInf, maxRealVecInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "buffer size " ^ IntInf.toString realsInf ^ " exceeds RealArray/RealVector maxLen")
        else if IntInf.> (realsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "buffer size " ^ IntInf.toString realsInf ^ " exceeds machine int range")
        else ()
    in
      IntInf.toInt elemsInf
    end

  fun checkBufRealsLim (ctx : string, lim : FftError.limits, elemsInf : IntInf.int, realsPerElem : int) : int =
    let
      val () =
        if IntInf.> (elemsInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else if IntInf.> (elemsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds machine int range")
        else ()
      val realsInf = IntInf.* (IntInf.fromInt realsPerElem, elemsInf)
      val () =
        if IntInf.> (realsInf, maxRealArrInf) orelse IntInf.> (realsInf, maxRealVecInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "buffer size " ^ IntInf.toString realsInf ^ " exceeds RealArray/RealVector maxLen")
        else if IntInf.> (realsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "buffer size " ^ IntInf.toString realsInf ^ " exceeds machine int range")
        else ()
    in
      IntInf.toInt elemsInf
    end

  fun normalizeAxis (ctx : string, rk : int, ax : int) : int =
    if rk = 0 then
      FftError.fail (FftError.InvalidShape, ctx,
        "cannot operate along an axis of a 0-D scalar tensor")
    else
      let
        val a = if ax < 0 then rk + ax else ax
      in
        if a < 0 orelse a >= rk then
          FftError.fail (FftError.InvalidAxis, ctx,
            "axis " ^ Int.toString ax ^ " is out of bounds for rank " ^ Int.toString rk)
        else a
      end

  fun splitShapeAround (shp : int list, ax : int) : int * int * int =
    let
      fun lp ([], _, outer, mid, inner) = (outer, mid, inner)
        | lp (d :: ds, i, outer, mid, inner) =
            if i < ax then lp (ds, i + 1, outer * d, mid, inner)
            else if i = ax then lp (ds, i + 1, outer, d, inner)
            else lp (ds, i + 1, outer, mid, inner * d)
    in
      lp (shp, 0, 1, 1, 1)
    end

  fun replaceAt (xs : 'a list, idx : int, v : 'a) : 'a list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (y :: ys, i, acc) =
            lp (ys, i + 1, (if i = idx then v else y) :: acc)
    in
      lp (xs, 0, [])
    end

  fun removeAt (xs : 'a list, idx : int) : 'a list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (y :: ys, i, acc) =
            lp (ys, i + 1, if i = idx then acc else y :: acc)
    in
      lp (xs, 0, [])
    end

  fun neumaierSum (n : int, f : int -> real) : real =
    let
      fun lp (i, s, c) =
        if i >= n then s + c
        else
          let
            val x = f i
            val t = s + x
            val c' = if Real.abs s >= Real.abs x then c + ((s - t) + x) else c + ((x - t) + s)
          in
            lp (i + 1, t, c')
          end
    in
      lp (0, 0.0, 0.0)
    end

  fun sortRealArraySlice (arr : RealArray.array, start : int, len : int) : unit =
    let
      fun swap (i, j) =
        let val tmp = RealArray.sub (arr, i)
        in RealArray.update (arr, i, RealArray.sub (arr, j));
           RealArray.update (arr, j, tmp)
        end
      fun insertionSort (lo, hi) =
        let
          fun outer i =
            if i > hi then ()
            else
              let
                val key = RealArray.sub (arr, i)
                fun shift j =
                  if j < lo then RealArray.update (arr, lo, key)
                  else
                    let val v = RealArray.sub (arr, j)
                    in
                      if v > key then (RealArray.update (arr, j + 1, v); shift (j - 1))
                      else RealArray.update (arr, j + 1, key)
                    end
              in
                shift (i - 1);
                outer (i + 1)
              end
        in
          outer (lo + 1)
        end
      fun qsort (lo, hi) =
        if hi - lo < 16 then insertionSort (lo, hi)
        else
          let
            val mid = lo + (hi - lo) div 2
            val a = RealArray.sub (arr, lo)
            val b = RealArray.sub (arr, mid)
            val c = RealArray.sub (arr, hi)
            val pivot =
              if (a <= b andalso b <= c) orelse (c <= b andalso b <= a) then b
              else if (b <= a andalso a <= c) orelse (c <= a andalso a <= b) then a
              else c
            fun part (i, j) =
              let
                fun incI k = if RealArray.sub (arr, k) < pivot then incI (k + 1) else k
                fun decJ k = if RealArray.sub (arr, k) > pivot then decJ (k - 1) else k
                val i' = incI i
                val j' = decJ j
              in
                if i' >= j' then j'
                else (swap (i', j'); part (i' + 1, j' - 1))
              end
            val p = part (lo, hi)
          in
            qsort (lo, p);
            qsort (p + 1, hi)
          end
    in
      if len > 1 then qsort (start, start + len - 1) else ()
    end

  fun medianOfSlice (arr : RealArray.array, start : int, len : int) : real =
    if len <= 0 then 0.0
    else
      let
        val () = sortRealArraySlice (arr, start, len)
        val mid = start + len div 2
      in
        if len mod 2 = 1 then RealArray.sub (arr, mid)
        else 0.5 * (RealArray.sub (arr, mid - 1) + RealArray.sub (arr, mid))
      end

  fun medianBias (nSegs : int) : real =
    if nSegs <= 2 then 1.0
    else
      let
        val kMax = (nSegs - 1) div 2
        fun lp (k, acc) =
          if k > kMax then acc
          else
            let
              val twoK = Real.fromInt (2 * k)
              val term = 1.0 / (twoK + 1.0) - 1.0 / twoK
            in
              lp (k + 1, acc + term)
            end
      in
        lp (1, 1.0)
      end

  (* ---- Detrending & Window Normalization ---- *)

  fun detrendSegment (mode : detrend_mode, buf : RealArray.array, len : int) : unit =
    case mode of
      DetrendNone => ()
    | DetrendConstant =>
        if len <= 0 then ()
        else
          let
            val mean = neumaierSum (len, fn i => RealArray.sub (buf, i)) / Real.fromInt len
            fun subLoop i =
              if i >= len then ()
              else (RealArray.update (buf, i, RealArray.sub (buf, i) - mean); subLoop (i + 1))
          in
            subLoop 0
          end
    | DetrendLinear =>
        if len <= 1 then
          if len = 1 then RealArray.update (buf, 0, 0.0) else ()
        else
          let
            val fnLen = Real.fromInt len
            val meanY = neumaierSum (len, fn i => RealArray.sub (buf, i)) / fnLen
            val half = 0.5 * Real.fromInt (len - 1)
            val sumT2 = (fnLen * (fnLen * fnLen - 1.0)) / 12.0
            val sumTY = neumaierSum (len, fn i =>
              (Real.fromInt i - half) * (RealArray.sub (buf, i) - meanY))
            val slope = sumTY / sumT2
            fun subLoop i =
              if i >= len then ()
              else
                let
                  val y = RealArray.sub (buf, i)
                  val fit = meanY + slope * (Real.fromInt i - half)
                in
                  RealArray.update (buf, i, y - fit);
                  subLoop (i + 1)
                end
          in
            subLoop 0
          end

  fun computePsdScale (ctx : string, scaling : psd_scaling, fs : real, winVec : RealVector.vector) : real =
    let
      val n = RealVector.length winVec
    in
      case scaling of
        Density =>
          let
            val sumW2 = neumaierSum (n, fn i =>
              let val w = RealVector.sub (winVec, i) in w * w end)
          in
            if Real.<= (sumW2, 0.0) orelse not (Real.isFinite sumW2) then
              FftError.fail (FftError.InvalidArgument, ctx, "window energy sum(w^2) must be positive")
            else 1.0 / (fs * sumW2)
          end
      | Spectrum =>
          let
            val sumW = neumaierSum (n, fn i => RealVector.sub (winVec, i))
            val sumWSq = sumW * sumW
          in
            if Real.<= (sumWSq, 0.0) orelse not (Real.isFinite sumWSq) then
              FftError.fail (FftError.InvalidArgument, ctx, "window squared sum (sum w)^2 must be positive")
            else 1.0 / sumWSq
          end
    end

  fun makeFreqs (fs : real, nfft : int, onesided : bool) : Tensor.f64 =
    if onesided then Fft.rfftfreq {n = nfft, d = 1.0 / fs}
    else Fft.fftfreq {n = nfft, d = 1.0 / fs}

  fun binScaleAt (onesided : bool, nfft : int, nBins : int, baseScale : real, j : int) : real =
    if not onesided then baseScale
    else if j = 0 then baseScale
    else if nfft mod 2 = 0 andalso j = nBins - 1 then baseScale
    else 2.0 * baseScale

  (* ---- Chi-Square Quantiles via Incomplete Gamma Inversion ---- *)

  fun chi2Quantile (nu : real, p : real) : real =
    let
      val a = 0.5 * nu
    in
      if Real.abs (a - 1.0) <= 1.0e~14 then
        ~2.0 * Special.log1p (~p)
      else
        let
          val logGa = Special.lgamma a
          val zp = Math.sqrt 2.0 * Special.erfinv (2.0 * p - 1.0)
          val c = 2.0 / (9.0 * nu)
          val t = 1.0 - c + zp * Math.sqrt c
          val x0 =
            if t > 0.05 then 0.5 * nu * t * t * t
            else Math.exp ((Math.ln p + Special.lgamma (a + 1.0)) / a)
          val xInit = Real.max (1.0e~15, x0)
          val qTarget = 1.0 - p
          fun evalF x =
            if p <= 0.5 then Special.regGammaP (a, x) - p
            else qTarget - Special.regGammaQ (a, x)
          fun findLo lo =
            if evalF lo <= 0.0 orelse lo <= 1.0e~300 then lo
            else findLo (0.25 * lo)
          fun findHi hi =
            if evalF hi >= 0.0 orelse hi >= 1.0e300 then hi
            else findHi (2.0 * hi)
          val lo0 = findLo (0.5 * xInit)
          val hi0 = findHi (Real.max (2.0 * xInit, 1.0))
          fun newton (iter, lo, hi, x) =
            if iter >= 40 then x
            else
              let
                val fx = evalF x
              in
                if Real.abs fx <= 1.0e~14 * Real.min (p, qTarget) orelse (hi - lo) <= 1.0e~14 * Real.max (1.0, x) then x
                else
                  let
                    val (lo', hi') = if fx < 0.0 then (x, hi) else (lo, x)
                    val logPdf = (a - 1.0) * Math.ln x - x - logGa
                    val df = if logPdf < ~700.0 then 0.0 else Math.exp logPdf
                    val cand = if df > 1.0e~300 then x - fx / df else 0.5 * (lo' + hi')
                    val xNext =
                      if cand > lo' andalso cand < hi' then cand
                      else 0.5 * (lo' + hi')
                  in
                    newton (iter + 1, lo', hi', xNext)
                  end
              end
          val xStar = newton (0, lo0, hi0, Real.max (lo0, Real.min (hi0, xInit)))
        in
          2.0 * xStar
        end
    end

  fun welchEffectiveDof (winVec : RealVector.vector, nperseg : int, noverlap : int, nSegs : int) : real =
    if nSegs <= 1 orelse noverlap = 0 then Real.fromInt (2 * nSegs)
    else
      let
        val step = nperseg - noverlap
        val denom = neumaierSum (nperseg, fn i =>
          let val w = RealVector.sub (winVec, i) in w * w end)
        fun sumOverlaps (m, acc) =
          if m >= nSegs orelse m * step >= nperseg then acc
          else
            let
              val overlapLen = nperseg - m * step
              val num = neumaierSum (overlapLen, fn i =>
                RealVector.sub (winVec, i) * RealVector.sub (winVec, i + m * step))
              val rho = num / denom
              val weight = 1.0 - Real.fromInt m / Real.fromInt nSegs
            in
              sumOverlaps (m + 1, acc + weight * rho * rho)
            end
        val factor = 1.0 + 2.0 * sumOverlaps (1, 0.0)
      in
        Real.fromInt (2 * nSegs) / factor
      end

  (* ---- Periodogram & Welch PSD ---- *)

  datatype seg_fft_engine =
      SegRfft of FftPlan.rfft_plan * FftPlan.c128_scratch
    | SegC128 of FftPlan.c128_plan * FftPlan.c128_scratch

  fun makeSegEngine (lim : FftError.limits, nfft : int, onesided : bool) : seg_fft_engine =
    if onesided then
      let val p = FftPlan.planRfftWithLimits lim nfft
      in SegRfft (p, FftPlan.allocRfftScratch p) end
    else
      let val p = FftPlan.planC128WithLimits lim nfft
      in SegC128 (p, FftPlan.allocScratch p) end

  fun execSegFft (eng : seg_fft_engine, nfft : int, inBuf : RealArray.array, specBuf : RealArray.array) : unit =
    case eng of
      SegRfft (pl, sc) =>
        FftPlan.execRfftInto (pl, sc) {norm = FftPlan.Unnormalized}
          {src = RealArray.vector inBuf, dst = specBuf}
    | SegC128 (pl, sc) =>
        let
          fun cp i =
            if i >= nfft then ()
            else (
              RealArray.update (specBuf, 2 * i, RealArray.sub (inBuf, i));
              RealArray.update (specBuf, 2 * i + 1, 0.0);
              cp (i + 1)
            )
          val () = cp 0
        in
          FftPlan.execC128InPlace (pl, sc) {forward = true, norm = FftPlan.Unnormalized} specBuf
        end

  fun zeroTail (arr : RealArray.array, from : int, stop : int) : unit =
    let
      fun lp i = if i >= stop then () else (RealArray.update (arr, i, 0.0); lp (i + 1))
    in
      lp from
    end

  fun periodogram (opts : periodogram_opts) (x : Tensor.f64) : {freqs : Tensor.f64, psd : Tensor.f64} =
    let
      val ctx = "Spectral.periodogram"
      val fs = #fs opts
      val () = checkFinitePosReal (ctx, "fs", fs)
      val lim = #limits opts
      val rk = Tensor.rank x
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val shp = Tensor.shape x
      val (outerProd, sigLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if sigLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal length along axis must be positive, got " ^ Int.toString sigLen)
        else ()
      val nfft = case #nfft opts of SOME m => m | NONE => sigLen
      val () =
        if nfft <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "nfft must be positive, got " ^ Int.toString nfft)
        else if nfft < sigLen then
          FftError.fail (FftError.InvalidArgument, ctx,
            "nfft (" ^ Int.toString nfft ^ ") must be >= signal length (" ^ Int.toString sigLen ^ ")")
        else ()
      val onesided = #onesided opts
      val nBins = if onesided then nfft div 2 + 1 else nfft
      val outShp = replaceAt (shp, ax, nBins)
      val outElems = checkOutElemsLim (ctx, lim, outShp, 1)
      val _ = checkBufRealsLim (ctx, lim, IntInf.fromInt nfft, 2)
      val winTensor = SpectralWindow.windowWithLimits lim (#window opts, sigLen, #windowSym opts)
      val winVec = Tensor.toRealVector winTensor
      val baseScale = computePsdScale (ctx, #scaling opts, fs, winVec)
      val scaleBins = RealVector.tabulate (nBins, fn j => binScaleAt (onesided, nfft, nBins, baseScale, j))
      val xVec = Tensor.toRealVector x
      val () =
        case #detrend opts of
          DetrendNone => ()
        | _ => checkFiniteVec (ctx, "input", xVec)
      val eng = makeSegEngine (lim, nfft, onesided)
      val segBuf = RealArray.array (nfft, 0.0)
      val specBuf = RealArray.array (2 * nBins, 0.0)
      val outArr = RealArray.array (outElems, 0.0)
      val outSpan = nBins * innerProd
      val inSpan = sigLen * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          fun load i =
            if i >= sigLen then ()
            else (
              RealArray.update (segBuf, i, RealVector.sub (xVec, inBase + i * innerProd));
              load (i + 1)
            )
          val () = load 0
          val () = detrendSegment (#detrend opts, segBuf, sigLen)
          fun applyWin i =
            if i >= sigLen then ()
            else (
              RealArray.update (segBuf, i, RealArray.sub (segBuf, i) * RealVector.sub (winVec, i));
              applyWin (i + 1)
            )
          val () = applyWin 0
          val () = zeroTail (segBuf, sigLen, nfft)
          val () = execSegFft (eng, nfft, segBuf, specBuf)
          fun store j =
            if j >= nBins then ()
            else
              let
                val re = RealArray.sub (specBuf, 2 * j)
                val im = RealArray.sub (specBuf, 2 * j + 1)
                val p = (re * re + im * im) * RealVector.sub (scaleBins, j)
              in
                RealArray.update (outArr, outBase + j * innerProd, p);
                store (j + 1)
              end
        in
          store 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      {
        freqs = makeFreqs (fs, nfft, onesided),
        psd = Tensor.fromRealVector (outShp, RealArray.vector outArr)
      }
    end

  fun resolveWelchParams (ctx : string, lim : FftError.limits, sigLen : int,
                          npersegOpt : int option, noverlapOpt : int option,
                          nfftOpt : int option) : int * int * int * int =
    let
      val rawNperseg =
        case npersegOpt of
          SOME v =>
            if v <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "nperseg must be positive, got " ^ Int.toString v)
            else v
        | NONE => Int.min (256, sigLen)
      val nperseg = Int.min (rawNperseg, sigLen)
      val noverlap =
        case noverlapOpt of
          SOME nov =>
            if nov < 0 orelse nov >= nperseg then
              FftError.fail (FftError.InvalidArgument, ctx,
                "noverlap (" ^ Int.toString nov ^ ") must satisfy 0 <= noverlap < nperseg ("
                ^ Int.toString nperseg ^ ")")
            else nov
        | NONE => nperseg div 2
      val nfft =
        case nfftOpt of
          SOME nf =>
            if nf <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "nfft must be positive, got " ^ Int.toString nf)
            else if nf < nperseg then
              FftError.fail (FftError.InvalidArgument, ctx,
                "nfft (" ^ Int.toString nf ^ ") must be >= nperseg (" ^ Int.toString nperseg ^ ")")
            else nf
        | NONE => nperseg
      val step = nperseg - noverlap
      val nSegsInf =
        IntInf.+ (IntInf.div (IntInf.- (IntInf.fromInt sigLen, IntInf.fromInt nperseg),
                              IntInf.fromInt step),
                  IntInf.fromInt 1)
      val nSegs = checkSegmentsLim (ctx, lim, nSegsInf)
    in
      (nperseg, noverlap, nfft, nSegs)
    end

  fun welch (opts : welch_opts) (x : Tensor.f64)
      : {freqs : Tensor.f64, psd : Tensor.f64, ciLow : Tensor.f64 option, ciHigh : Tensor.f64 option} =
    let
      val ctx = "Spectral.welch"
      val fs = #fs opts
      val () = checkFinitePosReal (ctx, "fs", fs)
      val () =
        case #ciAlpha opts of
          NONE => ()
        | SOME alpha =>
            let val () = checkFiniteReal (ctx, "ciAlpha", alpha)
            in
              if alpha > 0.0 andalso alpha < 1.0 then ()
              else FftError.fail (FftError.InvalidArgument, ctx,
                "ciAlpha must be in (0, 1), got " ^ Real.toString alpha)
            end
      val lim = #limits opts
      val rk = Tensor.rank x
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val shp = Tensor.shape x
      val (outerProd, sigLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if sigLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal length along axis must be positive, got " ^ Int.toString sigLen)
        else ()
      val (nperseg, noverlap, nfft, nSegs) =
        resolveWelchParams (ctx, lim, sigLen, #nperseg opts, #noverlap opts, #nfft opts)
      val step = nperseg - noverlap
      val onesided = #onesided opts
      val nBins = if onesided then nfft div 2 + 1 else nfft
      val outShp = replaceAt (shp, ax, nBins)
      val outElems = checkOutElemsLim (ctx, lim, outShp, 1)
      val _ = checkBufRealsLim (ctx, lim, IntInf.fromInt nfft, 2)
      val () =
        case #average opts of
          AvgMean => ()
        | AvgMedian =>
            let
              val _ = checkBufRealsLim (ctx, lim,
                IntInf.* (IntInf.fromInt nSegs, IntInf.fromInt nBins), 1)
            in () end
      val winTensor = SpectralWindow.windowWithLimits lim (#window opts, nperseg, #windowSym opts)
      val winVec = Tensor.toRealVector winTensor
      val baseScale = computePsdScale (ctx, #scaling opts, fs, winVec)
      val scaleBins = RealVector.tabulate (nBins, fn j => binScaleAt (onesided, nfft, nBins, baseScale, j))
      val xVec = Tensor.toRealVector x
      val () =
        case #detrend opts of
          DetrendNone => ()
        | _ => checkFiniteVec (ctx, "input", xVec)

      val eng = makeSegEngine (lim, nfft, onesided)
      val segBuf = RealArray.array (nfft, 0.0)
      val specBuf = RealArray.array (2 * nBins, 0.0)
      val outArr = RealArray.array (outElems, 0.0)
      val outSpan = nBins * innerProd
      val inSpan = sigLen * innerProd

      val avgAccum =
        case #average opts of
          AvgMean => RealArray.array (nBins, 0.0)
        | AvgMedian => RealArray.array (nSegs * nBins, 0.0)
      val invNSegs = 1.0 / Real.fromInt nSegs
      val mBias = case #average opts of AvgMedian => medianBias nSegs | AvgMean => 1.0

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          val () =
            case #average opts of
              AvgMean => zeroTail (avgAccum, 0, nBins)
            | AvgMedian => ()
          fun runSeg s =
            if s >= nSegs then ()
            else
              let
                val sOff = s * step
                fun load i =
                  if i >= nperseg then ()
                  else (
                    RealArray.update (segBuf, i,
                      RealVector.sub (xVec, inBase + (sOff + i) * innerProd));
                    load (i + 1)
                  )
                val () = load 0
                val () = detrendSegment (#detrend opts, segBuf, nperseg)
                fun applyWin i =
                  if i >= nperseg then ()
                  else (
                    RealArray.update (segBuf, i,
                      RealArray.sub (segBuf, i) * RealVector.sub (winVec, i));
                    applyWin (i + 1)
                  )
                val () = applyWin 0
                val () = zeroTail (segBuf, nperseg, nfft)
                val () = execSegFft (eng, nfft, segBuf, specBuf)
                val () =
                  case #average opts of
                    AvgMean =>
                      let
                        fun acc j =
                          if j >= nBins then ()
                          else
                            let
                              val re = RealArray.sub (specBuf, 2 * j)
                              val im = RealArray.sub (specBuf, 2 * j + 1)
                              val p = (re * re + im * im) * RealVector.sub (scaleBins, j)
                            in
                              RealArray.update (avgAccum, j, RealArray.sub (avgAccum, j) + p);
                              acc (j + 1)
                            end
                      in
                        acc 0
                      end
                  | AvgMedian =>
                      let
                        fun acc j =
                          if j >= nBins then ()
                          else
                            let
                              val re = RealArray.sub (specBuf, 2 * j)
                              val im = RealArray.sub (specBuf, 2 * j + 1)
                              val p = (re * re + im * im) * RealVector.sub (scaleBins, j)
                            in
                              RealArray.update (avgAccum, j * nSegs + s, p);
                              acc (j + 1)
                            end
                      in
                        acc 0
                      end
              in
                runSeg (s + 1)
              end
          val () = runSeg 0
          fun finalize j =
            if j >= nBins then ()
            else
              let
                val v =
                  case #average opts of
                    AvgMean => RealArray.sub (avgAccum, j) * invNSegs
                  | AvgMedian => medianOfSlice (avgAccum, j * nSegs, nSegs) / mBias
              in
                RealArray.update (outArr, outBase + j * innerProd, v);
                finalize (j + 1)
              end
        in
          finalize 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
      val psdVec = RealArray.vector outArr
      val psdT = Tensor.fromRealVector (outShp, psdVec)

      val (ciLowOpt, ciHighOpt) =
        case #ciAlpha opts of
          NONE => (NONE, NONE)
        | SOME alpha =>
            let
              val nu = welchEffectiveDof (winVec, nperseg, noverlap, nSegs)
              val qLo = chi2Quantile (nu, 0.5 * alpha)
              val qHi = chi2Quantile (nu, 1.0 - 0.5 * alpha)
              val facLo = nu / qHi
              val facHi = nu / qLo
              val loVec = RealVector.tabulate (outElems, fn i => RealVector.sub (psdVec, i) * facLo)
              val hiVec = RealVector.tabulate (outElems, fn i => RealVector.sub (psdVec, i) * facHi)
            in
              (SOME (Tensor.fromRealVector (outShp, loVec)),
               SOME (Tensor.fromRealVector (outShp, hiVec)))
            end
    in
      {
        freqs = makeFreqs (fs, nfft, onesided),
        psd = psdT,
        ciLow = ciLowOpt,
        ciHigh = ciHighOpt
      }
    end

  (* ---- Cross-Spectral Density, Coherence & Transfer Function ---- *)

  datatype cross_mode =
      CrossCsd
    | CrossCoherence
    | CrossTfH1
    | CrossTfH2

  fun crossSpectralCore (ctx : string, cmode : cross_mode, opts : csd_opts,
                         x : Tensor.f64, y : Tensor.f64)
      : Tensor.f64 * Tensor.f64 option * Tensor.c128 option =
    let
      val fs = #fs opts
      val () = checkFinitePosReal (ctx, "fs", fs)
      val lim = #limits opts
      val rkx = Tensor.rank x
      val rky = Tensor.rank y
      val () =
        if rkx <> rky then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "x rank (" ^ Int.toString rkx ^ ") must equal y rank (" ^ Int.toString rky ^ ")")
        else ()
      val ax = normalizeAxis (ctx, rkx, #axis opts)
      val shpX = Tensor.shape x
      val shpY = Tensor.shape y
      val (outerX, lenX, innerX) = splitShapeAround (shpX, ax)
      val (outerY, lenY, innerY) = splitShapeAround (shpY, ax)
      val () =
        if removeAt (shpX, ax) <> removeAt (shpY, ax) then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "non-transformed axes of x and y must match")
        else ()
      val sigLen = Int.max (lenX, lenY)
      val () =
        if lenX <= 0 orelse lenY <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal lengths along axis must be positive")
        else ()
      val (nperseg, noverlap, nfft, nSegs) =
        resolveWelchParams (ctx, lim, sigLen, #nperseg opts, #noverlap opts, #nfft opts)
      val step = nperseg - noverlap
      val onesided = #onesided opts
      val nBins = if onesided then nfft div 2 + 1 else nfft
      val outShp = replaceAt (shpX, ax, nBins)
      val cplxOut = case cmode of CrossCoherence => false | _ => true
      val outElems = checkOutElemsLim (ctx, lim, outShp, if cplxOut then 2 else 1)
      val _ = checkBufRealsLim (ctx, lim, IntInf.fromInt nfft, 2)
      val () =
        case #average opts of
          AvgMean => ()
        | AvgMedian =>
            let
              val realsPerSegBin = case cmode of CrossCsd => 2 | _ => 4
              val _ = checkBufRealsLim (ctx, lim,
                IntInf.* (IntInf.fromInt nSegs, IntInf.fromInt nBins), realsPerSegBin)
            in () end
      val winTensor = SpectralWindow.windowWithLimits lim (#window opts, nperseg, #windowSym opts)
      val winVec = Tensor.toRealVector winTensor
      val baseScale = computePsdScale (ctx, #scaling opts, fs, winVec)
      val scaleBins = RealVector.tabulate (nBins, fn j => binScaleAt (onesided, nfft, nBins, baseScale, j))

      val xVec = Tensor.toRealVector x
      val yVec = Tensor.toRealVector y
      val () =
        case #detrend opts of
          DetrendNone => ()
        | _ => (checkFiniteVec (ctx, "x", xVec); checkFiniteVec (ctx, "y", yVec))

      val eng = makeSegEngine (lim, nfft, onesided)
      val segBufX = RealArray.array (nfft, 0.0)
      val segBufY = RealArray.array (nfft, 0.0)
      val specX = RealArray.array (2 * nBins, 0.0)
      val specY = RealArray.array (2 * nBins, 0.0)

      val outReal = if cplxOut then RealArray.array (0, 0.0) else RealArray.array (outElems, 0.0)
      val outCplx = if cplxOut then RealArray.array (2 * outElems, 0.0) else RealArray.array (0, 0.0)

      val needPxx = case cmode of CrossCsd => false | CrossTfH2 => false | _ => true
      val needPyy = case cmode of CrossCsd => false | CrossTfH1 => false | _ => true

      val (accPxy, accPxx, accPyy) =
        case #average opts of
          AvgMean =>
            (RealArray.array (2 * nBins, 0.0),
             RealArray.array (if needPxx then nBins else 0, 0.0),
             RealArray.array (if needPyy then nBins else 0, 0.0))
        | AvgMedian =>
            (RealArray.array (2 * nSegs * nBins, 0.0),
             RealArray.array (if needPxx then nSegs * nBins else 0, 0.0),
             RealArray.array (if needPyy then nSegs * nBins else 0, 0.0))

      val invNSegs = 1.0 / Real.fromInt nSegs
      val mBias = case #average opts of AvgMedian => medianBias nSegs | AvgMean => 1.0
      val outSpan = nBins * innerX
      val inSpanX = lenX * innerX
      val inSpanY = lenY * innerY

      fun runFiber (oIdx, kIdx) =
        let
          val inBaseX = oIdx * inSpanX + kIdx
          val inBaseY = oIdx * inSpanY + kIdx
          val outBase = oIdx * outSpan + kIdx
          val () =
            case #average opts of
              AvgMean => (
                zeroTail (accPxy, 0, 2 * nBins);
                if needPxx then zeroTail (accPxx, 0, nBins) else ();
                if needPyy then zeroTail (accPyy, 0, nBins) else ()
              )
            | AvgMedian => ()

          fun runSeg s =
            if s >= nSegs then ()
            else
              let
                val sOff = s * step
                fun loadX i =
                  if i >= nperseg then ()
                  else
                    let
                      val idx = sOff + i
                      val v = if idx < lenX then RealVector.sub (xVec, inBaseX + idx * innerX) else 0.0
                    in
                      RealArray.update (segBufX, i, v);
                      loadX (i + 1)
                    end
                fun loadY i =
                  if i >= nperseg then ()
                  else
                    let
                      val idx = sOff + i
                      val v = if idx < lenY then RealVector.sub (yVec, inBaseY + idx * innerY) else 0.0
                    in
                      RealArray.update (segBufY, i, v);
                      loadY (i + 1)
                    end
                val () = loadX 0
                val () = loadY 0
                val () = detrendSegment (#detrend opts, segBufX, nperseg)
                val () = detrendSegment (#detrend opts, segBufY, nperseg)
                fun applyWin i =
                  if i >= nperseg then ()
                  else
                    let val w = RealVector.sub (winVec, i)
                    in
                      RealArray.update (segBufX, i, RealArray.sub (segBufX, i) * w);
                      RealArray.update (segBufY, i, RealArray.sub (segBufY, i) * w);
                      applyWin (i + 1)
                    end
                val () = applyWin 0
                val () = zeroTail (segBufX, nperseg, nfft)
                val () = zeroTail (segBufY, nperseg, nfft)
                val () = execSegFft (eng, nfft, segBufX, specX)
                val () = execSegFft (eng, nfft, segBufY, specY)

                fun accum j =
                  if j >= nBins then ()
                  else
                    let
                      val xr = RealArray.sub (specX, 2 * j)
                      val xi = RealArray.sub (specX, 2 * j + 1)
                      val yr = RealArray.sub (specY, 2 * j)
                      val yi = RealArray.sub (specY, 2 * j + 1)
                      val sc = RealVector.sub (scaleBins, j)
                      (* conj(X) * Y = (xr*yr + xi*yi) + i*(xr*yi - xi*yr) *)
                      val xyRe = (xr * yr + xi * yi) * sc
                      val xyIm = (xr * yi - xi * yr) * sc
                    in
                      case #average opts of
                        AvgMean => (
                          RealArray.update (accPxy, 2 * j, RealArray.sub (accPxy, 2 * j) + xyRe);
                          RealArray.update (accPxy, 2 * j + 1, RealArray.sub (accPxy, 2 * j + 1) + xyIm);
                          if needPxx then
                            RealArray.update (accPxx, j, RealArray.sub (accPxx, j) + (xr * xr + xi * xi) * sc)
                          else ();
                          if needPyy then
                            RealArray.update (accPyy, j, RealArray.sub (accPyy, j) + (yr * yr + yi * yi) * sc)
                          else ();
                          accum (j + 1)
                        )
                      | AvgMedian => (
                          RealArray.update (accPxy, 2 * (j * nSegs + s), xyRe);
                          RealArray.update (accPxy, 2 * (j * nSegs + s) + 1, xyIm);
                          if needPxx then
                            RealArray.update (accPxx, j * nSegs + s, (xr * xr + xi * xi) * sc)
                          else ();
                          if needPyy then
                            RealArray.update (accPyy, j * nSegs + s, (yr * yr + yi * yi) * sc)
                          else ();
                          accum (j + 1)
                        )
                    end
              in
                accum 0;
                runSeg (s + 1)
              end
          val () = runSeg 0

          (* For AvgMedian on complex Pxy, split real & imag into two contiguous slices for median *)
          val reTmp = case #average opts of AvgMedian => RealArray.array (nSegs, 0.0) | _ => RealArray.array (0, 0.0)
          val imTmp = case #average opts of AvgMedian => RealArray.array (nSegs, 0.0) | _ => RealArray.array (0, 0.0)

          fun finalize j =
            if j >= nBins then ()
            else
              let
                val (pxyRe, pxyIm) =
                  case #average opts of
                    AvgMean => (RealArray.sub (accPxy, 2 * j) * invNSegs,
                                RealArray.sub (accPxy, 2 * j + 1) * invNSegs)
                  | AvgMedian =>
                      let
                        val base = j * nSegs
                        fun cp s =
                          if s >= nSegs then ()
                          else (
                            RealArray.update (reTmp, s, RealArray.sub (accPxy, 2 * (base + s)));
                            RealArray.update (imTmp, s, RealArray.sub (accPxy, 2 * (base + s) + 1));
                            cp (s + 1)
                          )
                        val () = cp 0
                      in
                        (medianOfSlice (reTmp, 0, nSegs) / mBias,
                         medianOfSlice (imTmp, 0, nSegs) / mBias)
                      end
                val pxx =
                  if not needPxx then 0.0
                  else case #average opts of
                    AvgMean => RealArray.sub (accPxx, j) * invNSegs
                  | AvgMedian => medianOfSlice (accPxx, j * nSegs, nSegs) / mBias
                val pyy =
                  if not needPyy then 0.0
                  else case #average opts of
                    AvgMean => RealArray.sub (accPyy, j) * invNSegs
                  | AvgMedian => medianOfSlice (accPyy, j * nSegs, nSegs) / mBias
                val dstIdx = outBase + j * innerX
              in
                case cmode of
                  CrossCsd => (
                    RealArray.update (outCplx, 2 * dstIdx, pxyRe);
                    RealArray.update (outCplx, 2 * dstIdx + 1, pxyIm)
                  )
                | CrossCoherence =>
                    let
                      val denom = pxx * pyy
                      val coh =
                        if denom <= 0.0 then 0.0
                        else
                          let val c = (pxyRe * pxyRe + pxyIm * pxyIm) / denom
                          in if c > 1.0 then 1.0 else if c < 0.0 then 0.0 else c end
                    in
                      RealArray.update (outReal, dstIdx, coh)
                    end
                | CrossTfH1 =>
                    if pxx <= 0.0 then (
                      RealArray.update (outCplx, 2 * dstIdx, 0.0);
                      RealArray.update (outCplx, 2 * dstIdx + 1, 0.0)
                    ) else (
                      RealArray.update (outCplx, 2 * dstIdx, pxyRe / pxx);
                      RealArray.update (outCplx, 2 * dstIdx + 1, pxyIm / pxx)
                    )
                | CrossTfH2 =>
                    let
                      (* H2 = Pyy / conj(Pxy) = Pyy * Pxy / |Pxy|^2 *)
                      val magSq = pxyRe * pxyRe + pxyIm * pxyIm
                    in
                      if magSq <= 0.0 then (
                        RealArray.update (outCplx, 2 * dstIdx, 0.0);
                        RealArray.update (outCplx, 2 * dstIdx + 1, 0.0)
                      ) else (
                        RealArray.update (outCplx, 2 * dstIdx, (pyy * pxyRe) / magSq);
                        RealArray.update (outCplx, 2 * dstIdx + 1, (pyy * pxyIm) / magSq)
                      )
                    end;
                finalize (j + 1)
              end
        in
          finalize 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerX then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerX then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
      val freqsT = makeFreqs (fs, nfft, onesided)
    in
      if cplxOut then
        (freqsT, NONE, SOME (Tensor.fromComplex128RealVector (outShp, RealArray.vector outCplx)))
      else
        (freqsT, SOME (Tensor.fromRealVector (outShp, RealArray.vector outReal)), NONE)
    end

  fun csd (opts : csd_opts) (x : Tensor.f64, y : Tensor.f64) : {freqs : Tensor.f64, csd : Tensor.c128} =
    case crossSpectralCore ("Spectral.csd", CrossCsd, opts, x, y) of
      (f, _, SOME z) => {freqs = f, csd = z}
    | _ => FftError.fail (FftError.BackendError, "Spectral.csd", "unreachable")

  fun coherence (opts : csd_opts) (x : Tensor.f64, y : Tensor.f64) : {freqs : Tensor.f64, coherence : Tensor.f64} =
    case crossSpectralCore ("Spectral.coherence", CrossCoherence, opts, x, y) of
      (f, SOME c, _) => {freqs = f, coherence = c}
    | _ => FftError.fail (FftError.BackendError, "Spectral.coherence", "unreachable")

  fun tfestimate (est : tf_estimator) (opts : csd_opts) (x : Tensor.f64, y : Tensor.f64)
      : {freqs : Tensor.f64, h : Tensor.c128} =
    let
      val cm = case est of H1 => CrossTfH1 | H2 => CrossTfH2
    in
      case crossSpectralCore ("Spectral.tfestimate", cm, opts, x, y) of
        (f, _, SOME z) => {freqs = f, h = z}
      | _ => FftError.fail (FftError.BackendError, "Spectral.tfestimate", "unreachable")
    end

  (* ---- Thomson Multitaper Spectral Estimation ---- *)

  fun multitaperPsd (opts : multitaper_opts) (x : Tensor.f64)
      : {freqs : Tensor.f64, psd : Tensor.f64, fTest : Tensor.f64 option} =
    let
      val ctx = "Spectral.multitaperPsd"
      val fs = #fs opts
      val () = checkFinitePosReal (ctx, "fs", fs)
      val nw = #nw opts
      val () = checkFinitePosReal (ctx, "nw", nw)
      val lim = #limits opts
      val rk = Tensor.rank x
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val shp = Tensor.shape x
      val (outerProd, sigLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if sigLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal length along axis must be positive, got " ^ Int.toString sigLen)
        else if nw >= 0.5 * Real.fromInt sigLen then
          FftError.fail (FftError.InvalidArgument, ctx,
            "nw must be < n / 2")
        else ()
      val kmax =
        case #kmax opts of
          SOME k =>
            if k < 1 orelse k > sigLen then
              FftError.fail (FftError.InvalidArgument, ctx,
                "kmax must satisfy 1 <= kmax <= signal length")
            else k
        | NONE =>
            let val kDef = Real.floor (2.0 * nw) - 1
            in Int.min (sigLen, Int.max (1, kDef)) end
      val doFTest = #computeFTest opts
      val () =
        if doFTest andalso kmax < 2 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "harmonic F-test requires at least 2 tapers (kmax >= 2)")
        else ()
      val nfft =
        case #nfft opts of
          SOME m =>
            if m <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "nfft must be positive, got " ^ Int.toString m)
            else if m < sigLen then
              FftError.fail (FftError.InvalidArgument, ctx,
                "nfft (" ^ Int.toString m ^ ") must be >= signal length (" ^ Int.toString sigLen ^ ")")
            else m
        | NONE => sigLen
      val onesided = #onesided opts
      val nBins = if onesided then nfft div 2 + 1 else nfft
      val outShp = replaceAt (shp, ax, nBins)
      val outElems = checkOutElemsLim (ctx, lim, outShp, 1)
      val _ = checkBufRealsLim (ctx, lim, IntInf.* (IntInf.fromInt kmax, IntInf.fromInt nBins), if doFTest then 3 else 1)

      val xVec = Tensor.toRealVector x
      val () = checkFiniteVec (ctx, "input", xVec)

      val {tapers, ratios} =
        SpectralWindow.dpssWithLimits lim {n = sigLen, nw = nw, kmax = kmax, sym = SpectralWindow.Symmetric}
      val tapVec = Tensor.toRealVector tapers
      val lamVec = Tensor.toRealVector ratios
      val lamSum =
        let val s = neumaierSum (kmax, fn k => RealVector.sub (lamVec, k))
        in if s > 0.0 then s else 1.0 end

      val u0Vec = RealVector.tabulate (kmax, fn k =>
        neumaierSum (sigLen, fn i => RealVector.sub (tapVec, k * sigLen + i)))
      val u0SqSum = neumaierSum (kmax, fn k =>
        let val u = RealVector.sub (u0Vec, k) in u * u end)

      val unitScale = case #scaling opts of Density => 1.0 / fs | Spectrum => 1.0
      val scaleBins = RealVector.tabulate (nBins, fn j => binScaleAt (onesided, nfft, nBins, unitScale, j))

      val eng = makeSegEngine (lim, nfft, onesided)
      val sigBuf = RealArray.array (sigLen, 0.0)
      val workBuf = RealArray.array (nfft, 0.0)
      val specBuf = RealArray.array (2 * nBins, 0.0)
      val eigenPsd = RealArray.array (kmax * nBins, 0.0)
      val eigenCplx = if doFTest then RealArray.array (2 * kmax * nBins, 0.0) else RealArray.array (0, 0.0)
      val outPsd = RealArray.array (outElems, 0.0)
      val outFTest = if doFTest then RealArray.array (outElems, 0.0) else RealArray.array (0, 0.0)
      val outSpan = nBins * innerProd
      val inSpan = sigLen * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          fun load i =
            if i >= sigLen then ()
            else (
              RealArray.update (sigBuf, i, RealVector.sub (xVec, inBase + i * innerProd));
              load (i + 1)
            )
          val () = load 0
          val () = detrendSegment (#detrend opts, sigBuf, sigLen)
          val sigVar =
            neumaierSum (sigLen, fn i =>
              let val v = RealArray.sub (sigBuf, i) in v * v end) / Real.fromInt sigLen

          fun runTaper k =
            if k >= kmax then ()
            else
              let
                val tapOff = k * sigLen
                fun mulTap i =
                  if i >= sigLen then ()
                  else (
                    RealArray.update (workBuf, i,
                      RealArray.sub (sigBuf, i) * RealVector.sub (tapVec, tapOff + i));
                    mulTap (i + 1)
                  )
                val () = mulTap 0
                val () = zeroTail (workBuf, sigLen, nfft)
                val () = execSegFft (eng, nfft, workBuf, specBuf)
                val psdRow = k * nBins
                fun store j =
                  if j >= nBins then ()
                  else
                    let
                      val re = RealArray.sub (specBuf, 2 * j)
                      val im = RealArray.sub (specBuf, 2 * j + 1)
                      val p = (re * re + im * im) * RealVector.sub (scaleBins, j)
                    in
                      RealArray.update (eigenPsd, psdRow + j, p);
                      if doFTest then (
                        RealArray.update (eigenCplx, 2 * (psdRow + j), re);
                        RealArray.update (eigenCplx, 2 * (psdRow + j) + 1, im)
                      ) else ();
                      store (j + 1)
                    end
              in
                store 0;
                runTaper (k + 1)
              end
          val () = runTaper 0

          fun combineBin j =
            if j >= nBins then ()
            else
              let
                val psdVal =
                  case #weighting opts of
                    MtUniform =>
                      let
                        fun sumW (k, acc) =
                          if k >= kmax then acc / lamSum
                          else sumW (k + 1, acc + RealVector.sub (lamVec, k) * RealArray.sub (eigenPsd, k * nBins + j))
                      in
                        sumW (0, 0.0)
                      end
                  | MtAdaptive =>
                      let
                        val s0 =
                          if kmax >= 2 then
                            0.5 * (RealArray.sub (eigenPsd, j) + RealArray.sub (eigenPsd, nBins + j))
                          else
                            RealArray.sub (eigenPsd, j)
                        val varBin = sigVar * RealVector.sub (scaleBins, j)
                        fun iterate (it, sCur) =
                          if it >= 150 orelse Real.<= (sCur, 0.0) then sCur
                          else
                            let
                              fun accum (k, num, den) =
                                if k >= kmax then (num, den)
                                else
                                  let
                                    val lam = RealVector.sub (lamVec, k)
                                    val dDen = lam * sCur + (1.0 - lam) * varBin
                                    val d = if dDen > 0.0 then (Math.sqrt lam * sCur) / dDen else 0.0
                                    val d2 = d * d
                                  in
                                    accum (k + 1,
                                           num + d2 * RealArray.sub (eigenPsd, k * nBins + j),
                                           den + d2)
                                  end
                              val (num, den) = accum (0, 0.0, 0.0)
                              val sNext = if den > 0.0 then num / den else 0.0
                            in
                              if Real.abs (sNext - sCur) <= 1.0e~8 * (sNext + 1.0e~30) then sNext
                              else iterate (it + 1, sNext)
                            end
                      in
                        iterate (0, s0)
                      end
                val () = RealArray.update (outPsd, outBase + j * innerProd, psdVal)
                val () =
                  if doFTest then
                    let
                      fun sumMu (k, mr, mi) =
                        if k >= kmax then (mr / u0SqSum, mi / u0SqSum)
                        else
                          let
                            val u = RealVector.sub (u0Vec, k)
                            val idx = 2 * (k * nBins + j)
                          in
                            sumMu (k + 1,
                                   mr + u * RealArray.sub (eigenCplx, idx),
                                   mi + u * RealArray.sub (eigenCplx, idx + 1))
                          end
                      val (muRe, muIm) = sumMu (0, 0.0, 0.0)
                      fun sumRes (k, acc) =
                        if k >= kmax then acc
                        else
                          let
                            val u = RealVector.sub (u0Vec, k)
                            val idx = 2 * (k * nBins + j)
                            val dr = RealArray.sub (eigenCplx, idx) - muRe * u
                            val di = RealArray.sub (eigenCplx, idx + 1) - muIm * u
                          in
                            sumRes (k + 1, acc + dr * dr + di * di)
                          end
                      val resSum = sumRes (0, 0.0)
                      val num = (muRe * muRe + muIm * muIm) * u0SqSum
                      val fVal =
                        if resSum <= 1.0e~300 then 0.0
                        else Real.fromInt (kmax - 1) * num / resSum
                    in
                      RealArray.update (outFTest, outBase + j * innerProd, fVal)
                    end
                  else ()
              in
                combineBin (j + 1)
              end
        in
          combineBin 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      {
        freqs = makeFreqs (fs, nfft, onesided),
        psd = Tensor.fromRealVector (outShp, RealArray.vector outPsd),
        fTest = if doFTest then SOME (Tensor.fromRealVector (outShp, RealArray.vector outFTest)) else NONE
      }
    end

  (* ---- Lomb-Scargle Periodogram (Direct, Press-Rybicki Fast & Baluev FAP) ---- *)

  fun validateLombInputs (ctx : string, lim : FftError.limits,
                          times : Tensor.f64, values : Tensor.f64, freqs : Tensor.f64)
      : RealVector.vector * RealVector.vector * RealVector.vector * int * int =
    let
      val () =
        if Tensor.rank times <> 1 orelse Tensor.rank values <> 1 orelse Tensor.rank freqs <> 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "times, values, and freqs must all be 1-D tensors")
        else ()
      val n = Tensor.size times
      val nv = Tensor.size values
      val m = Tensor.size freqs
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "times/values must be non-empty")
        else if nv <> n then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "times length (" ^ Int.toString n ^ ") must match values length (" ^ Int.toString nv ^ ")")
        else if m <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "freqs must be non-empty")
        else ()
      val _ = checkOutElemsLim (ctx, lim, [m], 1)
      val tVec = Tensor.toRealVector times
      val yVec = Tensor.toRealVector values
      val fVec = Tensor.toRealVector freqs
      val () = checkFiniteVec (ctx, "times", tVec)
      val () = checkFiniteVec (ctx, "values", yVec)
      val () = checkFiniteVec (ctx, "freqs", fVec)
    in
      (tVec, yVec, fVec, n, m)
    end

  fun lombScargleDirectVec (precenter : bool, fitMean : bool, normalize : bool,
                            tVec : RealVector.vector, yVec : RealVector.vector,
                            fVec : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length tVec
      val m = RealVector.length fVec
      val fnN = Real.fromInt n
      val yMean = neumaierSum (n, fn i => RealVector.sub (yVec, i)) / fnN
      val centerY = fitMean orelse precenter
      val yWork = RealVector.tabulate (n, fn i =>
        let val v = RealVector.sub (yVec, i)
        in if centerY then v - yMean else v end)
      val yyOrig = neumaierSum (n, fn i =>
        let val v = RealVector.sub (yVec, i) in v * v end)
      val yyCentered = neumaierSum (n, fn i =>
        let val v = RealVector.sub (yWork, i) in v * v end)
      val normDenom = if fitMean then yyCentered else yyOrig

      fun evalFreq q =
        let
          val w = RealVector.sub (fVec, q)
          fun loop (i, xc, xs, cc, ss, cs, cSum, sSum) =
            if i >= n then (xc, xs, cc, ss, cs, cSum, sSum)
            else
              let
                val wt = w * RealVector.sub (tVec, i)
                val c = Math.cos wt
                val s = Math.sin wt
                val yv = RealVector.sub (yWork, i)
              in
                loop (i + 1, xc + yv * c, xs + yv * s,
                      cc + c * c, ss + s * s, cs + c * s,
                      cSum + c, sSum + s)
              end
          val (xc, xs, cc0, ss0, cs0, cSum, sSum) = loop (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
          val rawP =
            if fitMean then
              let
                val cBar = cSum / fnN
                val sBar = sSum / fnN
                val cc = cc0 - fnN * cBar * cBar
                val ss = ss0 - fnN * sBar * sBar
                val cs = cs0 - fnN * cBar * sBar
                val det = cc * ss - cs * cs
              in
                if det <= 1.0e~12 * fnN * fnN then 0.0
                else 0.5 * (ss * xc * xc + cc * xs * xs - 2.0 * cs * xc * xs) / det
              end
            else
              let
                val tau2 = Math.atan2 (2.0 * cs0, cc0 - ss0)
                val ct = Math.cos (0.5 * tau2)
                val st = Math.sin (0.5 * tau2)
                val yct = ct * xc + st * xs
                val yst = ct * xs - st * xc
                val cct = ct * ct * cc0 + 2.0 * ct * st * cs0 + st * st * ss0
                val sst = ct * ct * ss0 - 2.0 * ct * st * cs0 + st * st * cc0
                val t1 = if cct > 1.0e~14 * fnN then (yct * yct) / cct else 0.0
                val t2 = if sst > 1.0e~14 * fnN then (yst * yst) / sst else 0.0
              in
                0.5 * (t1 + t2)
              end
        in
          if normalize then
            if normDenom > 0.0 then rawP * (2.0 / normDenom) else 0.0
          else rawP
        end
    in
      RealVector.tabulate (m, evalFreq)
    end

  fun lombScargle (opts : lomb_scargle_opts)
                  {times : Tensor.f64, values : Tensor.f64, freqs : Tensor.f64} : Tensor.f64 =
    let
      val ctx = "Spectral.lombScargle"
      val (tVec, yVec, fVec, _, m) = validateLombInputs (ctx, #limits opts, times, values, freqs)
      val outVec = lombScargleDirectVec (#precenter opts, #fitMean opts, #normalize opts, tVec, yVec, fVec)
    in
      Tensor.fromRealVector ([m], outVec)
    end

  fun lombScargleFast (opts : lomb_scargle_fast_opts)
                      {times : Tensor.f64, values : Tensor.f64, freqs : Tensor.f64} : Tensor.f64 =
    let
      val ctx = "Spectral.lombScargleFast"
      val osamp = #oversampling opts
      val macc = #macc opts
      val () =
        if osamp < 2 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "oversampling must be >= 2, got " ^ Int.toString osamp)
        else if macc < 2 orelse macc mod 2 <> 0 orelse macc > 16 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "macc must be an even integer in [2, 16], got " ^ Int.toString macc)
        else ()
      val lim = #limits opts
      val (tVec, yVec, fVec, n, m) = validateLombInputs (ctx, lim, times, values, freqs)
      fun minMax (arr : RealVector.vector, len : int) : real * real =
        let
          val v0 = RealVector.sub (arr, 0)
          fun lp (i, mn, mx) =
            if i >= len then (mn, mx)
            else
              let val v = RealVector.sub (arr, i)
              in lp (i + 1, Real.min (mn, v), Real.max (mx, v)) end
        in
          lp (1, v0, v0)
        end
      val (tMin, tMax) = minMax (tVec, n)
      val tSpan = tMax - tMin
      fun maxAbsFreq (i, mx) =
        if i >= m then mx
        else maxAbsFreq (i + 1, Real.max (mx, Real.abs (RealVector.sub (fVec, i))))
      val wMax = maxAbsFreq (0, 0.0)
    in
      if not (Real.isFinite tSpan) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "time span overflows finite range for fast Lomb-Scargle FFT grid")
      else if tSpan <= 1.0e~14 orelse wMax <= 1.0e~14 then
        Tensor.fromRealVector ([m],
          lombScargleDirectVec (#precenter opts, #fitMean opts, #normalize opts, tVec, yVec, fVec))
      else
        let
          val tMid =
            let val mid = 0.5 * tMin + 0.5 * tMax
            in if Real.isFinite mid then mid else 0.0 end
          val dw = twoPi / (Real.fromInt osamp * tSpan)
          val dtTarget = Math.pi / (6.0 * wMax)
          val denomGrid = dw * dtTarget
          val needReal =
            if not (Real.isFinite dw) orelse not (Real.isFinite dtTarget)
               orelse not (Real.isFinite denomGrid) orelse denomGrid <= 0.0
            then Real.posInf
            else twoPi / denomGrid
          val maxGridInf =
            IntInf.min (#maxElements lim,
              IntInf.min (IntInf.div (maxIntInf, IntInf.fromInt 4),
                          IntInf.min (IntInf.div (maxRealArrInf, IntInf.fromInt 4),
                                      IntInf.div (maxRealVecInf, IntInf.fromInt 4))))
          val maxGridReal = Real.fromLargeInt maxGridInf
          val () =
            if not (Real.isFinite needReal) orelse needReal > maxGridReal then
              FftError.fail (FftError.LimitExceeded, ctx,
                "required fast Lomb-Scargle FFT grid size exceeds resource limits")
            else ()
          val nfftNeed = Int.max (16, Real.ceil needReal)
          val _ = checkBufRealsLim (ctx, lim, IntInf.fromInt nfftNeed, 4)
          val nfft =
            let
              val cand = FftPlan.nextFastLen nfftNeed
            in
              if cand mod 2 = 0 then cand else FftPlan.nextFastLen (cand + 1)
            end
          val _ = checkBufRealsLim (ctx, lim, IntInf.fromInt nfft, 4)
          val rPlan = FftPlan.planRfftWithLimits lim nfft
          val rScratch = FftPlan.allocRfftScratch rPlan
          val halfN = nfft div 2 + 1
          val dt = twoPi / (Real.fromInt nfft * dw)

          val fnN = Real.fromInt n
          val yMean = neumaierSum (n, fn i => RealVector.sub (yVec, i)) / fnN
          val centerY = #fitMean opts orelse #precenter opts
          val yWork = RealVector.tabulate (n, fn i =>
            let val v = RealVector.sub (yVec, i)
            in if centerY then v - yMean else v end)
          val yyOrig = neumaierSum (n, fn i =>
            let val v = RealVector.sub (yVec, i) in v * v end)
          val yyCentered = neumaierSum (n, fn i =>
            let val v = RealVector.sub (yWork, i) in v * v end)
          val normDenom = if #fitMean opts then yyCentered else yyOrig

          val g1 = RealArray.array (nfft, 0.0)
          val g2 = RealArray.array (nfft, 0.0)
          val halfMacc = macc div 2
          val denom = RealVector.tabulate (macc, fn j =>
            let
              fun prod (k, acc) =
                if k >= macc then acc
                else if k = j then prod (k + 1, acc)
                else prod (k + 1, acc * Real.fromInt (j - k))
            in
              prod (0, 1.0)
            end)

          fun wrapIdx (idx : int) : int =
            let val r = idx mod nfft
            in if r < 0 then r + nfft else r end

          fun extirpolate i =
            if i >= n then ()
            else
              let
                val x = (RealVector.sub (tVec, i) - tMid) / dt
                val k0 = Real.floor x - (halfMacc - 1)
                val yi = RealVector.sub (yWork, i)
                fun findHit j =
                  if j >= macc then NONE
                  else if Real.abs (x - Real.fromInt (k0 + j)) < 1.0e~13 then SOME j
                  else findHit (j + 1)
              in
                case findHit 0 of
                  SOME j =>
                    let val idx = wrapIdx (k0 + j)
                    in
                      RealArray.update (g1, idx, RealArray.sub (g1, idx) + yi);
                      RealArray.update (g2, idx, RealArray.sub (g2, idx) + 1.0);
                      extirpolate (i + 1)
                    end
                | NONE =>
                    let
                      fun prodAll (k, acc) =
                        if k >= macc then acc
                        else prodAll (k + 1, acc * (x - Real.fromInt (k0 + k)))
                      val p = prodAll (0, 1.0)
                      fun spread j =
                        if j >= macc then ()
                        else
                          let
                            val w = p / ((x - Real.fromInt (k0 + j)) * RealVector.sub (denom, j))
                            val idx = wrapIdx (k0 + j)
                          in
                            RealArray.update (g1, idx, RealArray.sub (g1, idx) + yi * w);
                            RealArray.update (g2, idx, RealArray.sub (g2, idx) + w);
                            spread (j + 1)
                          end
                    in
                      spread 0;
                      extirpolate (i + 1)
                    end
              end
          val () = extirpolate 0

          val f1Arr = RealArray.array (2 * halfN, 0.0)
          val f2Arr = RealArray.array (2 * halfN, 0.0)
          val () =
            FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
              {src = RealArray.vector g1, dst = f1Arr}
          val () =
            FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
              {src = RealArray.vector g2, dst = f2Arr}

          val d6 = Vector.fromList [~120.0, 24.0, ~12.0, 12.0, ~24.0, 120.0]

          fun readBin (arr : RealArray.array, idx : int) : real * real =
            if idx < 0 then
              let val k = ~idx
              in
                if k < halfN then (RealArray.sub (arr, 2 * k), ~(RealArray.sub (arr, 2 * k + 1)))
                else (0.0, 0.0)
              end
            else if idx < halfN then
              (RealArray.sub (arr, 2 * idx), RealArray.sub (arr, 2 * idx + 1))
            else (0.0, 0.0)

          fun interpSpec (arr : RealArray.array, u : real) : real * real =
            let
              val j0 = Real.floor u
              val f = u - Real.fromInt j0
              fun findExact r =
                if r >= 6 then NONE
                else if Real.abs (f - Real.fromInt (r - 2)) < 1.0e~13 then SOME r
                else findExact (r + 1)
            in
              case findExact 0 of
                SOME r => readBin (arr, j0 - 2 + r)
              | NONE =>
                  let
                    val p = (f + 2.0) * (f + 1.0) * f * (f - 1.0) * (f - 2.0) * (f - 3.0)
                    fun sumR (r, ar, ai) =
                      if r >= 6 then (ar, ai)
                      else
                        let
                          val (vr, vi) = readBin (arr, j0 - 2 + r)
                          val w = p / ((f - Real.fromInt (r - 2)) * Vector.sub (d6, r))
                        in
                          sumR (r + 1, ar + w * vr, ai + w * vi)
                        end
                  in
                    sumR (0, 0.0, 0.0)
                  end
            end

          val fitMean = #fitMean opts
          val normalize = #normalize opts

          fun evalFast q =
            let
              val w = Real.abs (RealVector.sub (fVec, q))
              val u = w / dw
              val (s1Re, s1Im) = interpSpec (f1Arr, u)
              val (s22Re, s22Im) = interpSpec (f2Arr, 2.0 * u)
              val xc = s1Re
              val xs = ~s1Im
              val c2 = s22Re
              val s2i = ~s22Im
              val rawP =
                if fitMean then
                  let
                    val (s21Re, s21Im) = interpSpec (f2Arr, u)
                    val cBar = s21Re / fnN
                    val sBar = (~s21Im) / fnN
                    val cc = 0.5 * (fnN + c2) - fnN * cBar * cBar
                    val ss = 0.5 * (fnN - c2) - fnN * sBar * sBar
                    val cs = 0.5 * s2i - fnN * cBar * sBar
                    val det = cc * ss - cs * cs
                  in
                    if det <= 1.0e~12 * fnN * fnN then 0.0
                    else 0.5 * (ss * xc * xc + cc * xs * xs - 2.0 * cs * xc * xs) / det
                  end
                else
                  let
                    val cc0 = 0.5 * (fnN + c2)
                    val ss0 = 0.5 * (fnN - c2)
                    val cs0 = 0.5 * s2i
                    val tau2 = Math.atan2 (2.0 * cs0, cc0 - ss0)
                    val ct = Math.cos (0.5 * tau2)
                    val st = Math.sin (0.5 * tau2)
                    val yct = ct * xc + st * xs
                    val yst = ct * xs - st * xc
                    val cct = ct * ct * cc0 + 2.0 * ct * st * cs0 + st * st * ss0
                    val sst = ct * ct * ss0 - 2.0 * ct * st * cs0 + st * st * cc0
                    val t1 = if cct > 1.0e~14 * fnN then (yct * yct) / cct else 0.0
                    val t2 = if sst > 1.0e~14 * fnN then (yst * yst) / sst else 0.0
                  in
                    0.5 * (t1 + t2)
                  end
            in
              if normalize then
                if normDenom > 0.0 then rawP * (2.0 / normDenom) else 0.0
              else rawP
            end
        in
          Tensor.fromRealVector ([m], RealVector.tabulate (m, evalFast))
        end
    end

  fun lombScargleFap {power : real, nSamples : int, maxFreq : real, timesVar : real, fitMean : bool} : real =
    let
      val ctx = "Spectral.lombScargleFap"
      val () = checkFiniteReal (ctx, "power", power)
      val () = checkFinitePosReal (ctx, "maxFreq", maxFreq)
      val () = checkFiniteReal (ctx, "timesVar", timesVar)
      val dH = if fitMean then 1 else 0
      val dK = dH + 2
      val () =
        if nSamples <= dK + 1 then
          FftError.fail (FftError.InvalidLength, ctx,
            "nSamples must be > " ^ Int.toString (dK + 1) ^ ", got " ^ Int.toString nSamples)
        else if power < 0.0 orelse power > 1.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "normalized power must be in [0, 1], got " ^ Real.toString power)
        else if timesVar < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "timesVar must be non-negative")
        else ()
    in
      if Real.== (power, 0.0) then 1.0
      else if Real.== (power, 1.0) then 0.0
      else
        let
          val nh = Real.fromInt (nSamples - dH)
          val nk = Real.fromInt (nSamples - dK)
          val logOneMinusZ = Special.log1p (~power)
          val pSingle = Math.exp (0.5 * nk * logOneMinusZ)
          val gammaRatio = Math.exp (Special.lgamma (0.5 * nh) - Special.lgamma (0.5 * (nh - 1.0)))
          val effWidth = (maxFreq / Math.pi) * Math.sqrt (Math.pi * timesVar)
          val tau = gammaRatio * effWidth * Math.exp (0.5 * (nk - 1.0) * logOneMinusZ) * Math.sqrt power
          val fap = pSingle + (1.0 - pSingle) * (~(Special.expm1 (~tau)))
        in
          if fap < 0.0 then 0.0 else if fap > 1.0 then 1.0 else fap
        end
    end

  (* ---- Unwrap, Analytic Signal, Cepstrum, Group Delay & Resampling ---- *)

  fun floorMod (x : real, m : real) : real =
    let
      val r = x - m * Real.realFloor (x / m)
    in
      if r >= m then r - m else if r < 0.0 then r + m else r
    end

  fun unwrapArrSlice (buf : RealArray.array, len : int, discont : real, period : real) : unit =
    if len <= 1 then ()
    else
      let
        val halfP = 0.5 * period
        val lo = ~halfP
        fun lp (i, prevOrig, cumShift) =
          if i >= len then ()
          else
            let
              val cur = RealArray.sub (buf, i)
              val dd = cur - prevOrig
              val ddMod0 = floorMod (dd - lo, period) + lo
              val ddMod = if Real.== (ddMod0, lo) andalso dd > 0.0 then halfP else ddMod0
              val corr = if Real.abs dd < discont then 0.0 else ddMod - dd
              val shift = cumShift + corr
            in
              RealArray.update (buf, i, cur + shift);
              lp (i + 1, cur, shift)
            end
      in
        lp (1, RealArray.sub (buf, 0), 0.0)
      end

  fun unwrap {discont : real option, period : real, axis : int} (p : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.unwrap"
      val () = checkFinitePosReal (ctx, "period", period)
      val disc =
        case discont of
          NONE => 0.5 * period
        | SOME d =>
            let val () = checkFiniteReal (ctx, "discont", d)
            in
              if d < 0.0 then
                FftError.fail (FftError.InvalidArgument, ctx, "discont must be non-negative")
              else d
            end
      val rk = Tensor.rank p
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape p
      val pVec = Tensor.toRealVector p
      val () = checkFiniteVec (ctx, "phase", pVec)
      val (outerProd, axLen, innerProd) = splitShapeAround (shp, ax)
      val total = Tensor.size p
    in
      if total = 0 orelse axLen <= 1 then Tensor.fromRealVector (shp, pVec)
      else
        let
          val outArr = RealArray.array (total, 0.0)
          val fiber = RealArray.array (axLen, 0.0)
          val span = axLen * innerProd
          fun runFiber (oIdx, kIdx) =
            let
              val base = oIdx * span + kIdx
              fun load i =
                if i >= axLen then ()
                else (RealArray.update (fiber, i, RealVector.sub (pVec, base + i * innerProd));
                      load (i + 1))
              val () = load 0
              val () = unwrapArrSlice (fiber, axLen, disc, period)
              fun store i =
                if i >= axLen then ()
                else (RealArray.update (outArr, base + i * innerProd, RealArray.sub (fiber, i));
                      store (i + 1))
            in
              store 0
            end
          fun lpOuter oIdx =
            if oIdx >= outerProd then ()
            else
              let
                fun lpInner kIdx =
                  if kIdx >= innerProd then ()
                  else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
              in
                lpInner 0;
                lpOuter (oIdx + 1)
              end
          val () = lpOuter 0
        in
          Tensor.fromRealVector (shp, RealArray.vector outArr)
        end
    end

  fun hilbert {n : int option, axis : int, limits : FftError.limits} (x : Tensor.f64) : Tensor.c128 =
    let
      val ctx = "Spectral.hilbert"
      val rk = Tensor.rank x
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape x
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if inLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal length along axis must be positive, got " ^ Int.toString inLen)
        else ()
      val nfft =
        case n of
          NONE => inLen
        | SOME m =>
            if m <= 0 then
              FftError.fail (FftError.InvalidLength, ctx, "n must be positive, got " ^ Int.toString m)
            else m
      val outShp = replaceAt (shp, ax, nfft)
      val outElems = checkOutElemsLim (ctx, limits, outShp, 2)
      val plan = FftPlan.planC128WithLimits limits nfft
      val scratch = FftPlan.allocScratch plan
      val copyLen = Int.min (inLen, nfft)
      val hMul = RealVector.tabulate (nfft, fn k =>
        if k = 0 then 1.0
        else if nfft mod 2 = 0 then
          if k < nfft div 2 then 2.0
          else if k = nfft div 2 then 1.0
          else 0.0
        else
          if k <= nfft div 2 then 2.0 else 0.0)
      val xVec = Tensor.toRealVector x
      val work = RealArray.array (2 * nfft, 0.0)
      val outArr = RealArray.array (2 * outElems, 0.0)
      val inSpan = inLen * innerProd
      val outSpan = nfft * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          fun load i =
            if i >= copyLen then ()
            else (
              RealArray.update (work, 2 * i, RealVector.sub (xVec, inBase + i * innerProd));
              RealArray.update (work, 2 * i + 1, 0.0);
              load (i + 1)
            )
          val () = load 0
          val () = zeroTail (work, 2 * copyLen, 2 * nfft)
          val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Backward} work
          fun mulH i =
            if i >= nfft then ()
            else
              let val m = RealVector.sub (hMul, i)
              in
                RealArray.update (work, 2 * i, RealArray.sub (work, 2 * i) * m);
                RealArray.update (work, 2 * i + 1, RealArray.sub (work, 2 * i + 1) * m);
                mulH (i + 1)
              end
          val () = mulH 0
          val () = FftPlan.execC128InPlace (plan, scratch) {forward = false, norm = FftPlan.Backward} work
          fun store i =
            if i >= nfft then ()
            else
              let val dst = 2 * (outBase + i * innerProd)
              in
                RealArray.update (outArr, dst, RealArray.sub (work, 2 * i));
                RealArray.update (outArr, dst + 1, RealArray.sub (work, 2 * i + 1));
                store (i + 1)
              end
        in
          store 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromComplex128RealVector (outShp, RealArray.vector outArr)
    end

  fun envelope (opts : {n : int option, axis : int, limits : FftError.limits}) (x : Tensor.f64) : Tensor.f64 =
    let
      val z = hilbert opts x
      val shp = Tensor.shape z
      val zv = Tensor.toComplex128RealVector z
      val n = Tensor.size z
      val env = RealVector.tabulate (n, fn i =>
        Special.hypot (RealVector.sub (zv, 2 * i), RealVector.sub (zv, 2 * i + 1)))
    in
      Tensor.fromRealVector (shp, env)
    end

  fun instantaneousFreq {fs : real, n : int option, axis : int, limits : FftError.limits}
                        (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.instantaneousFreq"
      val () = checkFinitePosReal (ctx, "fs", fs)
      val rk = Tensor.rank x
      val ax = normalizeAxis (ctx, rk, axis)
      val z = hilbert {n = n, axis = ax, limits = limits} x
      val zShp = Tensor.shape z
      val (outerProd, zLen, innerProd) = splitShapeAround (zShp, ax)
      val () =
        if zLen < 2 then
          FftError.fail (FftError.InvalidLength, ctx,
            "instantaneousFreq requires analytic signal length >= 2 along axis, got " ^ Int.toString zLen)
        else ()
      val outLen = zLen - 1
      val outShp = replaceAt (zShp, ax, outLen)
      val outElems = checkOutElemsLim (ctx, limits, outShp, 1)
      val zv = Tensor.toComplex128RealVector z
      val phaseBuf = RealArray.array (zLen, 0.0)
      val outArr = RealArray.array (outElems, 0.0)
      val scale = fs / twoPi
      val inSpan = zLen * innerProd
      val outSpan = outLen * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          fun load i =
            if i >= zLen then ()
            else
              let
                val idx = 2 * (inBase + i * innerProd)
                val re = RealVector.sub (zv, idx)
                val im = RealVector.sub (zv, idx + 1)
                val () =
                  if Real.isFinite re andalso Real.isFinite im then ()
                  else FftError.fail (FftError.NonFiniteInput, ctx,
                    "analytic signal contains non-finite values")
              in
                RealArray.update (phaseBuf, i, Math.atan2 (im, re));
                load (i + 1)
              end
          val () = load 0
          val () = unwrapArrSlice (phaseBuf, zLen, Math.pi, twoPi)
          fun diff i =
            if i >= outLen then ()
            else (
              RealArray.update (outArr, outBase + i * innerProd,
                (RealArray.sub (phaseBuf, i + 1) - RealArray.sub (phaseBuf, i)) * scale);
              diff (i + 1)
            )
        in
          diff 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun realCepstrum {n : int option, axis : int, limits : FftError.limits} (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.realCepstrum"
      val rk = Tensor.rank x
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape x
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if inLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal length along axis must be positive, got " ^ Int.toString inLen)
        else ()
      val nfft =
        case n of
          NONE => inLen
        | SOME m =>
            if m <= 0 then
              FftError.fail (FftError.InvalidLength, ctx, "n must be positive, got " ^ Int.toString m)
            else m
      val outShp = replaceAt (shp, ax, nfft)
      val outElems = checkOutElemsLim (ctx, limits, outShp, 1)
      val rPlan = FftPlan.planRfftWithLimits limits nfft
      val rScratch = FftPlan.allocRfftScratch rPlan
      val halfN = nfft div 2 + 1
      val copyLen = Int.min (inLen, nfft)
      val xVec = Tensor.toRealVector x
      val inBuf = RealArray.array (nfft, 0.0)
      val specBuf = RealArray.array (2 * halfN, 0.0)
      val cepsBuf = RealArray.array (nfft, 0.0)
      val outArr = RealArray.array (outElems, 0.0)
      val inSpan = inLen * innerProd
      val outSpan = nfft * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          fun load i =
            if i >= copyLen then ()
            else (RealArray.update (inBuf, i, RealVector.sub (xVec, inBase + i * innerProd));
                  load (i + 1))
          val () = load 0
          val () = zeroTail (inBuf, copyLen, nfft)
          val () =
            FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Backward}
              {src = RealArray.vector inBuf, dst = specBuf}
          fun logMag j =
            if j >= halfN then ()
            else
              let
                val re = RealArray.sub (specBuf, 2 * j)
                val im = RealArray.sub (specBuf, 2 * j + 1)
                val mag = Special.hypot (re, im)
                val lm = Math.ln mag
              in
                RealArray.update (specBuf, 2 * j, lm);
                RealArray.update (specBuf, 2 * j + 1, 0.0);
                logMag (j + 1)
              end
          val () = logMag 0
          val () =
            FftPlan.execIrfftInto (rPlan, rScratch) {norm = FftPlan.Backward}
              {src = RealArray.vector specBuf, dst = cepsBuf}
          fun store i =
            if i >= nfft then ()
            else (RealArray.update (outArr, outBase + i * innerProd, RealArray.sub (cepsBuf, i));
                  store (i + 1))
        in
          store 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun complexCepstrum {n : int option, axis : int, limits : FftError.limits}
                      (x : Tensor.f64) : {cepstrum : Tensor.f64, delay : int} =
    let
      val ctx = "Spectral.complexCepstrum"
      val () =
        if Tensor.rank x <> 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "complexCepstrum requires a 1-D tensor, got rank " ^ Int.toString (Tensor.rank x))
        else ()
      val _ = normalizeAxis (ctx, 1, axis)
      val inLen = Tensor.size x
      val () =
        if inLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "input length must be positive")
        else ()
      val nfft =
        case n of
          NONE => inLen
        | SOME m =>
            if m <= 0 then
              FftError.fail (FftError.InvalidLength, ctx, "n must be positive, got " ^ Int.toString m)
            else m
      val _ = checkOutElemsLim (ctx, limits, [nfft], 2)
      val plan = FftPlan.planC128WithLimits limits nfft
      val scratch = FftPlan.allocScratch plan
      val xVec = Tensor.toRealVector x
      val () = checkFiniteVec (ctx, "input", xVec)
      val copyLen = Int.min (inLen, nfft)
      val work = RealArray.array (2 * nfft, 0.0)
      fun load i =
        if i >= copyLen then ()
        else (RealArray.update (work, 2 * i, RealVector.sub (xVec, i));
              RealArray.update (work, 2 * i + 1, 0.0);
              load (i + 1))
      val () = load 0
      val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Backward} work

      val logMag = RealArray.array (nfft, 0.0)
      val phase = RealArray.array (nfft, 0.0)
      fun extract i =
        if i >= nfft then ()
        else
          let
            val re = RealArray.sub (work, 2 * i)
            val im = RealArray.sub (work, 2 * i + 1)
            val mag = Special.hypot (re, im)
          in
            RealArray.update (logMag, i, Math.ln mag);
            RealArray.update (phase, i, Math.atan2 (im, re));
            extract (i + 1)
          end
      val () = extract 0
      val () = unwrapArrSlice (phase, nfft, Math.pi, twoPi)
      val delay =
        if nfft = 1 then 0
        else if nfft mod 2 = 0 then
          Real.round (~(RealArray.sub (phase, nfft div 2)) / Math.pi)
        else
          let
            val mid = nfft div 2
            val s = RealArray.sub (phase, mid) + RealArray.sub (phase, mid + 1)
          in
            Real.round (~s / twoPi)
          end
      val stepPhase = (twoPi * Real.fromInt delay) / Real.fromInt nfft
      fun setLogSpec i =
        if i >= nfft then ()
        else
          let
            val lm = RealArray.sub (logMag, i)
            val ph = RealArray.sub (phase, i) + stepPhase * Real.fromInt i
          in
            RealArray.update (work, 2 * i, lm);
            RealArray.update (work, 2 * i + 1, ph);
            setLogSpec (i + 1)
          end
      val () = setLogSpec 0
      val () = FftPlan.execC128InPlace (plan, scratch) {forward = false, norm = FftPlan.Backward} work
      val ceps = RealVector.tabulate (nfft, fn i => RealArray.sub (work, 2 * i))
    in
      {
        cepstrum = Tensor.fromRealVector ([nfft], ceps),
        delay = delay
      }
    end

  fun minimumPhase {method : min_phase_method, nfft : int option, limits : FftError.limits}
                   (h : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.minimumPhase"
      val () =
        if Tensor.rank h <> 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "minimumPhase requires a 1-D filter tensor, got rank " ^ Int.toString (Tensor.rank h))
        else ()
      val lenH = Tensor.size h
      val () =
        if lenH < 3 then
          FftError.fail (FftError.InvalidLength, ctx,
            "filter h must have at least 3 samples, got " ^ Int.toString lenH)
        else ()
      val hVec = Tensor.toRealVector h
      val () = checkFiniteVec (ctx, "h", hVec)
      val nHalf = lenH div 2
      val useNfft =
        case nfft of
          SOME m =>
            if m < lenH then
              FftError.fail (FftError.InvalidArgument, ctx,
                "nfft (" ^ Int.toString m ^ ") must be >= length(h) (" ^ Int.toString lenH ^ ")")
            else m
        | NONE =>
            let
              val targetInf = IntInf.* (IntInf.fromInt 200, IntInf.fromInt (lenH - 1))
              fun pow2Inf p =
                if IntInf.>= (p, targetInf) then p
                else pow2Inf (IntInf.* (p, IntInf.fromInt 2))
              val pInf = pow2Inf (IntInf.fromInt 1)
            in
              checkBufRealsLim (ctx, limits, pInf, 2)
            end
      val _ = checkOutElemsLim (ctx, limits, [useNfft], 2)
      val plan = FftPlan.planC128WithLimits limits useNfft
      val scratch = FftPlan.allocScratch plan
      val nOut = nHalf + lenH mod 2
    in
      case method of
        Homomorphic =>
          let
            val work = RealArray.array (2 * useNfft, 0.0)
            fun load i =
              if i >= lenH then ()
              else (RealArray.update (work, 2 * i, RealVector.sub (hVec, i)); load (i + 1))
            val () = load 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Backward} work
            val mags = RealArray.array (useNfft, 0.0)
            fun findPosMin (i, posMinOpt) =
              if i >= useNfft then posMinOpt
              else
                let
                  val mag = Special.hypot (RealArray.sub (work, 2 * i), RealArray.sub (work, 2 * i + 1))
                  val () = RealArray.update (mags, i, mag)
                  val opt' =
                    if mag > 0.0 then
                      case posMinOpt of NONE => SOME mag | SOME cur => SOME (Real.min (cur, mag))
                    else posMinOpt
                in
                  findPosMin (i + 1, opt')
                end
            val epsAdd =
              case findPosMin (0, NONE) of
                NONE => 1.0e~30
              | SOME pm => 1.0e~7 * pm
            fun setLog i =
              if i >= useNfft then ()
              else (
                RealArray.update (work, 2 * i, 0.5 * Math.ln (RealArray.sub (mags, i) + epsAdd));
                RealArray.update (work, 2 * i + 1, 0.0);
                setLog (i + 1)
              )
            val () = setLog 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = false, norm = FftPlan.Backward} work
            val stop = (lenH + 1) div 2
            fun applyCausalWin i =
              if i >= useNfft then ()
              else
                let
                  val w =
                    if i = 0 then 1.0
                    else if i < stop then 2.0
                    else if lenH mod 2 = 1 andalso i = stop then 1.0
                    else 0.0
                in
                  RealArray.update (work, 2 * i, RealArray.sub (work, 2 * i) * w);
                  RealArray.update (work, 2 * i + 1, 0.0);
                  applyCausalWin (i + 1)
                end
            val () = applyCausalWin 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Backward} work
            fun expSpec i =
              if i >= useNfft then ()
              else
                let
                  val re = RealArray.sub (work, 2 * i)
                  val im = RealArray.sub (work, 2 * i + 1)
                  val ea = Math.exp re
                in
                  RealArray.update (work, 2 * i, ea * Math.cos im);
                  RealArray.update (work, 2 * i + 1, ea * Math.sin im);
                  expSpec (i + 1)
                end
            val () = expSpec 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = false, norm = FftPlan.Backward} work
            val outVec = RealVector.tabulate (nOut, fn i => RealArray.sub (work, 2 * i))
          in
            Tensor.fromRealVector ([nOut], outVec)
          end
      | Hilbert =>
          let
            val work = RealArray.array (2 * useNfft, 0.0)
            fun load i =
              if i >= lenH then ()
              else (RealArray.update (work, 2 * i, RealVector.sub (hVec, i)); load (i + 1))
            val () = load 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Backward} work
            val wStep = (twoPi / Real.fromInt useNfft) * Real.fromInt nHalf
            val hAmp = RealArray.array (useNfft, 0.0)
            fun compAmp (k, mn, mx) =
              if k >= useNfft then (mn, mx)
              else
                let
                  val ang = wStep * Real.fromInt k
                  val hr = RealArray.sub (work, 2 * k)
                  val hi = RealArray.sub (work, 2 * k + 1)
                  val valR = hr * Math.cos ang - hi * Math.sin ang
                in
                  RealArray.update (hAmp, k, valR);
                  compAmp (k + 1, Real.min (mn, valR), Real.max (mx, valR))
                end
            val (minH, maxH) = compAmp (0, Real.posInf, Real.negInf)
            val dp = maxH - 1.0
            val ds = ~minH
            val denom = Math.sqrt (Real.max (0.0, 1.0 + dp + ds)) + Math.sqrt (Real.max (0.0, 1.0 - dp + ds))
            val sScale = if denom > 0.0 then 4.0 / (denom * denom) else 1.0
            fun normMag k =
              if k >= useNfft then ()
              else
                let
                  val v = Real.max (0.0, (RealArray.sub (hAmp, k) + ds) * sScale)
                  val m = Math.sqrt v + 1.0e~10
                in
                  RealArray.update (hAmp, k, m);
                  RealArray.update (work, 2 * k, Math.ln m);
                  RealArray.update (work, 2 * k + 1, 0.0);
                  normMag (k + 1)
                end
            val () = normMag 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = false, norm = FftPlan.Backward} work
            val midpt = useNfft div 2
            fun applySig k =
              if k >= useNfft then ()
              else
                let
                  val sigK =
                    if k = 0 orelse (useNfft mod 2 = 0 andalso k = midpt) then 0.0
                    else if k < midpt then 1.0
                    else ~1.0
                in
                  RealArray.update (work, 2 * k, RealArray.sub (work, 2 * k) * sigK);
                  RealArray.update (work, 2 * k + 1, RealArray.sub (work, 2 * k + 1) * sigK);
                  applySig (k + 1)
                end
            val () = applySig 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Backward} work
            fun mulExp k =
              if k >= useNfft then ()
              else
                let
                  val mag = RealArray.sub (hAmp, k)
                  val zr = RealArray.sub (work, 2 * k)
                  val zi = RealArray.sub (work, 2 * k + 1)
                  val ea = mag * Math.exp zr
                in
                  RealArray.update (work, 2 * k, ea * Math.cos zi);
                  RealArray.update (work, 2 * k + 1, ea * Math.sin zi);
                  mulExp (k + 1)
                end
            val () = mulExp 0
            val () = FftPlan.execC128InPlace (plan, scratch) {forward = false, norm = FftPlan.Backward} work
            val outVec = RealVector.tabulate (nOut, fn i => RealArray.sub (work, 2 * i))
          in
            Tensor.fromRealVector ([nOut], outVec)
          end
    end

  fun groupDelay {b : Tensor.f64, a : Tensor.f64, freqs : Tensor.f64 option,
                  nFreqs : int, whole : bool, fs : real}
      : {freqs : Tensor.f64, delay : Tensor.f64} =
    let
      val ctx = "Spectral.groupDelay"
      val () = checkFinitePosReal (ctx, "fs", fs)
      val () =
        if Tensor.rank b <> 1 orelse Tensor.rank a <> 1 then
          FftError.fail (FftError.InvalidShape, ctx, "filter coefficients b and a must be 1-D")
        else ()
      val lb = Tensor.size b
      val la = Tensor.size a
      val () =
        if lb <= 0 orelse la <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "filter coefficients b and a must be non-empty")
        else ()
      val bVec = Tensor.toRealVector b
      val aVec = Tensor.toRealVector a
      val () = checkFiniteVec (ctx, "b", bVec)
      val () = checkFiniteVec (ctx, "a", aVec)

      val fVec =
        case freqs of
          SOME fT =>
            let
              val () =
                if Tensor.rank fT <> 1 then
                  FftError.fail (FftError.InvalidShape, ctx, "freqs must be 1-D")
                else if Tensor.size fT <= 0 then
                  FftError.fail (FftError.InvalidLength, ctx, "freqs must be non-empty")
                else ()
              val fv = Tensor.toRealVector fT
              val () = checkFiniteVec (ctx, "freqs", fv)
            in
              fv
            end
        | NONE =>
            let
              val () =
                if nFreqs <= 0 then
                  FftError.fail (FftError.InvalidLength, ctx,
                    "nFreqs must be positive, got " ^ Int.toString nFreqs)
                else ()
              val span = if whole then fs else 0.5 * fs
              val step = span / Real.fromInt nFreqs
            in
              RealVector.tabulate (nFreqs, fn k => Real.fromInt k * step)
            end

      val lc = lb + la - 1
      val cArr = RealArray.array (lc, 0.0)
      fun convB i =
        if i >= lb then ()
        else
          let
            val bi = RealVector.sub (bVec, i)
            fun convA j =
              if j >= la then ()
              else
                let
                  val aj = RealVector.sub (aVec, la - 1 - j)
                  val idx = i + j
                in
                  RealArray.update (cArr, idx, RealArray.sub (cArr, idx) + bi * aj);
                  convA (j + 1)
                end
          in
            convA 0;
            convB (i + 1)
          end
      val () = convB 0
      val cVec = RealArray.vector cArr
      val aOff = Real.fromInt (la - 1)
      val m = RealVector.length fVec

      fun evalDelay q =
        let
          val w = twoPi * RealVector.sub (fVec, q) / fs
          val zr = Math.cos (~w)
          val zi = Math.sin (~w)
          (* Horner evaluation of sum_{k=0}^{lc-1} c[k] z^k and sum k*c[k] z^k *)
          fun horner (k, nr, ni, dr, di) =
            if k < 0 then (nr, ni, dr, di)
            else
              let
                val ck = RealVector.sub (cVec, k)
                val rck = Real.fromInt k * ck
                val nr' = rck + nr * zr - ni * zi
                val ni' = nr * zi + ni * zr
                val dr' = ck + dr * zr - di * zi
                val di' = dr * zi + di * zr
              in
                horner (k - 1, nr', ni', dr', di')
              end
          val (nr, ni, dr, di) = horner (lc - 1, 0.0, 0.0, 0.0, 0.0)
          val denSq = dr * dr + di * di
        in
          if denSq <= 1.0e~300 then 0.0
          else
            let
              val gd = (nr * dr + ni * di) / denSq - aOff
            in
              if Real.isFinite gd then gd else 0.0
            end
        end
    in
      {
        freqs = Tensor.fromRealVector ([m], fVec),
        delay = Tensor.fromRealVector ([m], RealVector.tabulate (m, evalDelay))
      }
    end

  fun buildFoldedRealWindow (lim : FftError.limits, wk : SpectralWindow.window_kind, n : int) : RealVector.vector =
    let
      val w = Tensor.toRealVector (SpectralWindow.windowWithLimits lim (wk, n, SpectralWindow.Periodic))
      val shift = n div 2
      val wShift = RealVector.tabulate (n, fn k => RealVector.sub (w, (k + shift) mod n))
      val m = n div 2 + 1
    in
      RealVector.tabulate (m, fn k =>
        if k = 0 then RealVector.sub (wShift, 0)
        else 0.5 * (RealVector.sub (wShift, k) + RealVector.sub (wShift, n - k)))
    end

  fun buildShiftedWindow (lim : FftError.limits, wk : SpectralWindow.window_kind, n : int) : RealVector.vector =
    let
      val w = Tensor.toRealVector (SpectralWindow.windowWithLimits lim (wk, n, SpectralWindow.Periodic))
      val shift = n div 2
    in
      RealVector.tabulate (n, fn k => RealVector.sub (w, (k + shift) mod n))
    end

  fun resample {num : int, axis : int, window : SpectralWindow.window_kind option, limits : FftError.limits}
               (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.resample"
      val () =
        if num <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "num must be positive, got " ^ Int.toString num)
        else ()
      val rk = Tensor.rank x
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape x
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if inLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input length along axis must be positive, got " ^ Int.toString inLen)
        else ()
      val outShp = replaceAt (shp, ax, num)
      val outElems = checkOutElemsLim (ctx, limits, outShp, 1)
      val _ = checkBufRealsLim (ctx, limits, IntInf.fromInt (Int.max (inLen, num)), 2)

      val fwdPlan = FftPlan.planRfftWithLimits limits inLen
      val fwdScratch = FftPlan.allocRfftScratch fwdPlan
      val invPlan = FftPlan.planRfftWithLimits limits num
      val invScratch = FftPlan.allocRfftScratch invPlan
      val inBins = inLen div 2 + 1
      val outBins = num div 2 + 1
      val nMin = Int.min (num, inLen)
      val nyqCount = nMin div 2 + 1
      val winOpt = Option.map (fn wk => buildFoldedRealWindow (limits, wk, inLen)) window

      val xVec = Tensor.toRealVector x
      val inBuf = RealArray.array (inLen, 0.0)
      val specIn = RealArray.array (2 * inBins, 0.0)
      val specOut = RealArray.array (2 * outBins, 0.0)
      val outBuf = RealArray.array (num, 0.0)
      val outArr = RealArray.array (outElems, 0.0)
      val outScale = Real.fromInt num / Real.fromInt inLen
      val inSpan = inLen * innerProd
      val outSpan = num * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          fun load i =
            if i >= inLen then ()
            else (RealArray.update (inBuf, i, RealVector.sub (xVec, inBase + i * innerProd));
                  load (i + 1))
          val () = load 0
          val () =
            FftPlan.execRfftInto (fwdPlan, fwdScratch) {norm = FftPlan.Backward}
              {src = RealArray.vector inBuf, dst = specIn}
          val () =
            case winOpt of
              NONE => ()
            | SOME wv =>
                let
                  fun mw k =
                    if k >= inBins then ()
                    else
                      let val w = RealVector.sub (wv, k)
                      in
                        RealArray.update (specIn, 2 * k, RealArray.sub (specIn, 2 * k) * w);
                        RealArray.update (specIn, 2 * k + 1, RealArray.sub (specIn, 2 * k + 1) * w);
                        mw (k + 1)
                      end
                in
                  mw 0
                end
          val () = zeroTail (specOut, 0, 2 * outBins)
          fun copyBins k =
            if k >= nyqCount then ()
            else (
              RealArray.update (specOut, 2 * k, RealArray.sub (specIn, 2 * k));
              RealArray.update (specOut, 2 * k + 1, RealArray.sub (specIn, 2 * k + 1));
              copyBins (k + 1)
            )
          val () = copyBins 0
          val () =
            if nMin mod 2 = 0 then
              let val nyqIdx = nMin div 2
              in
                if num < inLen then (
                  RealArray.update (specOut, 2 * nyqIdx, 2.0 * RealArray.sub (specOut, 2 * nyqIdx));
                  RealArray.update (specOut, 2 * nyqIdx + 1, 2.0 * RealArray.sub (specOut, 2 * nyqIdx + 1))
                ) else if inLen < num then (
                  RealArray.update (specOut, 2 * nyqIdx, 0.5 * RealArray.sub (specOut, 2 * nyqIdx));
                  RealArray.update (specOut, 2 * nyqIdx + 1, 0.5 * RealArray.sub (specOut, 2 * nyqIdx + 1))
                ) else ()
              end
            else ()
          val () =
            FftPlan.execIrfftInto (invPlan, invScratch) {norm = FftPlan.Backward}
              {src = RealArray.vector specOut, dst = outBuf}
          fun store i =
            if i >= num then ()
            else (
              RealArray.update (outArr, outBase + i * innerProd, RealArray.sub (outBuf, i) * outScale);
              store (i + 1)
            )
        in
          store 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun resampleC128 {num : int, axis : int, window : SpectralWindow.window_kind option, limits : FftError.limits}
                   (z : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Spectral.resampleC128"
      val () =
        if num <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "num must be positive, got " ^ Int.toString num)
        else ()
      val rk = Tensor.rank z
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape z
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if inLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input length along axis must be positive, got " ^ Int.toString inLen)
        else ()
      val outShp = replaceAt (shp, ax, num)
      val outElems = checkOutElemsLim (ctx, limits, outShp, 2)
      val _ = checkBufRealsLim (ctx, limits, IntInf.fromInt (Int.max (inLen, num)), 2)

      val fwdPlan = FftPlan.planC128WithLimits limits inLen
      val fwdScratch = FftPlan.allocScratch fwdPlan
      val invPlan = FftPlan.planC128WithLimits limits num
      val invScratch = FftPlan.allocScratch invPlan
      val nMin = Int.min (num, inLen)
      val nyqCount = nMin div 2 + 1
      val negCount = nMin - nyqCount
      val winOpt = Option.map (fn wk => buildShiftedWindow (limits, wk, inLen)) window

      val zVec = Tensor.toComplex128RealVector z
      val specIn = RealArray.array (2 * inLen, 0.0)
      val specOut = RealArray.array (2 * num, 0.0)
      val outArr = RealArray.array (2 * outElems, 0.0)
      val outScale = Real.fromInt num / Real.fromInt inLen
      val inSpan = inLen * innerProd
      val outSpan = num * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outBase = oIdx * outSpan + kIdx
          fun load i =
            if i >= inLen then ()
            else
              let val src = 2 * (inBase + i * innerProd)
              in
                RealArray.update (specIn, 2 * i, RealVector.sub (zVec, src));
                RealArray.update (specIn, 2 * i + 1, RealVector.sub (zVec, src + 1));
                load (i + 1)
              end
          val () = load 0
          val () = FftPlan.execC128InPlace (fwdPlan, fwdScratch) {forward = true, norm = FftPlan.Backward} specIn
          val () =
            case winOpt of
              NONE => ()
            | SOME wv =>
                let
                  fun mw k =
                    if k >= inLen then ()
                    else
                      let val w = RealVector.sub (wv, k)
                      in
                        RealArray.update (specIn, 2 * k, RealArray.sub (specIn, 2 * k) * w);
                        RealArray.update (specIn, 2 * k + 1, RealArray.sub (specIn, 2 * k + 1) * w);
                        mw (k + 1)
                      end
                in
                  mw 0
                end
          val () = zeroTail (specOut, 0, 2 * num)
          fun copyPos k =
            if k >= nyqCount then ()
            else (
              RealArray.update (specOut, 2 * k, RealArray.sub (specIn, 2 * k));
              RealArray.update (specOut, 2 * k + 1, RealArray.sub (specIn, 2 * k + 1));
              copyPos (k + 1)
            )
          fun copyNeg k =
            if k >= negCount then ()
            else
              let
                val sIdx = inLen - negCount + k
                val dIdx = num - negCount + k
              in
                RealArray.update (specOut, 2 * dIdx, RealArray.sub (specIn, 2 * sIdx));
                RealArray.update (specOut, 2 * dIdx + 1, RealArray.sub (specIn, 2 * sIdx + 1));
                copyNeg (k + 1)
              end
          val () = copyPos 0
          val () = if nMin > 2 then copyNeg 0 else ()
          val () =
            if nMin mod 2 = 0 then
              let val halfN = nMin div 2
              in
                if num < inLen then
                  let val srcNeg = inLen - halfN
                  in
                    RealArray.update (specOut, 2 * halfN,
                      RealArray.sub (specOut, 2 * halfN) + RealArray.sub (specIn, 2 * srcNeg));
                    RealArray.update (specOut, 2 * halfN + 1,
                      RealArray.sub (specOut, 2 * halfN + 1) + RealArray.sub (specIn, 2 * srcNeg + 1))
                  end
                else if inLen < num then
                  let
                    val hr = 0.5 * RealArray.sub (specOut, 2 * halfN)
                    val hi = 0.5 * RealArray.sub (specOut, 2 * halfN + 1)
                    val dstNeg = num - halfN
                  in
                    RealArray.update (specOut, 2 * halfN, hr);
                    RealArray.update (specOut, 2 * halfN + 1, hi);
                    RealArray.update (specOut, 2 * dstNeg, hr);
                    RealArray.update (specOut, 2 * dstNeg + 1, hi)
                  end
                else ()
              end
            else ()
          val () = FftPlan.execC128InPlace (invPlan, invScratch) {forward = false, norm = FftPlan.Backward} specOut
          fun store i =
            if i >= num then ()
            else
              let val dst = 2 * (outBase + i * innerProd)
              in
                RealArray.update (outArr, dst, RealArray.sub (specOut, 2 * i) * outScale);
                RealArray.update (outArr, dst + 1, RealArray.sub (specOut, 2 * i + 1) * outScale);
                store (i + 1)
              end
        in
          store 0
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromComplex128RealVector (outShp, RealArray.vector outArr)
    end

  (* ---- Spectral Descriptors ---- *)

  fun validateFreqsForSpec (ctx : string, freqs : Tensor.f64, axLen : int) : RealVector.vector =
    let
      val () =
        if Tensor.rank freqs <> 1 then
          FftError.fail (FftError.InvalidShape, ctx, "freqs must be a 1-D tensor")
        else if Tensor.size freqs <> axLen then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "freqs length (" ^ Int.toString (Tensor.size freqs)
            ^ ") must match spectrum axis length (" ^ Int.toString axLen ^ ")")
        else ()
      val fv = Tensor.toRealVector freqs
      val () = checkFiniteVec (ctx, "freqs", fv)
    in
      fv
    end

  fun spectralCentroid {freqs : Tensor.f64, axis : int} (s : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.spectralCentroid"
      val rk = Tensor.rank s
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape s
      val (outerProd, axLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if axLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "spectrum axis length must be positive")
        else ()
      val fVec = validateFreqsForSpec (ctx, freqs, axLen)
      val sVec = Tensor.toRealVector s
      val () = checkFiniteVec (ctx, "spectrum", sVec)
      val outShp = removeAt (shp, ax)
      val outElems = outerProd * innerProd
      val outArr = RealArray.array (outElems, 0.0)
      val inSpan = axLen * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outIdx = oIdx * innerProd + kIdx
          fun sumLoop (i, num, den) =
            if i >= axLen then (num, den)
            else
              let val w = RealVector.sub (sVec, inBase + i * innerProd)
              in sumLoop (i + 1, num + RealVector.sub (fVec, i) * w, den + w) end
          val (num, den) = sumLoop (0, 0.0, 0.0)
          val c = if Real.abs den <= 1.0e~300 then 0.0 else num / den
        in
          RealArray.update (outArr, outIdx, c)
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun spectralBandwidth {freqs : Tensor.f64, centroid : Tensor.f64 option, p : real, axis : int}
                        (s : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.spectralBandwidth"
      val () = checkFinitePosReal (ctx, "p", p)
      val rk = Tensor.rank s
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape s
      val (outerProd, axLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if axLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "spectrum axis length must be positive")
        else ()
      val fVec = validateFreqsForSpec (ctx, freqs, axLen)
      val sVec = Tensor.toRealVector s
      val () = checkFiniteVec (ctx, "spectrum", sVec)
      val outShp = removeAt (shp, ax)
      val cTensor =
        case centroid of
          NONE => spectralCentroid {freqs = freqs, axis = ax} s
        | SOME cT =>
            if Tensor.shape cT <> outShp then
              FftError.fail (FftError.ShapeMismatch, ctx, "centroid shape does not match reduced spectrum shape")
            else
              let val cv = Tensor.toRealVector cT
                  val () = checkFiniteVec (ctx, "centroid", cv)
              in cT end
      val cVec = Tensor.toRealVector cTensor
      val outElems = outerProd * innerProd
      val outArr = RealArray.array (outElems, 0.0)
      val inSpan = axLen * innerProd
      val invP = 1.0 / p

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outIdx = oIdx * innerProd + kIdx
          val ctr = RealVector.sub (cVec, outIdx)
          fun sumLoop (i, num, den) =
            if i >= axLen then (num, den)
            else
              let
                val w = RealVector.sub (sVec, inBase + i * innerProd)
                val diff = Real.abs (RealVector.sub (fVec, i) - ctr)
                val term = if Real.== (p, 2.0) then diff * diff else Math.pow (diff, p)
              in
                sumLoop (i + 1, num + w * term, den + w)
              end
          val (num, den) = sumLoop (0, 0.0, 0.0)
          val bw =
            if Real.abs den <= 1.0e~300 then 0.0
            else
              let val r = Real.max (0.0, num / den)
              in if Real.== (p, 2.0) then Math.sqrt r else Math.pow (r, invP) end
        in
          RealArray.update (outArr, outIdx, bw)
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun spectralRolloff {freqs : Tensor.f64, rollPercent : real, axis : int} (s : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.spectralRolloff"
      val () = checkFiniteReal (ctx, "rollPercent", rollPercent)
      val () =
        if rollPercent <= 0.0 orelse rollPercent > 1.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "rollPercent must be in (0, 1], got " ^ Real.toString rollPercent)
        else ()
      val rk = Tensor.rank s
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape s
      val (outerProd, axLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if axLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "spectrum axis length must be positive")
        else ()
      val fVec = validateFreqsForSpec (ctx, freqs, axLen)
      val sVec = Tensor.toRealVector s
      val () = checkFiniteVec (ctx, "spectrum", sVec)
      val outShp = removeAt (shp, ax)
      val outElems = outerProd * innerProd
      val outArr = RealArray.array (outElems, 0.0)
      val inSpan = axLen * innerProd

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outIdx = oIdx * innerProd + kIdx
          val total = neumaierSum (axLen, fn i => RealVector.sub (sVec, inBase + i * innerProd))
          val rf =
            if total <= 0.0 then 0.0
            else
              let
                val thresh = rollPercent * total
                fun findIdx (i, acc) =
                  if i >= axLen - 1 then RealVector.sub (fVec, axLen - 1)
                  else
                    let val acc' = acc + RealVector.sub (sVec, inBase + i * innerProd)
                    in if acc' >= thresh then RealVector.sub (fVec, i) else findIdx (i + 1, acc') end
              in
                findIdx (0, 0.0)
              end
        in
          RealArray.update (outArr, outIdx, rf)
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun spectralFlatness {amin : real, power : real, axis : int} (s : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.spectralFlatness"
      val () = checkFinitePosReal (ctx, "amin", amin)
      val () = checkFinitePosReal (ctx, "power", power)
      val rk = Tensor.rank s
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape s
      val (outerProd, axLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if axLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "spectrum axis length must be positive")
        else ()
      val sVec = Tensor.toRealVector s
      val () = checkFiniteVec (ctx, "spectrum", sVec)
      val outShp = removeAt (shp, ax)
      val outElems = outerProd * innerProd
      val outArr = RealArray.array (outElems, 0.0)
      val inSpan = axLen * innerProd
      val invN = 1.0 / Real.fromInt axLen

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outIdx = oIdx * innerProd + kIdx
          fun loop (i, logSum, linSum) =
            if i >= axLen then (logSum, linSum)
            else
              let
                val v0 = RealVector.sub (sVec, inBase + i * innerProd)
                val v = if Real.== (power, 1.0) then v0 else Math.pow (Real.max (0.0, v0), power)
                val vf = Real.max (amin, v)
              in
                loop (i + 1, logSum + Math.ln vf, linSum + vf)
              end
          val (logSum, linSum) = loop (0, 0.0, 0.0)
          val gmean = Math.exp (logSum * invN)
          val amean = Real.max (amin, linSum * invN)
        in
          RealArray.update (outArr, outIdx, gmean / amean)
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun spectralEntropy {base : real option, normalize : bool, amin : real, axis : int}
                      (s : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Spectral.spectralEntropy"
      val () = checkFinitePosReal (ctx, "amin", amin)
      val logBase =
        case base of
          NONE => 1.0
        | SOME b =>
            let val () = checkFinitePosReal (ctx, "base", b)
            in
              if Real.== (b, 1.0) then
                FftError.fail (FftError.InvalidArgument, ctx, "entropy logarithm base must not be 1.0")
              else Math.ln b
            end
      val rk = Tensor.rank s
      val ax = normalizeAxis (ctx, rk, axis)
      val shp = Tensor.shape s
      val (outerProd, axLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if axLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "spectrum axis length must be positive")
        else ()
      val sVec = Tensor.toRealVector s
      val () = checkFiniteVec (ctx, "spectrum", sVec)
      val outShp = removeAt (shp, ax)
      val outElems = outerProd * innerProd
      val outArr = RealArray.array (outElems, 0.0)
      val inSpan = axLen * innerProd
      val maxH = if axLen > 1 then Math.ln (Real.fromInt axLen) / logBase else 1.0

      fun runFiber (oIdx, kIdx) =
        let
          val inBase = oIdx * inSpan + kIdx
          val outIdx = oIdx * innerProd + kIdx
          val total = neumaierSum (axLen, fn i => Real.max (0.0, RealVector.sub (sVec, inBase + i * innerProd)))
          val hVal =
            if total <= amin then 0.0
            else
              let
                fun sumH (i, acc) =
                  if i >= axLen then acc
                  else
                    let
                      val p = Real.max (0.0, RealVector.sub (sVec, inBase + i * innerProd)) / total
                    in
                      if p <= 0.0 then sumH (i + 1, acc)
                      else sumH (i + 1, acc - p * (Math.ln p / logBase))
                    end
                val h = sumH (0, 0.0)
              in
                if normalize andalso axLen > 1 then h / maxH else h
              end
        in
          RealArray.update (outArr, outIdx, hVal)
        end

      fun lpOuter oIdx =
        if oIdx >= outerProd then ()
        else
          let
            fun lpInner kIdx =
              if kIdx >= innerProd then ()
              else (runFiber (oIdx, kIdx); lpInner (kIdx + 1))
          in
            lpInner 0;
            lpOuter (oIdx + 1)
          end
      val () = lpOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end
end
