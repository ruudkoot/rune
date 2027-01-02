(* Short-Time Fourier Transform (`stft`, `istft`, `spectrogram`), O(1)-memory
   streaming `StftStream` analyzer and synthesizer, Fast Griffin-Lim phase
   reconstruction (`griffinLim`), Auger-Flandrin reassigned and synchrosqueezed
   STFT (`reassignedStft`, `synchrosqueezedStft`), Constant-Q / Variable-Q
   Transforms (`cqt`, `icqt`, `vqt`), and Mel filterbanks / MFCC / Savitzky-Golay
   delta features (`hzToMel`, `melToHz`, `melFilterbank`, `melSpectrogram`,
   `mfcc`, `delta`).

   Implements: STFT *)
structure Stft :> STFT =
struct
  datatype pad_mode =
      Reflect
    | Zero
    | Constant of real
    | Edge

  datatype spec_mode =
      Power
    | Magnitude
    | Db of {refVal : real, amin : real, topDb : real option}

  datatype mel_scale =
      Slaney
    | Htk

  datatype mel_norm =
      MelNormNone
    | MelNormSlaney

  type stft_opts = {
    nFft : int,
    hopLength : int,
    winLength : int option,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    center : bool,
    padMode : pad_mode,
    onesided : bool,
    limits : FftError.limits
  }

  type istft_opts = {
    nFft : int,
    hopLength : int,
    winLength : int option,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    center : bool,
    onesided : bool,
    length : int option,
    nolaTol : real,
    limits : FftError.limits
  }

  type spectrogram_opts = {
    stft : stft_opts,
    mode : spec_mode
  }

  type griffin_lim_opts = {
    stft : stft_opts,
    nIter : int,
    momentum : real,
    seed : Word64.word option,
    length : int option,
    nolaTol : real
  }

  type reassigned_opts = {
    stft : stft_opts,
    fs : real,
    magThresh : real
  }

  type cqt_opts = {
    fs : real,
    hopLength : int,
    fmin : real,
    nBins : int,
    binsPerOctave : int,
    filterScale : real,
    gamma : real,
    window : SpectralWindow.window_kind,
    norm : bool,
    limits : FftError.limits
  }

  type mel_filterbank_opts = {
    fs : real,
    nFft : int,
    nMels : int,
    fmin : real,
    fmax : real option,
    scale : mel_scale,
    norm : mel_norm
  }

  type mel_spectrogram_opts = {
    stft : stft_opts,
    fs : real,
    nMels : int,
    fmin : real,
    fmax : real option,
    scale : mel_scale,
    norm : mel_norm,
    power : real
  }

  type mfcc_opts = {
    mel : mel_spectrogram_opts,
    nMfcc : int,
    dctNorm : Dct.norm,
    lifter : real,
    topDb : real option,
    amin : real
  }

  type delta_opts = {
    width : int,
    order : int,
    axis : int
  }

  val defaultStftOpts : stft_opts = {
    nFft = 2048,
    hopLength = 512,
    winLength = NONE,
    window = SpectralWindow.Hann,
    windowSym = SpectralWindow.Periodic,
    center = true,
    padMode = Reflect,
    onesided = true,
    limits = FftError.defaultLimits
  }

  val defaultIstftOpts : istft_opts = {
    nFft = 2048,
    hopLength = 512,
    winLength = NONE,
    window = SpectralWindow.Hann,
    windowSym = SpectralWindow.Periodic,
    center = true,
    onesided = true,
    length = NONE,
    nolaTol = 1.0e~12,
    limits = FftError.defaultLimits
  }

  val defaultSpectrogramOpts : spectrogram_opts = {
    stft = defaultStftOpts,
    mode = Power
  }

  val defaultGriffinLimOpts : griffin_lim_opts = {
    stft = defaultStftOpts,
    nIter = 32,
    momentum = 0.99,
    seed = NONE,
    length = NONE,
    nolaTol = 1.0e~12
  }

  val defaultReassignedOpts : reassigned_opts = {
    stft = defaultStftOpts,
    fs = 1.0,
    magThresh = 1.0e~12
  }

  val defaultCqtOpts : cqt_opts = {
    fs = 22050.0,
    hopLength = 512,
    fmin = 32.70319566257483,
    nBins = 84,
    binsPerOctave = 12,
    filterScale = 1.0,
    gamma = 0.0,
    window = SpectralWindow.Hann,
    norm = true,
    limits = FftError.defaultLimits
  }

  val defaultMelFilterbankOpts : mel_filterbank_opts = {
    fs = 22050.0,
    nFft = 2048,
    nMels = 128,
    fmin = 0.0,
    fmax = NONE,
    scale = Slaney,
    norm = MelNormSlaney
  }

  val defaultMelSpectrogramOpts : mel_spectrogram_opts = {
    stft = defaultStftOpts,
    fs = 22050.0,
    nMels = 128,
    fmin = 0.0,
    fmax = NONE,
    scale = Slaney,
    norm = MelNormSlaney,
    power = 2.0
  }

  val defaultMfccOpts : mfcc_opts = {
    mel = defaultMelSpectrogramOpts,
    nMfcc = 20,
    dctNorm = Dct.Ortho,
    lifter = 0.0,
    topDb = SOME 80.0,
    amin = 1.0e~10
  }

  val defaultDeltaOpts : delta_opts = {
    width = 9,
    order = 1,
    axis = ~1
  }

  val twoPi : real = 2.0 * Math.pi
  val ln10 : real = Math.ln 10.0

  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen
  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen

  (* ---- Validation, Limits & Low-Level Array Helpers ---- *)

  fun checkFiniteReal (ctx : string, label : string, x : real) : unit =
    if Real.isFinite x then ()
    else FftError.fail (FftError.NonFiniteInput, ctx, label ^ " must be finite")

  fun checkFiniteVec (ctx : string, label : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun lp i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then lp (i + 1)
        else FftError.fail (FftError.NonFiniteInput, ctx,
          label ^ " contains non-finite value at flat index " ^ Int.toString i)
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

  fun checkSegmentsLim (ctx : string, lim : FftError.limits, nFramesInf : IntInf.int) : int =
    if IntInf.> (nFramesInf, IntInf.fromInt (#maxSegments lim)) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "segment count " ^ IntInf.toString nFramesInf ^ " exceeds maxSegments ("
        ^ Int.toString (#maxSegments lim) ^ ")")
    else if IntInf.> (nFramesInf, maxIntInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "segment count " ^ IntInf.toString nFramesInf ^ " exceeds machine int range")
    else IntInf.toInt nFramesInf

  fun checkCountAndRealsLim (ctx : string, lim : FftError.limits, countInf : IntInf.int, realsPerElem : int) : int =
    let
      val () =
        if IntInf.> (countInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString countInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else if IntInf.> (countInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString countInf ^ " exceeds machine int range")
        else ()
      val realsInf = IntInf.* (IntInf.fromInt realsPerElem, countInf)
      val () =
        if IntInf.> (realsInf, maxRealArrInf) orelse IntInf.> (realsInf, maxRealVecInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "buffer size " ^ IntInf.toString realsInf ^ " exceeds RealArray/RealVector maxLen")
        else if IntInf.> (realsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "buffer size " ^ IntInf.toString realsInf ^ " exceeds machine int range")
        else ()
    in
      IntInf.toInt countInf
    end

  fun checkOutElemsLim (ctx : string, lim : FftError.limits, shp : int list, realsPerElem : int) : int =
    let
      val () = checkRankLim (ctx, lim, List.length shp)
      val elemsInf = prodShapeInf shp
    in
      checkCountAndRealsLim (ctx, lim, elemsInf, realsPerElem)
    end

  fun zeroReals (arr : RealArray.array, start : int, len : int) : unit =
    let
      val stop = start + len
      fun lp i = if i >= stop then () else (RealArray.update (arr, i, 0.0); lp (i + 1))
    in
      lp start
    end

  fun copyArrToArr (src : RealArray.array, srcOff : int,
                    dst : RealArray.array, dstOff : int, len : int) : unit =
    let
      fun lp i =
        if i >= len then ()
        else (RealArray.update (dst, dstOff + i, RealArray.sub (src, srcOff + i)); lp (i + 1))
    in
      lp 0
    end

  fun buildCenteredWindow (ctx : string,
                           limits : FftError.limits,
                           nFft : int,
                           hopLength : int,
                           winLengthOpt : int option,
                           kind : SpectralWindow.window_kind,
                           sym : SpectralWindow.symmetry,
                           requireHopLeNfft : bool) : RealVector.vector * Tensor.f64 =
    let
      val () =
        if nFft <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "nFft must be positive, got " ^ Int.toString nFft)
        else if hopLength <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "hopLength must be positive, got " ^ Int.toString hopLength)
        else if requireHopLeNfft andalso hopLength > nFft then
          FftError.fail (FftError.InvalidArgument, ctx,
            "hopLength (" ^ Int.toString hopLength ^ ") must be <= nFft (" ^ Int.toString nFft ^ ") for synthesis")
        else ()
      val winLen = case winLengthOpt of SOME w => w | NONE => nFft
      val () =
        if winLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "winLength must be positive, got " ^ Int.toString winLen)
        else if winLen > nFft then
          FftError.fail (FftError.InvalidArgument, ctx,
            "winLength (" ^ Int.toString winLen ^ ") must be <= nFft (" ^ Int.toString nFft ^ ")")
        else ()
      val wSmallT = SpectralWindow.windowWithLimits limits (kind, winLen, sym)
    in
      if winLen = nFft then
        (Tensor.toRealVector wSmallT, wSmallT)
      else
        let
          val wSmall = Tensor.toRealVector wSmallT
          val left = (nFft - winLen) div 2
          val arr = RealArray.array (nFft, 0.0)
          fun fill i =
            if i >= winLen then ()
            else (RealArray.update (arr, left + i, RealVector.sub (wSmall, i)); fill (i + 1))
          val () = fill 0
          val vec = RealArray.vector arr
        in
          (vec, Tensor.fromRealVector ([nFft], vec))
        end
    end

  fun validatePadMode (ctx : string, pm : pad_mode) : unit =
    case pm of
      Constant c => checkFiniteReal (ctx, "padMode constant", c)
    | _ => ()

  fun reflectIdx (i : int, n : int) : int =
    if n <= 1 then 0
    else
      let
        val period = 2 * (n - 1)
        val r0 = i mod period
        val r = if r0 < 0 then r0 + period else r0
      in
        if r < n then r else period - r
      end

  fun paddedSample (xVec : RealVector.vector, xBase : int, n : int, idx : int, pm : pad_mode) : real =
    if idx >= 0 andalso idx < n then
      RealVector.sub (xVec, xBase + idx)
    else
      case pm of
        Zero => 0.0
      | Constant c => c
      | Edge =>
          if idx < 0 then RealVector.sub (xVec, xBase)
          else RealVector.sub (xVec, xBase + n - 1)
      | Reflect =>
          RealVector.sub (xVec, xBase + reflectIdx (idx, n))

  datatype fft_engine =
      RfftEngine of FftPlan.rfft_plan * FftPlan.c128_scratch
    | C128Engine of FftPlan.c128_plan * FftPlan.c128_scratch

  fun makeEngine (limits : FftError.limits, nFft : int, onesided : bool) : fft_engine =
    if onesided then
      let val p = FftPlan.planRfftWithLimits limits nFft
      in RfftEngine (p, FftPlan.allocRfftScratch p) end
    else
      let val p = FftPlan.planC128WithLimits limits nFft
      in C128Engine (p, FftPlan.allocScratch p) end

  (* One frame by the backend that is registered where the frame is made
     (FftBackend), as the transforms of Fft are, or by the plan: of real
     samples in timeBuf its spectrum in specBuf, and back. *)
  fun runForwardFrame (eng : fft_engine, nFft : int, timeBuf : RealArray.array, specBuf : RealArray.array) : unit =
    let
      val b = FftBackend.currentBackend ()
      fun hook h = if nFft >= #minSize b then h b else NONE
    in
      case eng of
        RfftEngine (pl, sc) =>
          (case hook #rfftF64 of
             SOME cb => cb {n = nFft, src = RealArray.vector timeBuf, srcOff = 0, dst = specBuf, dstOff = 0}
           | NONE =>
               FftPlan.execRfftInto (pl, sc) {norm = FftPlan.Unnormalized}
                 {src = RealArray.vector timeBuf, dst = specBuf})
      | C128Engine (pl, sc) =>
          (case hook #fftC128 of
             SOME cb =>
               cb {n = nFft, dir = FftBackend.Forward, src = RealArray.vector timeBuf, srcOff = 0, dst = specBuf, dstOff = 0}
           | NONE => (
               copyArrToArr (timeBuf, 0, specBuf, 0, 2 * nFft);
               FftPlan.execC128InPlace (pl, sc) {forward = true, norm = FftPlan.Unnormalized} specBuf
             ))
    end

  fun runInverseFrame (eng : fft_engine, nFft : int, specBuf : RealArray.array, timeBuf : RealArray.array) : unit =
    let
      val b = FftBackend.currentBackend ()
      fun hook h = if nFft >= #minSize b then h b else NONE
      (* a backend's inverse is not divided by the length *)
      val scale = 1.0 / Real.fromInt nFft
    in
      case eng of
        RfftEngine (pl, sc) =>
          (case hook #irfftF64 of
             SOME cb => (
               cb {n = nFft, src = RealArray.vector specBuf, srcOff = 0, dst = timeBuf, dstOff = 0};
               RealArray.modify (fn x => x * scale) timeBuf
             )
           | NONE =>
               FftPlan.execIrfftInto (pl, sc) {norm = FftPlan.Backward}
                 {src = RealArray.vector specBuf, dst = timeBuf})
      | C128Engine (pl, sc) =>
          let
            fun realParts (by : real) =
              let
                fun lp i =
                  if i >= nFft then ()
                  else (RealArray.update (timeBuf, i, by * RealArray.sub (specBuf, 2 * i)); lp (i + 1))
              in
                lp 0
              end
          in
            case hook #fftC128 of
              SOME cb => (
                cb {n = nFft, dir = FftBackend.Inverse, src = RealArray.vector specBuf, srcOff = 0, dst = specBuf, dstOff = 0};
                realParts scale
              )
            | NONE => (
                FftPlan.execC128InPlace (pl, sc) {forward = false, norm = FftPlan.Backward} specBuf;
                realParts 1.0
              )
          end
    end

  fun splitBatchShape (shp : int list, dropLast : int) : int list * int =
    let
      val rk = List.length shp
      val bRk = rk - dropLast
      val bDims = List.take (shp, bRk)
      val bCount = List.foldl (op *) 1 bDims
    in
      (bDims, bCount)
    end

  (* ---- Core STFT / ISTFT / Spectrogram ---- *)

  fun stftCore (ctx : string, opts : stft_opts, x : Tensor.f64, checkFinite : bool)
               : Tensor.c128 * int * int * int =
    let
      val nFft = #nFft opts
      val hop = #hopLength opts
      val onesided = #onesided opts
      val center = #center opts
      val pm = #padMode opts
      val lim = #limits opts
      val () = validatePadMode (ctx, pm)
      val (winVec, _) = buildCenteredWindow (ctx, lim, nFft, hop, #winLength opts,
                                             #window opts, #windowSym opts, false)
      val rk = Tensor.rank x
      val () =
        if rk < 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "stft requires tensor rank >= 1, got rank 0")
        else ()
      val shp = Tensor.shape x
      val sigLen = List.last shp
      val () =
        if sigLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal length along last axis must be positive, got " ^ Int.toString sigLen)
        else ()
      val xVec = Tensor.toRealVector x
      val () = if checkFinite then checkFiniteVec (ctx, "input", xVec) else ()
      val (batchDims, batchCount) = splitBatchShape (shp, 1)
      val leftPad = if center then nFft div 2 else 0
      val nFramesInf =
        if center then
          let
            val mLastInf =
              IntInf.div (IntInf.+ (IntInf.fromInt leftPad, IntInf.fromInt (sigLen - 1)),
                          IntInf.fromInt hop)
          in
            IntInf.+ (mLastInf, IntInf.fromInt 1)
          end
        else if sigLen >= nFft then
          IntInf.fromInt (1 + (sigLen - nFft) div hop)
        else IntInf.fromInt 0
      val numFrames = checkSegmentsLim (ctx, lim, nFramesInf)
      val nBins = if onesided then nFft div 2 + 1 else nFft
      val outShp = batchDims @ [nBins, numFrames]
      val _ = checkOutElemsLim (ctx, lim, outShp, 2)
      val eng = makeEngine (lim, nFft, onesided)
      val timeBuf = RealArray.array (if onesided then nFft else 2 * nFft, 0.0)
      val specBuf = RealArray.array (2 * nBins, 0.0)
      val outArr = RealArray.array (2 * batchCount * nBins * numFrames, 0.0)
      val frameStride = numFrames

      fun runBatch b =
        if b >= batchCount then ()
        else
          let
            val xBase = b * sigLen
            val outBase = b * nBins * numFrames
            fun runFrame m =
              if m >= numFrames then ()
              else
                let
                  val pStart = m * hop - leftPad
                  val () =
                    if onesided then
                      let
                        fun fill k =
                          if k >= nFft then ()
                          else
                            let val s = paddedSample (xVec, xBase, sigLen, pStart + k, pm)
                            in
                              RealArray.update (timeBuf, k, s * RealVector.sub (winVec, k));
                              fill (k + 1)
                            end
                      in fill 0 end
                    else
                      let
                        fun fill k =
                          if k >= nFft then ()
                          else
                            let val s = paddedSample (xVec, xBase, sigLen, pStart + k, pm)
                            in
                              RealArray.update (timeBuf, 2 * k, s * RealVector.sub (winVec, k));
                              RealArray.update (timeBuf, 2 * k + 1, 0.0);
                              fill (k + 1)
                            end
                      in fill 0 end
                  val () = runForwardFrame (eng, nFft, timeBuf, specBuf)
                  fun store k =
                    if k >= nBins then ()
                    else
                      let
                        val dst = 2 * (outBase + k * frameStride + m)
                      in
                        RealArray.update (outArr, dst, RealArray.sub (specBuf, 2 * k));
                        RealArray.update (outArr, dst + 1, RealArray.sub (specBuf, 2 * k + 1));
                        store (k + 1)
                      end
                in
                  store 0;
                  runFrame (m + 1)
                end
          in
            runFrame 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      (Tensor.fromComplex128RealVector (outShp, RealArray.vector outArr), nBins, numFrames, leftPad)
    end

  fun stft (opts : stft_opts) (x : Tensor.f64) : Tensor.c128 =
    #1 (stftCore ("Stft.stft", opts, x, false))

  fun istftCore (ctx : string, opts : istft_opts, z : Tensor.c128, checkFinite : bool) : Tensor.f64 =
    let
      val nFft = #nFft opts
      val hop = #hopLength opts
      val onesided = #onesided opts
      val center = #center opts
      val nolaTol = #nolaTol opts
      val lim = #limits opts
      val () = checkFiniteReal (ctx, "nolaTol", nolaTol)
      val () =
        if nolaTol < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "nolaTol must be non-negative")
        else ()
      val (winVec, winTensor) = buildCenteredWindow (ctx, lim, nFft, hop, #winLength opts,
                                                     #window opts, #windowSym opts, true)
      val () =
        if SpectralWindow.checkNola {window = winTensor, nperseg = nFft,
                                     noverlap = nFft - hop, tol = nolaTol}
        then ()
        else FftError.fail (FftError.InvalidArgument, ctx,
               "window does not satisfy NOLA condition for hopLength " ^ Int.toString hop)
      val rk = Tensor.rank z
      val () =
        if rk < 2 then
          FftError.fail (FftError.InvalidShape, ctx,
            "istft requires tensor rank >= 2 ([..., nBins, numFrames]), got rank " ^ Int.toString rk)
        else ()
      val shp = Tensor.shape z
      val (batchDims, batchCount) = splitBatchShape (shp, 2)
      val expBins = if onesided then nFft div 2 + 1 else nFft
      val inBins = List.nth (shp, rk - 2)
      val numFrames = List.nth (shp, rk - 1)
      val () =
        if inBins <> expBins then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "expected " ^ Int.toString expBins ^ " frequency bins, got " ^ Int.toString inBins)
        else if numFrames <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "numFrames must be positive, got " ^ Int.toString numFrames)
        else ()
      val _ = checkSegmentsLim (ctx, lim, IntInf.fromInt numFrames)
      val expLenInf =
        IntInf.+ (IntInf.fromInt nFft,
                  IntInf.* (IntInf.fromInt (numFrames - 1), IntInf.fromInt hop))
      val expectedLen = checkCountAndRealsLim (ctx, lim, expLenInf, 1)
      val leftPad = if center then nFft div 2 else 0
      val outLen =
        case #length opts of
          SOME l =>
            if l <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "output length must be positive, got " ^ Int.toString l)
            else l
        | NONE =>
            if center then
              let val d = expectedLen - 2 * leftPad
              in if d > 0 then d else 1 end
            else expectedLen
      val outShp = batchDims @ [outLen]
      val _ = checkOutElemsLim (ctx, lim, outShp, 1)

      val zVec = Tensor.toComplex128RealVector z
      val () = if checkFinite then checkFiniteVec (ctx, "spectrum", zVec) else ()

      val denom = RealArray.array (expectedLen, 0.0)
      fun fillDenom m =
        if m >= numFrames then ()
        else
          let
            val base = m * hop
            fun lp k =
              if k >= nFft then ()
              else
                let val w = RealVector.sub (winVec, k)
                in
                  RealArray.update (denom, base + k, RealArray.sub (denom, base + k) + w * w);
                  lp (k + 1)
                end
          in
            lp 0;
            fillDenom (m + 1)
          end
      val () = fillDenom 0

      val eng = makeEngine (lim, nFft, onesided)
      val specBuf = RealArray.array (2 * expBins, 0.0)
      val timeBuf = RealArray.array (nFft, 0.0)
      val olaBuf = RealArray.array (expectedLen, 0.0)
      val outArr = RealArray.array (batchCount * outLen, 0.0)

      fun runBatch b =
        if b >= batchCount then ()
        else
          let
            val zBase = b * expBins * numFrames
            val outBase = b * outLen
            val () = zeroReals (olaBuf, 0, expectedLen)
            fun runFrame m =
              if m >= numFrames then ()
              else
                let
                  fun load k =
                    if k >= expBins then ()
                    else
                      let val src = 2 * (zBase + k * numFrames + m)
                      in
                        RealArray.update (specBuf, 2 * k, RealVector.sub (zVec, src));
                        RealArray.update (specBuf, 2 * k + 1, RealVector.sub (zVec, src + 1));
                        load (k + 1)
                      end
                  val () = load 0
                  val () = runInverseFrame (eng, nFft, specBuf, timeBuf)
                  val olaBase = m * hop
                  fun accum k =
                    if k >= nFft then ()
                    else
                      let
                        val v = RealArray.sub (timeBuf, k) * RealVector.sub (winVec, k)
                      in
                        RealArray.update (olaBuf, olaBase + k,
                          RealArray.sub (olaBuf, olaBase + k) + v);
                        accum (k + 1)
                      end
                in
                  accum 0;
                  runFrame (m + 1)
                end
            val () = runFrame 0
            fun normSlice i =
              if i >= outLen then ()
              else
                let
                  val pos = leftPad + i
                  val v =
                    if pos >= 0 andalso pos < expectedLen then
                      let val d = RealArray.sub (denom, pos)
                      in if d > nolaTol then RealArray.sub (olaBuf, pos) / d else 0.0 end
                    else 0.0
                in
                  RealArray.update (outArr, outBase + i, v);
                  normSlice (i + 1)
                end
          in
            normSlice 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun istft (opts : istft_opts) (z : Tensor.c128) : Tensor.f64 =
    istftCore ("Stft.istft", opts, z, false)

  fun spectrogram (opts : spectrogram_opts) (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Stft.spectrogram"
      val () =
        case #mode opts of
          Db {refVal, amin, topDb} => (
            checkFiniteReal (ctx, "refVal", refVal);
            checkFiniteReal (ctx, "amin", amin);
            if refVal <= 0.0 then
              FftError.fail (FftError.InvalidArgument, ctx, "refVal must be positive")
            else if amin <= 0.0 then
              FftError.fail (FftError.InvalidArgument, ctx, "amin must be positive")
            else ();
            case topDb of
              SOME td => (
                checkFiniteReal (ctx, "topDb", td);
                if td < 0.0 then
                  FftError.fail (FftError.InvalidArgument, ctx, "topDb must be non-negative")
                else ()
              )
            | NONE => ()
          )
        | _ => ()
      val spec = stftCore (ctx, #stft opts, x, false)
      val z = #1 spec
      val shp = Tensor.shape z
      val n = Tensor.size z
      val zVec = Tensor.toComplex128RealVector z
      val outArr = RealArray.array (n, 0.0)
    in
      case #mode opts of
        Power =>
          let
            fun lp i =
              if i >= n then ()
              else
                let
                  val re = RealVector.sub (zVec, 2 * i)
                  val im = RealVector.sub (zVec, 2 * i + 1)
                in
                  RealArray.update (outArr, i, re * re + im * im);
                  lp (i + 1)
                end
          in
            lp 0;
            Tensor.fromRealVector (shp, RealArray.vector outArr)
          end
      | Magnitude =>
          let
            fun lp i =
              if i >= n then ()
              else
                let
                  val re = RealVector.sub (zVec, 2 * i)
                  val im = RealVector.sub (zVec, 2 * i + 1)
                in
                  RealArray.update (outArr, i, Special.hypot (re, im));
                  lp (i + 1)
                end
          in
            lp 0;
            Tensor.fromRealVector (shp, RealArray.vector outArr)
          end
      | Db {refVal, amin, topDb} =>
          let
            val tenOverLn10 = 10.0 / ln10
            val maxDbRef = ref Real.negInf
            fun lp i =
              if i >= n then ()
              else
                let
                  val re = RealVector.sub (zVec, 2 * i)
                  val im = RealVector.sub (zVec, 2 * i + 1)
                  val p = (re * re + im * im) / refVal
                  val clamped = if p < amin then amin else p
                  val db = tenOverLn10 * Math.ln clamped
                in
                  RealArray.update (outArr, i, db);
                  if db > !maxDbRef then maxDbRef := db else ();
                  lp (i + 1)
                end
            val () = lp 0
            val () =
              case topDb of
                NONE => ()
              | SOME td =>
                  if Real.isFinite (!maxDbRef) then
                    let
                      val floorDb = !maxDbRef - td
                      fun clamp i =
                        if i >= n then ()
                        else (
                          if RealArray.sub (outArr, i) < floorDb then
                            RealArray.update (outArr, i, floorDb)
                          else ();
                          clamp (i + 1)
                        )
                    in clamp 0 end
                  else ()
          in
            Tensor.fromRealVector (shp, RealArray.vector outArr)
          end
    end

  (* ---- O(1)-Memory Streaming STFT Analyzer & Synthesizer ---- *)

  structure StftStream =
  struct
    datatype analyzer = Analyzer of {
      opts : stft_opts,
      nFft : int,
      hop : int,
      nBins : int,
      leftPad : int,
      ringCap : int,
      winVec : RealVector.vector,
      eng : fft_engine,
      ring : RealArray.array,
      timeBuf : RealArray.array,
      specBuf : RealArray.array,
      validEnd : IntInf.int ref,
      nextFrameStart : IntInf.int ref,
      totalIn : IntInf.int ref,
      initCount : int ref,
      leftPadPending : bool ref
    }

    datatype synthesizer = Synthesizer of {
      opts : istft_opts,
      nFft : int,
      hop : int,
      nBins : int,
      leftPad : int,
      rightDiscard : int,
      holdBack : int,
      olaCap : int,
      nolaTol : real,
      winVec : RealVector.vector,
      eng : fft_engine,
      olaRing : RealArray.array,
      denomRing : RealArray.array,
      specBuf : RealArray.array,
      timeBuf : RealArray.array,
      nextEmit : IntInf.int ref,
      nextClear : IntInf.int ref,
      framesSeen : IntInf.int ref
    }

    fun ringSlot (idx : IntInf.int, cap : int) : int =
      IntInf.toInt (IntInf.mod (idx, IntInf.fromInt cap))

    fun fillConstantPad (ring : RealArray.array, leftPad : int, pm : pad_mode) : unit =
      let
        val fillVal =
          case pm of
            Zero => 0.0
          | Constant c => c
          | _ => 0.0
        fun lp i =
          if i >= leftPad then ()
          else (RealArray.update (ring, i, fillVal); lp (i + 1))
      in
        lp 0
      end

    fun resetAnalyzer (Analyzer st) : unit =
      let
        val nFft = #nFft st
        val leftPad = #leftPad st
        val pm = #padMode (#opts st)
        val center = #center (#opts st)
        val needsInitWait =
          center andalso (case pm of Reflect => leftPad > 0 | Edge => leftPad > 0 | _ => false)
      in
        zeroReals (#ring st, 0, #ringCap st);
        zeroReals (#timeBuf st, 0, RealArray.length (#timeBuf st));
        zeroReals (#specBuf st, 0, 2 * (#nBins st));
        if center andalso not needsInitWait then
          fillConstantPad (#ring st, leftPad, pm)
        else ();
        #validEnd st := IntInf.fromInt leftPad;
        #nextFrameStart st := IntInf.fromInt 0;
        #totalIn st := IntInf.fromInt 0;
        #initCount st := 0;
        #leftPadPending st := needsInitWait
      end

    fun initAnalyzer (opts : stft_opts) : analyzer =
      let
        val ctx = "Stft.StftStream.initAnalyzer"
        val nFft = #nFft opts
        val hop = #hopLength opts
        val onesided = #onesided opts
        val center = #center opts
        val pm = #padMode opts
        val lim = #limits opts
        val () = validatePadMode (ctx, pm)
        val (winVec, _) = buildCenteredWindow (ctx, lim, nFft, hop, #winLength opts,
                                               #window opts, #windowSym opts, false)
        val nBins = if onesided then nFft div 2 + 1 else nFft
        val leftPad = if center then nFft div 2 else 0
        val ringCapInf =
          IntInf.+ (IntInf.* (IntInf.fromInt 2, IntInf.fromInt nFft), IntInf.fromInt hop)
        val () =
          if IntInf.> (IntInf.* (IntInf.fromInt 8, ringCapInf), #maxPlanBytes lim) then
            FftError.fail (FftError.LimitExceeded, ctx,
              "streaming analyzer ring buffer exceeds maxPlanBytes")
          else ()
        val ringCap = checkCountAndRealsLim (ctx, lim, ringCapInf, 1)
        val eng = makeEngine (lim, nFft, onesided)
        val st = Analyzer {
          opts = opts,
          nFft = nFft,
          hop = hop,
          nBins = nBins,
          leftPad = leftPad,
          ringCap = ringCap,
          winVec = winVec,
          eng = eng,
          ring = RealArray.array (ringCap, 0.0),
          timeBuf = RealArray.array (if onesided then nFft else 2 * nFft, 0.0),
          specBuf = RealArray.array (2 * nBins, 0.0),
          validEnd = ref (IntInf.fromInt leftPad),
          nextFrameStart = ref (IntInf.fromInt 0),
          totalIn = ref (IntInf.fromInt 0),
          initCount = ref 0,
          leftPadPending = ref false
        }
      in
        resetAnalyzer st;
        st
      end

    fun emitFrameFromRing (Analyzer st, outArr : RealArray.array, fIdx : int, numEmit : int) : unit =
      let
        val nFft = #nFft st
        val nBins = #nBins st
        val cap = #ringCap st
        val ring = #ring st
        val winVec = #winVec st
        val timeBuf = #timeBuf st
        val specBuf = #specBuf st
        val onesided = #onesided (#opts st)
        val startIdx = !(#nextFrameStart st)
        val () =
          if onesided then
            let
              fun fill k =
                if k >= nFft then ()
                else
                  let
                    val slot = ringSlot (IntInf.+ (startIdx, IntInf.fromInt k), cap)
                    val s = RealArray.sub (ring, slot)
                  in
                    RealArray.update (timeBuf, k, s * RealVector.sub (winVec, k));
                    fill (k + 1)
                  end
            in fill 0 end
          else
            let
              fun fill k =
                if k >= nFft then ()
                else
                  let
                    val slot = ringSlot (IntInf.+ (startIdx, IntInf.fromInt k), cap)
                    val s = RealArray.sub (ring, slot)
                  in
                    RealArray.update (timeBuf, 2 * k, s * RealVector.sub (winVec, k));
                    RealArray.update (timeBuf, 2 * k + 1, 0.0);
                    fill (k + 1)
                  end
            in fill 0 end
        val () = runForwardFrame (#eng st, nFft, timeBuf, specBuf)
        fun store k =
          if k >= nBins then ()
          else
            let val dst = 2 * (k * numEmit + fIdx)
            in
              RealArray.update (outArr, dst, RealArray.sub (specBuf, 2 * k));
              RealArray.update (outArr, dst + 1, RealArray.sub (specBuf, 2 * k + 1));
              store (k + 1)
            end
      in
        store 0;
        #nextFrameStart st := IntInf.+ (startIdx, IntInf.fromInt (#hop st))
      end

    fun completePendingLeftPad (Analyzer st) : unit =
      if not (!(#leftPadPending st)) then ()
      else
        let
          val leftPad = #leftPad st
          val n = !(#initCount st)
          val ring = #ring st
          val cap = #ringCap st
          val pm = #padMode (#opts st)
          fun fill i =
            if i >= leftPad then ()
            else
              let
                val rel = i - leftPad
                val srcIdx =
                  case pm of
                    Reflect => reflectIdx (rel, n)
                  | Edge => 0
                  | _ => 0
                val v =
                  if n > 0 then RealArray.sub (ring, (leftPad + srcIdx) mod cap)
                  else 0.0
              in
                RealArray.update (ring, i, v);
                fill (i + 1)
              end
        in
          fill 0;
          #validEnd st := IntInf.fromInt (leftPad + n);
          #leftPadPending st := false
        end

    fun pushAnalyze (an as Analyzer st) (chunk : Tensor.f64) : Tensor.c128 =
      let
        val ctx = "Stft.StftStream.pushAnalyze"
        val () =
          if Tensor.rank chunk <> 1 then
            FftError.fail (FftError.InvalidShape, ctx,
              "pushAnalyze requires a 1-D chunk, got rank " ^ Int.toString (Tensor.rank chunk))
          else ()
        val m = Tensor.size chunk
        val nBins = #nBins st
      in
        if m = 0 then Tensor.zeros TensorDtype.c128 [nBins, 0]
        else
          let
            val cVec = Tensor.toRealVector chunk
            val nFft = #nFft st
            val hop = #hop st
            val leftPad = #leftPad st
            val cap = #ringCap st
            val ring = #ring st
            val lim = #limits (#opts st)

            (* Handle pending Reflect/Edge left padding prefix if needed *)
            val inPos0 =
              if !(#leftPadPending st) then
                let
                  val needTotal =
                    case #padMode (#opts st) of
                      Reflect => leftPad + 1
                    | _ => 1
                  val have = !(#initCount st)
                  val take = Int.min (m, needTotal - have)
                  fun cp j =
                    if j >= take then ()
                    else
                      let val dst = (leftPad + have + j) mod cap
                      in
                        RealArray.update (ring, dst, RealVector.sub (cVec, j));
                        cp (j + 1)
                      end
                  val () = cp 0
                  val () = #initCount st := have + take
                  val () = #totalIn st := IntInf.+ (!(#totalIn st), IntInf.fromInt take)
                in
                  if have + take >= needTotal then completePendingLeftPad an else ();
                  take
                end
              else 0
            val rem = m - inPos0
          in
            if !(#leftPadPending st) orelse rem = 0 andalso IntInf.< (IntInf.- (!(#validEnd st), !(#nextFrameStart st)), IntInf.fromInt nFft) then
              Tensor.zeros TensorDtype.c128 [nBins, 0]
            else
              let
                val availAfterInf =
                  IntInf.+ (IntInf.- (!(#validEnd st), !(#nextFrameStart st)), IntInf.fromInt rem)
                val nFftInf = IntInf.fromInt nFft
                val numEmitInf =
                  if IntInf.>= (availAfterInf, nFftInf) then
                    IntInf.+ (IntInf.fromInt 1,
                              IntInf.div (IntInf.- (availAfterInf, nFftInf), IntInf.fromInt hop))
                  else IntInf.fromInt 0
                val numEmit = checkSegmentsLim (ctx, lim, numEmitInf)
                val _ = checkOutElemsLim (ctx, lim, [nBins, numEmit], 2)
                val outArr = RealArray.array (2 * nBins * numEmit, 0.0)
                val inPosRef = ref inPos0

                fun emitLoop f =
                  if f >= numEmit then ()
                  else
                    let
                      fun fillNeeded () =
                        let
                          val avail = IntInf.toInt (IntInf.- (!(#validEnd st), !(#nextFrameStart st)))
                          val need = nFft - avail
                        in
                          if need <= 0 then ()
                          else
                            let
                              val leftInChunk = m - !inPosRef
                              val take = Int.min (need, leftInChunk)
                              val vEnd0 = !(#validEnd st)
                              fun cp j =
                                if j >= take then ()
                                else
                                  let val slot = ringSlot (IntInf.+ (vEnd0, IntInf.fromInt j), cap)
                                  in
                                    RealArray.update (ring, slot, RealVector.sub (cVec, !inPosRef + j));
                                    cp (j + 1)
                                  end
                            in
                              cp 0;
                              inPosRef := !inPosRef + take;
                              #validEnd st := IntInf.+ (vEnd0, IntInf.fromInt take)
                            end
                        end
                      val () = fillNeeded ()
                    in
                      emitFrameFromRing (an, outArr, f, numEmit);
                      emitLoop (f + 1)
                    end
                val () = emitLoop 0

                (* Ingest any trailing chunk samples into ring *)
                val tailRem = m - !inPosRef
                val vEnd1 = !(#validEnd st)
                fun cpTail j =
                  if j >= tailRem then ()
                  else
                    let val slot = ringSlot (IntInf.+ (vEnd1, IntInf.fromInt j), cap)
                    in
                      RealArray.update (ring, slot, RealVector.sub (cVec, !inPosRef + j));
                      cpTail (j + 1)
                    end
                val () = cpTail 0
                val () = #validEnd st := IntInf.+ (vEnd1, IntInf.fromInt tailRem)
                val () = #totalIn st := IntInf.+ (!(#totalIn st), IntInf.fromInt rem)
              in
                Tensor.fromComplex128RealVector ([nBins, numEmit], RealArray.vector outArr)
              end
          end
      end

    fun flushAnalyze (an as Analyzer st) : Tensor.c128 =
      let
        val ctx = "Stft.StftStream.flushAnalyze"
        val nBins = #nBins st
        val totInf = !(#totalIn st)
      in
        if IntInf.<= (totInf, IntInf.fromInt 0) then (
          resetAnalyzer an;
          Tensor.zeros TensorDtype.c128 [nBins, 0]
        ) else
          let
            val () = completePendingLeftPad an
            val nFft = #nFft st
            val hop = #hop st
            val leftPad = #leftPad st
            val cap = #ringCap st
            val ring = #ring st
            val center = #center (#opts st)
            val pm = #padMode (#opts st)
            val lim = #limits (#opts st)
            val nextStart = !(#nextFrameStart st)
            val vEnd = !(#validEnd st)
          in
            if not center then
              let
                val availInf = IntInf.- (vEnd, nextStart)
                val nFftInf = IntInf.fromInt nFft
                val numEmitInf =
                  if IntInf.>= (availInf, nFftInf) then
                    IntInf.+ (IntInf.fromInt 1,
                              IntInf.div (IntInf.- (availInf, nFftInf), IntInf.fromInt hop))
                  else IntInf.fromInt 0
                val numEmit = checkSegmentsLim (ctx, lim, numEmitInf)
                val outArr = RealArray.array (2 * nBins * numEmit, 0.0)
                fun lp f =
                  if f >= numEmit then ()
                  else (emitFrameFromRing (an, outArr, f, numEmit); lp (f + 1))
              in
                lp 0;
                resetAnalyzer an;
                Tensor.fromComplex128RealVector ([nBins, numEmit], RealArray.vector outArr)
              end
            else
              let
                val leftPadInf = IntInf.fromInt leftPad
                val mLastInf =
                  IntInf.div (IntInf.+ (leftPadInf, IntInf.- (totInf, IntInf.fromInt 1)),
                              IntInf.fromInt hop)
                val nextMInf = IntInf.div (nextStart, IntInf.fromInt hop)
                val numEmitInf =
                  if IntInf.>= (mLastInf, nextMInf) then
                    IntInf.+ (IntInf.- (mLastInf, nextMInf), IntInf.fromInt 1)
                  else IntInf.fromInt 0
                val numEmit = checkSegmentsLim (ctx, lim, numEmitInf)
                val _ = checkOutElemsLim (ctx, lim, [nBins, numEmit], 2)
                val targetEnd = IntInf.+ (IntInf.* (mLastInf, IntInf.fromInt hop), IntInf.fromInt nFft)
                val padCount =
                  if IntInf.> (targetEnd, vEnd) then IntInf.toInt (IntInf.- (targetEnd, vEnd))
                  else 0

                (* Snapshot tail samples before writing right-pad into ring *)
                val tailSaveLen =
                  if IntInf.< (totInf, IntInf.fromInt nFft) then IntInf.toInt totInf else nFft
                val tailSave = RealArray.array (tailSaveLen, 0.0)
                val tailBaseAbs = IntInf.- (vEnd, IntInf.fromInt tailSaveLen)
                fun saveTail i =
                  if i >= tailSaveLen then ()
                  else
                    let val slot = ringSlot (IntInf.+ (tailBaseAbs, IntInf.fromInt i), cap)
                    in
                      RealArray.update (tailSave, i, RealArray.sub (ring, slot));
                      saveTail (i + 1)
                    end
                val () = saveTail 0

                fun padRight d =
                  if d >= padCount then ()
                  else
                    let
                      val dst = ringSlot (IntInf.+ (vEnd, IntInf.fromInt d), cap)
                      val v =
                        case pm of
                          Zero => 0.0
                        | Constant c => c
                        | Edge => RealArray.sub (tailSave, tailSaveLen - 1)
                        | Reflect =>
                            if tailSaveLen <= 1 then RealArray.sub (tailSave, 0)
                            else if IntInf.< (totInf, IntInf.fromInt nFft) then
                              RealArray.sub (tailSave, reflectIdx (tailSaveLen + d, tailSaveLen))
                            else
                              let
                                val back = (d + 1) mod (2 * (tailSaveLen - 1))
                                val idxFromEnd =
                                  if back <= tailSaveLen - 1 then tailSaveLen - 1 - back
                                  else tailSaveLen - 1 - (2 * (tailSaveLen - 1) - back)
                              in
                                RealArray.sub (tailSave, Int.max (0, Int.min (tailSaveLen - 1, idxFromEnd)))
                              end
                    in
                      RealArray.update (ring, dst, v);
                      padRight (d + 1)
                    end
                val () = padRight 0
                val () = #validEnd st := IntInf.+ (vEnd, IntInf.fromInt padCount)

                val outArr = RealArray.array (2 * nBins * numEmit, 0.0)
                fun lp f =
                  if f >= numEmit then ()
                  else (emitFrameFromRing (an, outArr, f, numEmit); lp (f + 1))
              in
                lp 0;
                resetAnalyzer an;
                Tensor.fromComplex128RealVector ([nBins, numEmit], RealArray.vector outArr)
              end
          end
      end

    fun resetSynthesizer (Synthesizer st) : unit =
      (
        zeroReals (#olaRing st, 0, #olaCap st);
        zeroReals (#denomRing st, 0, #olaCap st);
        zeroReals (#specBuf st, 0, 2 * (#nBins st));
        zeroReals (#timeBuf st, 0, #nFft st);
        #nextEmit st := IntInf.fromInt (#leftPad st);
        #nextClear st := IntInf.fromInt 0;
        #framesSeen st := IntInf.fromInt 0
      )

    fun initSynthesizer (opts : istft_opts) : synthesizer =
      let
        val ctx = "Stft.StftStream.initSynthesizer"
        val nFft = #nFft opts
        val hop = #hopLength opts
        val onesided = #onesided opts
        val center = #center opts
        val nolaTol = #nolaTol opts
        val lim = #limits opts
        val () = checkFiniteReal (ctx, "nolaTol", nolaTol)
        val () =
          if nolaTol < 0.0 then
            FftError.fail (FftError.InvalidArgument, ctx, "nolaTol must be non-negative")
          else ()
        val (winVec, winTensor) = buildCenteredWindow (ctx, lim, nFft, hop, #winLength opts,
                                                       #window opts, #windowSym opts, true)
        val () =
          if SpectralWindow.checkNola {window = winTensor, nperseg = nFft,
                                       noverlap = nFft - hop, tol = nolaTol}
          then ()
          else FftError.fail (FftError.InvalidArgument, ctx,
                 "window does not satisfy NOLA condition for hopLength " ^ Int.toString hop)
        val nBins = if onesided then nFft div 2 + 1 else nFft
        val leftPad = if center then nFft div 2 else 0
        val rightDiscard = leftPad
        val holdBack = if center then Int.max (0, rightDiscard - (nFft - hop)) else 0
        val olaCapInf =
          IntInf.+ (IntInf.+ (IntInf.fromInt nFft, IntInf.fromInt hop), IntInf.fromInt holdBack)
        val () =
          if IntInf.> (IntInf.* (IntInf.fromInt 16, olaCapInf), #maxPlanBytes lim) then
            FftError.fail (FftError.LimitExceeded, ctx,
              "streaming synthesizer overlap-add buffer exceeds maxPlanBytes")
          else ()
        val olaCap = checkCountAndRealsLim (ctx, lim, olaCapInf, 1)
        val eng = makeEngine (lim, nFft, onesided)
      in
        Synthesizer {
          opts = opts,
          nFft = nFft,
          hop = hop,
          nBins = nBins,
          leftPad = leftPad,
          rightDiscard = rightDiscard,
          holdBack = holdBack,
          olaCap = olaCap,
          nolaTol = nolaTol,
          winVec = winVec,
          eng = eng,
          olaRing = RealArray.array (olaCap, 0.0),
          denomRing = RealArray.array (olaCap, 0.0),
          specBuf = RealArray.array (2 * nBins, 0.0),
          timeBuf = RealArray.array (nFft, 0.0),
          nextEmit = ref (IntInf.fromInt leftPad),
          nextClear = ref (IntInf.fromInt 0),
          framesSeen = ref (IntInf.fromInt 0)
        }
      end

    fun pushSynthesize (Synthesizer st) (frames : Tensor.c128) : Tensor.f64 =
      let
        val ctx = "Stft.StftStream.pushSynthesize"
        val () =
          if Tensor.rank frames <> 2 then
            FftError.fail (FftError.InvalidShape, ctx,
              "pushSynthesize requires a 2-D tensor [nBins, k], got rank " ^ Int.toString (Tensor.rank frames))
          else ()
        val nBins = #nBins st
        val inBins = Tensor.dim (frames, 0)
        val kFrames = Tensor.dim (frames, 1)
        val () =
          if inBins <> nBins then
            FftError.fail (FftError.ShapeMismatch, ctx,
              "expected " ^ Int.toString nBins ^ " frequency bins, got " ^ Int.toString inBins)
          else ()
      in
        if kFrames = 0 then Tensor.zeros TensorDtype.f64 [0]
        else
          let
            val nFft = #nFft st
            val hop = #hop st
            val hopInf = IntInf.fromInt hop
            val holdBackInf = IntInf.fromInt (#holdBack st)
            val cap = #olaCap st
            val nolaTol = #nolaTol st
            val winVec = #winVec st
            val olaRing = #olaRing st
            val denomRing = #denomRing st
            val specBuf = #specBuf st
            val timeBuf = #timeBuf st
            val lim = #limits (#opts st)
            val f0 = !(#framesSeen st)
            val e0 = !(#nextEmit st)
            val finalSafeEnd =
              IntInf.- (IntInf.* (IntInf.+ (f0, IntInf.fromInt kFrames), hopInf), holdBackInf)
            val e1 = IntInf.max (e0, finalSafeEnd)
            val emitInf = IntInf.- (e1, e0)
            val emitCount = checkCountAndRealsLim (ctx, lim, emitInf, 1)
            val zVec = Tensor.toComplex128RealVector frames
            val outArr = RealArray.array (emitCount, 0.0)
            val outPos = ref 0

            fun clearUpTo (target : IntInf.int) : unit =
              let
                fun lp cur =
                  if IntInf.>= (cur, target) then #nextClear st := cur
                  else
                    let val slot = ringSlot (cur, cap)
                    in
                      RealArray.update (olaRing, slot, 0.0);
                      RealArray.update (denomRing, slot, 0.0);
                      lp (IntInf.+ (cur, IntInf.fromInt 1))
                    end
              in
                lp (!(#nextClear st))
              end

            fun frameLoop m =
              if m >= kFrames then ()
              else
                let
                  fun load b =
                    if b >= nBins then ()
                    else
                      let val src = 2 * (b * kFrames + m)
                      in
                        RealArray.update (specBuf, 2 * b, RealVector.sub (zVec, src));
                        RealArray.update (specBuf, 2 * b + 1, RealVector.sub (zVec, src + 1));
                        load (b + 1)
                      end
                  val () = load 0
                  val () = runInverseFrame (#eng st, nFft, specBuf, timeBuf)
                  val curFrames = !(#framesSeen st)
                  val baseInf = IntInf.* (curFrames, hopInf)
                  val wb = ringSlot (baseInf, cap)
                  fun addSamples k =
                    if k >= nFft then ()
                    else
                      let
                        val slot = (wb + k) mod cap
                        val w = RealVector.sub (winVec, k)
                        val v = RealArray.sub (timeBuf, k) * w
                      in
                        RealArray.update (olaRing, slot, RealArray.sub (olaRing, slot) + v);
                        RealArray.update (denomRing, slot, RealArray.sub (denomRing, slot) + w * w);
                        addSamples (k + 1)
                      end
                  val () = addSamples 0
                  val nextFrames = IntInf.+ (curFrames, IntInf.fromInt 1)
                  val () = #framesSeen st := nextFrames
                  val safeEnd = IntInf.- (IntInf.* (nextFrames, hopInf), holdBackInf)
                  val () = clearUpTo (IntInf.min (!(#nextEmit st), safeEnd))
                  fun drainEmit cur =
                    if IntInf.>= (cur, safeEnd) then
                      #nextEmit st := cur
                    else
                      let
                        val slot = ringSlot (cur, cap)
                        val d = RealArray.sub (denomRing, slot)
                        val y = if d > nolaTol then RealArray.sub (olaRing, slot) / d else 0.0
                        val nextCur = IntInf.+ (cur, IntInf.fromInt 1)
                      in
                        RealArray.update (outArr, !outPos, y);
                        outPos := !outPos + 1;
                        RealArray.update (olaRing, slot, 0.0);
                        RealArray.update (denomRing, slot, 0.0);
                        if IntInf.> (nextCur, !(#nextClear st)) then #nextClear st := nextCur else ();
                        drainEmit nextCur
                      end
                  val () = drainEmit (!(#nextEmit st))
                in
                  frameLoop (m + 1)
                end
            val () = frameLoop 0
          in
            Tensor.fromRealVector ([emitCount], RealArray.vector outArr)
          end
      end

    fun flushSynthesize (sy as Synthesizer st) : Tensor.f64 =
      let
        val framesSeen = !(#framesSeen st)
      in
        if IntInf.<= (framesSeen, IntInf.fromInt 0) then (
          resetSynthesizer sy;
          Tensor.zeros TensorDtype.f64 [0]
        ) else
          let
            val nFftInf = IntInf.fromInt (#nFft st)
            val hopInf = IntInf.fromInt (#hop st)
            val expectedLen = IntInf.+ (nFftInf, IntInf.* (IntInf.- (framesSeen, IntInf.fromInt 1), hopInf))
            val targetEnd = IntInf.- (expectedLen, IntInf.fromInt (#rightDiscard st))
            val startEmit = !(#nextEmit st)
            val emitInf = IntInf.max (IntInf.fromInt 0, IntInf.- (targetEnd, startEmit))
            val emitCount =
              checkCountAndRealsLim ("Stft.StftStream.flushSynthesize", #limits (#opts st), emitInf, 1)
            val cap = #olaCap st
            val nolaTol = #nolaTol st
            val olaRing = #olaRing st
            val denomRing = #denomRing st
            val outArr = RealArray.array (emitCount, 0.0)
            fun drain i =
              if i >= emitCount then ()
              else
                let
                  val slot = ringSlot (IntInf.+ (startEmit, IntInf.fromInt i), cap)
                  val d = RealArray.sub (denomRing, slot)
                  val y = if d > nolaTol then RealArray.sub (olaRing, slot) / d else 0.0
                in
                  RealArray.update (outArr, i, y);
                  drain (i + 1)
                end
            val () = drain 0
            val () = resetSynthesizer sy
          in
            Tensor.fromRealVector ([emitCount], RealArray.vector outArr)
          end
      end
  end

  (* ---- Fast Griffin-Lim Phase Reconstruction ---- *)

  fun griffinLim (opts : griffin_lim_opts) (mag : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Stft.griffinLim"
      val stOpts = #stft opts
      val nFft = #nFft stOpts
      val hop = #hopLength stOpts
      val onesided = #onesided stOpts
      val center = #center stOpts
      val nIter = #nIter opts
      val momentum = #momentum opts
      val nolaTol = #nolaTol opts
      val lim = #limits stOpts
      val () = checkFiniteReal (ctx, "momentum", momentum)
      val () = checkFiniteReal (ctx, "nolaTol", nolaTol)
      val () =
        if nIter < 1 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "nIter must be >= 1, got " ^ Int.toString nIter)
        else if momentum < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "momentum must be non-negative")
        else if nolaTol < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "nolaTol must be non-negative")
        else ()
      val (winVec, winTensor) = buildCenteredWindow (ctx, lim, nFft, hop, #winLength stOpts,
                                                     #window stOpts, #windowSym stOpts, true)
      val () =
        if SpectralWindow.checkNola {window = winTensor, nperseg = nFft,
                                     noverlap = nFft - hop, tol = nolaTol}
        then ()
        else FftError.fail (FftError.InvalidArgument, ctx,
               "window does not satisfy NOLA condition for hopLength " ^ Int.toString hop)
      val rk = Tensor.rank mag
      val () =
        if rk < 2 then
          FftError.fail (FftError.InvalidShape, ctx,
            "griffinLim requires rank >= 2 ([..., nBins, numFrames]), got rank " ^ Int.toString rk)
        else ()
      val shp = Tensor.shape mag
      val (batchDims, batchCount) = splitBatchShape (shp, 2)
      val expBins = if onesided then nFft div 2 + 1 else nFft
      val inBins = List.nth (shp, rk - 2)
      val numFrames = List.nth (shp, rk - 1)
      val () =
        if inBins <> expBins then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "expected " ^ Int.toString expBins ^ " frequency bins, got " ^ Int.toString inBins)
        else if numFrames <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "numFrames must be positive, got " ^ Int.toString numFrames)
        else ()
      val _ = checkSegmentsLim (ctx, lim, IntInf.fromInt numFrames)
      val totalMagElems = checkOutElemsLim (ctx, lim, shp, 2)
      val magVec = Tensor.toRealVector mag
      val () =
        let
          fun chk i =
            if i >= totalMagElems then ()
            else
              let val v = RealVector.sub (magVec, i)
              in
                if not (Real.isFinite v) then
                  FftError.fail (FftError.NonFiniteInput, ctx,
                    "magnitude spectrogram contains non-finite value at flat index " ^ Int.toString i)
                else if v < 0.0 then
                  FftError.fail (FftError.InvalidArgument, ctx,
                    "magnitude spectrogram contains negative value at flat index " ^ Int.toString i)
                else chk (i + 1)
              end
        in
          chk 0
        end

      val expLenInf =
        IntInf.+ (IntInf.fromInt nFft,
                  IntInf.* (IntInf.fromInt (numFrames - 1), IntInf.fromInt hop))
      val expectedLen = checkCountAndRealsLim (ctx, lim, expLenInf, 1)
      val leftPad = if center then nFft div 2 else 0
      val outLen =
        case #length opts of
          SOME l =>
            if l <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "length must be positive, got " ^ Int.toString l)
            else l
        | NONE =>
            if center then
              let val d = expectedLen - 2 * leftPad
              in if d > 0 then d else 1 end
            else expectedLen
      val outShp = batchDims @ [outLen]
      val _ = checkOutElemsLim (ctx, lim, outShp, 1)

      val pm = #padMode stOpts
      val () = validatePadMode (ctx, pm)
      val denom = RealArray.array (expectedLen, 0.0)
      fun fillDenom m =
        if m >= numFrames then ()
        else
          let
            val base = m * hop
            fun lp k =
              if k >= nFft then ()
              else
                let val w = RealVector.sub (winVec, k)
                in
                  RealArray.update (denom, base + k, RealArray.sub (denom, base + k) + w * w);
                  lp (k + 1)
                end
          in
            lp 0;
            fillDenom (m + 1)
          end
      val () = fillDenom 0

      val eng = makeEngine (lim, nFft, onesided)
      val timeFwdBuf = RealArray.array (if onesided then nFft else 2 * nFft, 0.0)
      val timeInvBuf = RealArray.array (nFft, 0.0)
      val specBuf = RealArray.array (2 * expBins, 0.0)
      val olaBuf = RealArray.array (expectedLen, 0.0)
      val xRec = RealArray.array (outLen, 0.0)
      val frameElems = expBins * numFrames
      val angles = RealArray.array (2 * frameElems, 0.0)
      val tPrev = RealArray.array (2 * frameElems, 0.0)
      val tCurr = RealArray.array (2 * frameElems, 0.0)
      val outArr = RealArray.array (batchCount * outLen, 0.0)

      fun initBatchPhase (genOpt : Random.gen option, magBase : int) : Random.gen option =
        case genOpt of
          NONE =>
            let
              fun lp i =
                if i >= frameElems then ()
                else
                  let val m = RealVector.sub (magVec, magBase + i)
                  in
                    RealArray.update (angles, 2 * i, m);
                    RealArray.update (angles, 2 * i + 1, 0.0);
                    lp (i + 1)
                  end
            in
              lp 0;
              NONE
            end
        | SOME g0 =>
            let
              val gRef = ref g0
              fun lp b =
                if b >= expBins then ()
                else
                  let
                    val isRealBin =
                      onesided andalso (b = 0 orelse (nFft mod 2 = 0 andalso b = nFft div 2))
                    fun lpF m =
                      if m >= numFrames then ()
                      else
                        let
                          val idx = b * numFrames + m
                          val magVal = RealVector.sub (magVec, magBase + idx)
                          val (u, gNext) = Random.real (!gRef)
                          val () = gRef := gNext
                          val (re, im) =
                            if isRealBin then (if u < 0.5 then magVal else ~magVal, 0.0)
                            else
                              let val theta = twoPi * u - Math.pi
                              in (magVal * Math.cos theta, magVal * Math.sin theta) end
                        in
                          RealArray.update (angles, 2 * idx, re);
                          RealArray.update (angles, 2 * idx + 1, im);
                          lpF (m + 1)
                        end
                  in
                    lpF 0;
                    lp (b + 1)
                  end
            in
              lp 0;
              SOME (!gRef)
            end

      fun specToSignal (specArr : RealArray.array) : unit =
        let
          val () = zeroReals (olaBuf, 0, expectedLen)
          fun runFrame m =
            if m >= numFrames then ()
            else
              let
                fun load k =
                  if k >= expBins then ()
                  else
                    let val src = 2 * (k * numFrames + m)
                    in
                      RealArray.update (specBuf, 2 * k, RealArray.sub (specArr, src));
                      RealArray.update (specBuf, 2 * k + 1, RealArray.sub (specArr, src + 1));
                      load (k + 1)
                    end
                val () = load 0
                val () = runInverseFrame (eng, nFft, specBuf, timeInvBuf)
                val base = m * hop
                fun accum k =
                  if k >= nFft then ()
                  else
                    let val v = RealArray.sub (timeInvBuf, k) * RealVector.sub (winVec, k)
                    in
                      RealArray.update (olaBuf, base + k, RealArray.sub (olaBuf, base + k) + v);
                      accum (k + 1)
                    end
              in
                accum 0;
                runFrame (m + 1)
              end
          val () = runFrame 0
          fun normOut i =
            if i >= outLen then ()
            else
              let
                val pos = leftPad + i
                val v =
                  if pos >= 0 andalso pos < expectedLen then
                    let val d = RealArray.sub (denom, pos)
                    in if d > nolaTol then RealArray.sub (olaBuf, pos) / d else 0.0 end
                  else 0.0
              in
                RealArray.update (xRec, i, v);
                normOut (i + 1)
              end
        in
          normOut 0
        end

      fun signalToSpec (dstArr : RealArray.array) : unit =
        let
          val xVecTmp = RealArray.vector xRec
          fun runFrame m =
            if m >= numFrames then ()
            else
              let
                val pStart = m * hop - leftPad
                val () =
                  if onesided then
                    let
                      fun fill k =
                        if k >= nFft then ()
                        else
                          let val s = paddedSample (xVecTmp, 0, outLen, pStart + k, pm)
                          in
                            RealArray.update (timeFwdBuf, k, s * RealVector.sub (winVec, k));
                            fill (k + 1)
                          end
                    in fill 0 end
                  else
                    let
                      fun fill k =
                        if k >= nFft then ()
                        else
                          let val s = paddedSample (xVecTmp, 0, outLen, pStart + k, pm)
                          in
                            RealArray.update (timeFwdBuf, 2 * k, s * RealVector.sub (winVec, k));
                            RealArray.update (timeFwdBuf, 2 * k + 1, 0.0);
                            fill (k + 1)
                          end
                    in fill 0 end
                val () = runForwardFrame (eng, nFft, timeFwdBuf, specBuf)
                fun store k =
                  if k >= expBins then ()
                  else
                    let val dst = 2 * (k * numFrames + m)
                    in
                      RealArray.update (dstArr, dst, RealArray.sub (specBuf, 2 * k));
                      RealArray.update (dstArr, dst + 1, RealArray.sub (specBuf, 2 * k + 1));
                      store (k + 1)
                    end
              in
                store 0;
                runFrame (m + 1)
              end
        in
          runFrame 0
        end

      val genInit = Option.map Random.fromSeed (#seed opts)

      fun runBatch (b : int, genOpt : Random.gen option) : unit =
        if b >= batchCount then ()
        else
          let
            val magBase = b * frameElems
            val genNext = initBatchPhase (genOpt, magBase)
            val () = zeroReals (tPrev, 0, 2 * frameElems)
            fun iterLoop it =
              if it >= nIter then ()
              else
                let
                  val () = specToSignal angles
                  val () = signalToSpec tCurr
                  val useMom = it > 0 andalso momentum > 0.0
                  fun updateProj i =
                    if i >= frameElems then ()
                    else
                      let
                        val i2 = 2 * i
                        val cr = RealArray.sub (tCurr, i2)
                        val ci = RealArray.sub (tCurr, i2 + 1)
                        val (rr, ri) =
                          if useMom then
                            let
                              val pr = RealArray.sub (tPrev, i2)
                              val pi = RealArray.sub (tPrev, i2 + 1)
                            in
                              (cr + momentum * (cr - pr), ci + momentum * (ci - pi))
                            end
                          else (cr, ci)
                        val () = RealArray.update (tPrev, i2, cr)
                        val () = RealArray.update (tPrev, i2 + 1, ci)
                        val nrm = Special.hypot (rr, ri)
                        val mTarget = RealVector.sub (magVec, magBase + i)
                        val (nr, ni) =
                          if Real.== (mTarget, 0.0) then (0.0, 0.0)
                          else if nrm > 1.0e~300 then (mTarget * (rr / nrm), mTarget * (ri / nrm))
                          else (mTarget, 0.0)
                      in
                        RealArray.update (angles, i2, nr);
                        RealArray.update (angles, i2 + 1, ni);
                        updateProj (i + 1)
                      end
                in
                  updateProj 0;
                  iterLoop (it + 1)
                end
            val () = iterLoop 0
            val () = specToSignal angles
            val outBase = b * outLen
            fun saveOut i =
              if i >= outLen then ()
              else (
                RealArray.update (outArr, outBase + i, RealArray.sub (xRec, i));
                saveOut (i + 1)
              )
          in
            saveOut 0;
            runBatch (b + 1, genNext)
          end
      val () = runBatch (0, genInit)
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  (* ---- Auger-Flandrin Reassigned & Synchrosqueezed STFT ---- *)

  fun buildDerivativeAndRampWindows (winVec : RealVector.vector, nFft : int,
                                     sym : SpectralWindow.symmetry)
                                    : Tensor.f64 * Tensor.f64 * real =
    let
      val c =
        case sym of
          SpectralWindow.Periodic =>
            if nFft mod 2 = 0 then Real.fromInt (nFft div 2)
            else 0.5 * Real.fromInt (nFft - 1)
        | SpectralWindow.Symmetric => 0.5 * Real.fromInt (nFft - 1)
      val thArr = RealArray.array (nFft, 0.0)
      val dhArr = RealArray.array (nFft, 0.0)
      fun fill i =
        if i >= nFft then ()
        else
          let
            val h = RealVector.sub (winVec, i)
            val d =
              if nFft <= 1 then 0.0
              else if i = 0 then RealVector.sub (winVec, 1) - h
              else if i = nFft - 1 then h - RealVector.sub (winVec, nFft - 2)
              else 0.5 * (RealVector.sub (winVec, i + 1) - RealVector.sub (winVec, i - 1))
          in
            RealArray.update (thArr, i, (Real.fromInt i - c) * h);
            RealArray.update (dhArr, i, d);
            fill (i + 1)
          end
      val () = fill 0
      val thT = Tensor.fromRealVector ([nFft], RealArray.vector thArr)
      val dhT = Tensor.fromRealVector ([nFft], RealArray.vector dhArr)
    in
      (thT, dhT, c)
    end

  fun reassignedStft (opts : reassigned_opts) (x : Tensor.f64) =
    let
      val ctx = "Stft.reassignedStft"
      val stOpts = #stft opts
      val fs = #fs opts
      val magThresh = #magThresh opts
      val () = checkFiniteReal (ctx, "fs", fs)
      val () = checkFiniteReal (ctx, "magThresh", magThresh)
      val () =
        if fs <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "fs must be positive")
        else if magThresh < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "magThresh must be non-negative")
        else if Tensor.rank x <> 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "reassignedStft requires a 1-D input tensor, got rank " ^ Int.toString (Tensor.rank x))
        else ()
      val nFft = #nFft stOpts
      val hop = #hopLength stOpts
      val onesided = #onesided stOpts
      val center = #center stOpts
      val lim = #limits stOpts
      val (winVec, _) = buildCenteredWindow (ctx, lim, nFft, hop, #winLength stOpts,
                                             #window stOpts, #windowSym stOpts, false)
      val (thWinT, dhWinT, tCenter) = buildDerivativeAndRampWindows (winVec, nFft, #windowSym stOpts)
      val thOpts : stft_opts = {
        nFft = nFft, hopLength = hop, winLength = NONE,
        window = SpectralWindow.Custom thWinT, windowSym = #windowSym stOpts,
        center = center, padMode = #padMode stOpts, onesided = onesided, limits = lim
      }
      val dhOpts : stft_opts = {
        nFft = nFft, hopLength = hop, winLength = NONE,
        window = SpectralWindow.Custom dhWinT, windowSym = #windowSym stOpts,
        center = center, padMode = #padMode stOpts, onesided = onesided, limits = lim
      }
      val (sH, nBins, numFrames, leftPad) = stftCore (ctx, stOpts, x, false)
      val (sTh, _, _, _) = stftCore (ctx, thOpts, x, false)
      val (sDh, _, _, _) = stftCore (ctx, dhOpts, x, false)

      val sHVec = Tensor.toComplex128RealVector sH
      val sThVec = Tensor.toComplex128RealVector sTh
      val sDhVec = Tensor.toComplex128RealVector sDh

      val freqsArr = RealArray.tabulate (nBins, fn k => Real.fromInt k * fs / Real.fromInt nFft)
      val timesArr = RealArray.tabulate (numFrames, fn m =>
        (Real.fromInt (m * hop - leftPad) + tCenter) / fs)

      val total = nBins * numFrames
      val instFreqArr = RealArray.array (total, 0.0)
      val gdArr = RealArray.array (total, 0.0)
      val reassArr = RealArray.array (total, 0.0)
      val freqScale = fs / twoPi
      val df = fs / Real.fromInt nFft
      val dt = Real.fromInt hop / fs
      val t0 = if numFrames > 0 then RealArray.sub (timesArr, 0) else 0.0

      fun lp k =
        if k >= nBins then ()
        else
          let
            val fNom = RealArray.sub (freqsArr, k)
            fun lpM m =
              if m >= numFrames then ()
              else
                let
                  val idx = k * numFrames + m
                  val idx2 = 2 * idx
                  val hr = RealVector.sub (sHVec, idx2)
                  val hi = RealVector.sub (sHVec, idx2 + 1)
                  val mag2 = hr * hr + hi * hi
                  val mag = Math.sqrt mag2
                  val tNom = RealArray.sub (timesArr, m)
                in
                  if mag <= magThresh orelse Real.== (mag2, 0.0) then (
                    RealArray.update (instFreqArr, idx, fNom);
                    RealArray.update (gdArr, idx, tNom)
                  ) else
                    let
                      val dr = RealVector.sub (sDhVec, idx2)
                      val di = RealVector.sub (sDhVec, idx2 + 1)
                      val tr = RealVector.sub (sThVec, idx2)
                      val ti = RealVector.sub (sThVec, idx2 + 1)
                      (* Im(S_Dh / S_h) = (di*hr - dr*hi) / mag2 *)
                      val imRatio = (di * hr - dr * hi) / mag2
                      (* Re(S_Th / S_h) = (tr*hr + ti*hi) / mag2 *)
                      val reRatio = (tr * hr + ti * hi) / mag2
                      val fRaw = fNom - freqScale * imRatio
                      val fHat =
                        if not (Real.isFinite fRaw) then fNom
                        else if onesided then
                          if fRaw < 0.0 then 0.0
                          else if fRaw > 0.5 * fs then 0.5 * fs
                          else fRaw
                        else
                          let val r = Real.rem (fRaw, fs)
                          in if r < 0.0 then r + fs else r end
                      val tHat =
                        let val tCandidate = tNom + reRatio / fs
                        in if Real.isFinite tCandidate then tCandidate else tNom end
                      val bTarget =
                        let
                          val bf = fHat / df
                          val b0 =
                            if not (Real.isFinite bf) then k
                            else if bf <= 0.0 then 0
                            else if bf >= Real.fromInt (nBins - 1) then nBins - 1
                            else Real.round bf
                        in
                          if onesided then Int.max (0, Int.min (nBins - 1, b0))
                          else
                            let val m0 = b0 mod nBins
                            in if m0 < 0 then m0 + nBins else m0 end
                        end
                      val mTarget =
                        if numFrames <= 1 then 0
                        else
                          let val mf = (tHat - t0) / dt
                          in
                            if not (Real.isFinite mf) then m
                            else if mf <= 0.0 then 0
                            else if mf >= Real.fromInt (numFrames - 1) then numFrames - 1
                            else Int.max (0, Int.min (numFrames - 1, Real.round mf))
                          end
                      val tIdx = bTarget * numFrames + mTarget
                    in
                      RealArray.update (instFreqArr, idx, fHat);
                      RealArray.update (gdArr, idx, tHat);
                      RealArray.update (reassArr, tIdx, RealArray.sub (reassArr, tIdx) + mag)
                    end;
                  lpM (m + 1)
                end
          in
            lpM 0;
            lp (k + 1)
          end
      val () = lp 0
    in
      {
        stft = sH,
        instFreq = Tensor.fromRealVector ([nBins, numFrames], RealArray.vector instFreqArr),
        groupDelay = Tensor.fromRealVector ([nBins, numFrames], RealArray.vector gdArr),
        reassigned = Tensor.fromRealVector ([nBins, numFrames], RealArray.vector reassArr),
        freqs = Tensor.fromRealVector ([nBins], RealArray.vector freqsArr),
        times = Tensor.fromRealVector ([numFrames], RealArray.vector timesArr)
      }
    end

  fun synchrosqueezedStft (opts : reassigned_opts) (x : Tensor.f64) =
    let
      val ctx = "Stft.synchrosqueezedStft"
      val stOpts = #stft opts
      val fs = #fs opts
      val magThresh = #magThresh opts
      val () = checkFiniteReal (ctx, "fs", fs)
      val () = checkFiniteReal (ctx, "magThresh", magThresh)
      val () =
        if fs <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "fs must be positive")
        else if magThresh < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "magThresh must be non-negative")
        else if Tensor.rank x <> 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "synchrosqueezedStft requires a 1-D input tensor, got rank " ^ Int.toString (Tensor.rank x))
        else ()
      val nFft = #nFft stOpts
      val hop = #hopLength stOpts
      val onesided = #onesided stOpts
      val lim = #limits stOpts
      val (winVec, _) = buildCenteredWindow (ctx, lim, nFft, hop, #winLength stOpts,
                                             #window stOpts, #windowSym stOpts, false)
      val (_, dhWinT, tCenter) = buildDerivativeAndRampWindows (winVec, nFft, #windowSym stOpts)
      val dhOpts : stft_opts = {
        nFft = nFft, hopLength = hop, winLength = NONE,
        window = SpectralWindow.Custom dhWinT, windowSym = #windowSym stOpts,
        center = #center stOpts, padMode = #padMode stOpts, onesided = onesided, limits = lim
      }
      val (sH, nBins, numFrames, leftPad) = stftCore (ctx, stOpts, x, false)
      val (sDh, _, _, _) = stftCore (ctx, dhOpts, x, false)
      val sHVec = Tensor.toComplex128RealVector sH
      val sDhVec = Tensor.toComplex128RealVector sDh

      val freqsArr = RealArray.tabulate (nBins, fn k => Real.fromInt k * fs / Real.fromInt nFft)
      val timesArr = RealArray.tabulate (numFrames, fn m =>
        (Real.fromInt (m * hop - leftPad) + tCenter) / fs)

      val total = nBins * numFrames
      val instFreqArr = RealArray.array (total, 0.0)
      val sqzArr = RealArray.array (2 * total, 0.0)
      val freqScale = fs / twoPi
      val df = fs / Real.fromInt nFft

      fun lp k =
        if k >= nBins then ()
        else
          let
            val fNom = RealArray.sub (freqsArr, k)
            val phi = twoPi * Real.fromInt k * tCenter / Real.fromInt nFft
            val cPhi = Math.cos phi
            val sPhi = Math.sin phi
            fun lpM m =
              if m >= numFrames then ()
              else
                let
                  val idx = k * numFrames + m
                  val idx2 = 2 * idx
                  val hr = RealVector.sub (sHVec, idx2)
                  val hi = RealVector.sub (sHVec, idx2 + 1)
                  val mag2 = hr * hr + hi * hi
                  val mag = Math.sqrt mag2
                in
                  if mag <= magThresh orelse Real.== (mag2, 0.0) then
                    RealArray.update (instFreqArr, idx, fNom)
                  else
                    let
                      val dr = RealVector.sub (sDhVec, idx2)
                      val di = RealVector.sub (sDhVec, idx2 + 1)
                      val imRatio = (di * hr - dr * hi) / mag2
                      val fRaw = fNom - freqScale * imRatio
                      val fHat =
                        if not (Real.isFinite fRaw) then fNom
                        else if onesided then
                          if fRaw < 0.0 then 0.0
                          else if fRaw > 0.5 * fs then 0.5 * fs
                          else fRaw
                        else
                          let val r = Real.rem (fRaw, fs)
                          in if r < 0.0 then r + fs else r end
                      val bTarget =
                        let
                          val bf = fHat / df
                          val b0 =
                            if not (Real.isFinite bf) then k
                            else if bf <= 0.0 then 0
                            else if bf >= Real.fromInt (nBins - 1) then nBins - 1
                            else Real.round bf
                        in
                          if onesided then Int.max (0, Int.min (nBins - 1, b0))
                          else
                            let val m0 = b0 mod nBins
                            in if m0 < 0 then m0 + nBins else m0 end
                        end
                      val tIdx2 = 2 * (bTarget * numFrames + m)
                      (* Demodulate frame-center offset e^{+i*2*pi*k*tCenter/nFft} for coherent summation *)
                      val sr = hr * cPhi - hi * sPhi
                      val si = hr * sPhi + hi * cPhi
                    in
                      RealArray.update (instFreqArr, idx, fHat);
                      RealArray.update (sqzArr, tIdx2, RealArray.sub (sqzArr, tIdx2) + sr);
                      RealArray.update (sqzArr, tIdx2 + 1, RealArray.sub (sqzArr, tIdx2 + 1) + si)
                    end;
                  lpM (m + 1)
                end
          in
            lpM 0;
            lp (k + 1)
          end
      val () = lp 0
    in
      {
        squeezed = Tensor.fromComplex128RealVector ([nBins, numFrames], RealArray.vector sqzArr),
        instFreq = Tensor.fromRealVector ([nBins, numFrames], RealArray.vector instFreqArr),
        freqs = Tensor.fromRealVector ([nBins], RealArray.vector freqsArr),
        times = Tensor.fromRealVector ([numFrames], RealArray.vector timesArr)
      }
    end

  (* ---- Constant-Q & Variable-Q Transforms (Schorkhuber-Klapuri) ---- *)

  fun pow2Int (e : int) : int =
    if e <= 0 then 1 else 2 * pow2Int (e - 1)

  fun nextPow2Lim (ctx : string, lim : FftError.limits, n : int) : int =
    let
      val nInf = IntInf.fromInt n
      fun lp p =
        if IntInf.>= (p, nInf) then p
        else lp (IntInf.* (p, IntInf.fromInt 2))
      val pInf = lp (IntInf.fromInt 1)
    in
      checkCountAndRealsLim (ctx, lim, pInf, 2)
    end

  fun pow2Divs (n : int) : int =
    if n <= 0 orelse n mod 2 <> 0 then 0
    else 1 + pow2Divs (n div 2)

  (* Symmetric zero-phase 63-tap Kaiser (beta = 8.0) half-band lowpass filter for octave decimation *)
  val halfBandFilter : RealVector.vector =
    let
      val taps = 63
      val half = taps div 2
      val kWin = Tensor.toRealVector (SpectralWindow.window (SpectralWindow.Kaiser 8.0, taps, SpectralWindow.Symmetric))
      val arr = RealArray.array (taps, 0.0)
      fun fill i =
        if i >= taps then ()
        else
          let
            val k = i - half
            val sincVal = if k = 0 then 0.5 else 0.5 * Special.sincPi (0.5 * Real.fromInt k)
            val v = sincVal * RealVector.sub (kWin, i)
          in
            RealArray.update (arr, i, v);
            fill (i + 1)
          end
      val () = fill 0
      val sumRef = ref 0.0
      fun sumLp i =
        if i >= taps then ()
        else (sumRef := !sumRef + RealArray.sub (arr, i); sumLp (i + 1))
      val () = sumLp 0
      val invSum = 1.0 / !sumRef
      fun normLp i =
        if i >= taps then ()
        else (RealArray.update (arr, i, RealArray.sub (arr, i) * invSum); normLp (i + 1))
      val () = normLp 0
    in
      RealArray.vector arr
    end

  fun downsample2 (xVec : RealVector.vector, len : int, scaleFactor : real) : RealVector.vector * int =
    let
      val taps = RealVector.length halfBandFilter
      val half = taps div 2
      val outLen = (len + 1) div 2
      val outArr = RealArray.array (outLen, 0.0)
      fun lp i =
        if i >= outLen then ()
        else
          let
            val centerIdx = 2 * i
            fun conv (j, acc) =
              if j >= taps then acc
              else
                let val src = centerIdx + j - half
                in
                  if src >= 0 andalso src < len then
                    conv (j + 1, acc + RealVector.sub (halfBandFilter, j) * RealVector.sub (xVec, src))
                  else conv (j + 1, acc)
                end
          in
            RealArray.update (outArr, i, scaleFactor * conv (0, 0.0));
            lp (i + 1)
          end
      val () = lp 0
    in
      (RealArray.vector outArr, outLen)
    end

  fun upsample2 (xVec : RealVector.vector, inLen : int, outLen : int, gain : real) : RealVector.vector =
    let
      val taps = RealVector.length halfBandFilter
      val half = taps div 2
      val outArr = RealArray.array (outLen, 0.0)
      fun lp i =
        if i >= outLen then ()
        else
          let
            (* Zero-stuffed input has nonzero values only at even indices 2 * k *)
            val kMin = Int.max (0, (i - half + 1) div 2)
            val kMax = Int.min (inLen - 1, (i + half) div 2)
            fun conv (k, acc) =
              if k > kMax then acc
              else
                let val j = half + i - 2 * k
                in conv (k + 1, acc + RealVector.sub (halfBandFilter, j) * RealVector.sub (xVec, k)) end
          in
            RealArray.update (outArr, i, gain * conv (kMin, 0.0));
            lp (i + 1)
          end
      val () = lp 0
    in
      RealArray.vector outArr
    end

  fun validateCqtOpts (ctx : string, opts : cqt_opts) : real =
    let
      val () = checkFiniteReal (ctx, "fs", #fs opts)
      val () = checkFiniteReal (ctx, "fmin", #fmin opts)
      val () = checkFiniteReal (ctx, "filterScale", #filterScale opts)
      val () = checkFiniteReal (ctx, "gamma", #gamma opts)
      val () =
        if #fs opts <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "fs must be positive")
        else if #hopLength opts <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx, "hopLength must be positive")
        else if #fmin opts <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "fmin must be positive")
        else if #nBins opts <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx, "nBins must be positive")
        else if #binsPerOctave opts <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx, "binsPerOctave must be positive")
        else if #filterScale opts <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "filterScale must be positive")
        else if #gamma opts < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "gamma must be non-negative")
        else ()
      val fmax = (#fmin opts) * Math.pow (2.0, Real.fromInt (#nBins opts - 1) / Real.fromInt (#binsPerOctave opts))
      val () =
        if fmax >= 0.5 * (#fs opts) then
          FftError.fail (FftError.InvalidArgument, ctx,
            "highest CQT frequency (" ^ Real.toString fmax ^ " Hz) must be < Nyquist ("
            ^ Real.toString (0.5 * (#fs opts)) ^ " Hz)")
        else ()
    in
      fmax
    end

  fun cqtFrequencies (opts : cqt_opts) : Tensor.f64 =
    let
      val ctx = "Stft.cqtFrequencies"
      val () = checkFiniteReal (ctx, "fmin", #fmin opts)
      val () =
        if #fmin opts <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "fmin must be positive")
        else if #nBins opts <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx, "nBins must be positive")
        else if #binsPerOctave opts <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx, "binsPerOctave must be positive")
        else ()
      val n = checkCountAndRealsLim (ctx, #limits opts, IntInf.fromInt (#nBins opts), 1)
      val bpo = Real.fromInt (#binsPerOctave opts)
      val fmin = #fmin opts
      val vec = RealVector.tabulate (n, fn k => fmin * Math.pow (2.0, Real.fromInt k / bpo))
    in
      Tensor.fromRealVector ([n], vec)
    end

  type sparse_cqt_kernel = (int * real * real) vector

  fun buildOctaveKernels (ctx : string,
                          opts : cqt_opts,
                          freqVec : RealVector.vector,
                          kStart : int,
                          kEnd : int,
                          fsOct : real)
                         : int * sparse_cqt_kernel vector * RealArray.array =
    let
      val lim = #limits opts
      val bpo = Real.fromInt (#binsPerOctave opts)
      val alpha = Math.pow (2.0, 1.0 / bpo) - 1.0
      val fScale = #filterScale opts
      val gamma = #gamma opts
      val count = kEnd - kStart
      fun filtLen k =
        let
          val fk = RealVector.sub (freqVec, k)
          val bw = alpha * fk + gamma
          val raw = if bw > 0.0 then fScale * fsOct / bw else Real.posInf
          val maxElemsReal = Real.fromLargeInt (#maxElements lim)
          val maxMachReal = Real.fromLargeInt maxIntInf
          val maxArrHalfReal = Real.fromLargeInt (IntInf.div (maxRealArrInf, IntInf.fromInt 2))
        in
          if not (Real.isFinite raw)
             orelse raw > maxElemsReal
             orelse raw > maxMachReal
             orelse raw > maxArrHalfReal
          then
            FftError.fail (FftError.LimitExceeded, ctx,
              "CQT filter length exceeds resource limits")
          else
            Int.max (1, Real.ceil raw)
        end
      fun maxLen (k, mx) =
        if k >= kEnd then mx else maxLen (k + 1, Int.max (mx, filtLen k))
      val maxN = maxLen (kStart, 1)
      val nFft = nextPow2Lim (ctx, lim, Int.max (16, maxN))
      val _ = checkCountAndRealsLim (ctx, lim, IntInf.* (IntInf.fromInt count, IntInf.fromInt nFft), 2)
      val plan = FftPlan.planC128WithLimits lim nFft
      val sc = FftPlan.allocScratch plan
      val buf = RealArray.array (2 * nFft, 0.0)
      val cFrame = Real.fromInt (nFft div 2)
      val kernels = Array.array (count, Vector.fromList [])
      val denseBuf = RealArray.array (count * 2 * nFft, 0.0)

      fun buildBin idx =
        if idx >= count then ()
        else
          let
            val k = kStart + idx
            val fk = RealVector.sub (freqVec, k)
            val nk = filtLen k
            val winT = SpectralWindow.windowWithLimits lim (#window opts, nk, SpectralWindow.Symmetric)
            val winV = Tensor.toRealVector winT
            val rawNorm =
              if #norm opts then
                let
                  fun sumSq (i, acc) =
                    if i >= nk then acc
                    else
                      let val w = RealVector.sub (winV, i)
                      in sumSq (i + 1, acc + w * w) end
                in Math.sqrt (sumSq (0, 0.0)) end
              else
                let
                  fun sumAbs (i, acc) =
                    if i >= nk then acc
                    else sumAbs (i + 1, acc + Real.abs (RealVector.sub (winV, i)))
                in sumAbs (0, 0.0) end
            val invNorm = if rawNorm > 0.0 then 1.0 / rawNorm else 1.0
            val left = (nFft - nk) div 2
            val () = zeroReals (buf, 0, 2 * nFft)
            fun fill i =
              if i >= nk then ()
              else
                let
                  val pos = left + i
                  val ph = twoPi * fk * (Real.fromInt pos - cFrame) / fsOct
                  val amp = RealVector.sub (winV, i) * invNorm
                in
                  RealArray.update (buf, 2 * pos, amp * Math.cos ph);
                  RealArray.update (buf, 2 * pos + 1, amp * Math.sin ph);
                  fill (i + 1)
                end
            val () = fill 0
            val () = FftPlan.execC128InPlace (plan, sc) {forward = true, norm = FftPlan.Unnormalized} buf
            val dBase = idx * 2 * nFft
            val maxMagRef = ref 0.0
            fun copyAndMax b =
              if b >= nFft then ()
              else
                let
                  val gr = RealArray.sub (buf, 2 * b)
                  val gi = RealArray.sub (buf, 2 * b + 1)
                  val mg = Special.hypot (gr, gi)
                in
                  RealArray.update (denseBuf, dBase + 2 * b, gr);
                  RealArray.update (denseBuf, dBase + 2 * b + 1, gi);
                  if mg > !maxMagRef then maxMagRef := mg else ();
                  copyAndMax (b + 1)
                end
            val () = copyAndMax 0
            val thresh = if nFft <= 64 then ~1.0 else 1.0e~8 * (!maxMagRef)
            fun collect (b, acc) =
              if b < 0 then Vector.fromList acc
              else
                let
                  val gr = RealArray.sub (buf, 2 * b)
                  val gi = RealArray.sub (buf, 2 * b + 1)
                  val mg = Special.hypot (gr, gi)
                in
                  if mg > thresh then collect (b - 1, (b, gr, gi) :: acc)
                  else collect (b - 1, acc)
                end
          in
            Array.update (kernels, idx, collect (nFft - 1, []));
            buildBin (idx + 1)
          end
      val () = buildBin 0
    in
      (nFft, Array.vector kernels, denseBuf)
    end

  fun vqt (opts : cqt_opts) (x : Tensor.f64) : Tensor.c128 =
    let
      val ctx = "Stft.vqt"
      val _ = validateCqtOpts (ctx, opts)
      val rk = Tensor.rank x
      val () =
        if rk < 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "cqt/vqt requires tensor rank >= 1, got rank 0")
        else ()
      val shp = Tensor.shape x
      val sigLen = List.last shp
      val () =
        if sigLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "signal length must be positive, got " ^ Int.toString sigLen)
        else ()
      val (batchDims, batchCount) = splitBatchShape (shp, 1)
      val hop = #hopLength opts
      val nBins = #nBins opts
      val bpo = #binsPerOctave opts
      val lim = #limits opts
      val numFrames = checkSegmentsLim (ctx, lim, IntInf.fromInt (1 + sigLen div hop))
      val outShp = batchDims @ [nBins, numFrames]
      val _ = checkOutElemsLim (ctx, lim, outShp, 2)

      val freqVec = Tensor.toRealVector (cqtFrequencies opts)
      val nOctaves = (nBins + bpo - 1) div bpo
      val maxDs = pow2Divs hop
      val xVec = Tensor.toRealVector x
      val outArr = RealArray.array (2 * batchCount * nBins * numFrames, 0.0)
      val sqrt2 = Math.sqrt 2.0

      (* Prebuild octave kernels once across all batches *)
      fun buildOcts (oct, acc) =
        if oct >= nOctaves then List.rev acc
        else
          let
            val kEnd = nBins - oct * bpo
            val kStart = Int.max (0, kEnd - bpo)
            val ds = Int.min (oct, maxDs)
            val stepFac = pow2Int ds
            val fsOct = (#fs opts) / Real.fromInt stepFac
            val hopOct = hop div stepFac
            val (nFft, kernels, _) = buildOctaveKernels (ctx, opts, freqVec, kStart, kEnd, fsOct)
            val plan = FftPlan.planC128WithLimits lim nFft
            val sc = FftPlan.allocScratch plan
          in
            buildOcts (oct + 1, (kStart, kEnd, ds, hopOct, nFft, kernels, plan, sc) :: acc)
          end
      val octPlans = buildOcts (0, [])

      fun runBatch b =
        if b >= batchCount then ()
        else
          let
            val xBase = b * sigLen
            val outBase = b * nBins * numFrames
            val xInit = RealVector.tabulate (sigLen, fn i => RealVector.sub (xVec, xBase + i))
            val curSigRef = ref (xInit, sigLen)
            val curDsRef = ref 0

            fun ensureDownsampled targetDs =
              if !curDsRef >= targetDs then !curSigRef
              else
                let
                  val (sv, sl) = !curSigRef
                  val nextPair = downsample2 (sv, sl, sqrt2)
                in
                  curSigRef := nextPair;
                  curDsRef := !curDsRef + 1;
                  ensureDownsampled targetDs
                end

            fun processOct (kStart, kEnd, ds, hopOct, nFft, kernels, plan, sc) =
              let
                val (sigV, sigL) = ensureDownsampled ds
                val frameBuf = RealArray.array (2 * nFft, 0.0)
                val halfN = nFft div 2
                val invN = 1.0 / Real.fromInt nFft
                val count = kEnd - kStart
                fun frameLoop m =
                  if m >= numFrames then ()
                  else
                    let
                      val centerPos = m * hopOct
                      fun fill i =
                        if i >= nFft then ()
                        else
                          let
                            val idx = centerPos + i - halfN
                            val s = paddedSample (sigV, 0, sigL, idx, Reflect)
                          in
                            RealArray.update (frameBuf, 2 * i, s);
                            RealArray.update (frameBuf, 2 * i + 1, 0.0);
                            fill (i + 1)
                          end
                      val () = fill 0
                      val () = FftPlan.execC128InPlace (plan, sc) {forward = true, norm = FftPlan.Unnormalized} frameBuf
                      fun binLoop idx =
                        if idx >= count then ()
                        else
                          let
                            val ker = Vector.sub (kernels, idx)
                            val kLen = Vector.length ker
                            fun dot (j, accR, accI) =
                              if j >= kLen then (accR, accI)
                              else
                                let
                                  val (bin, gr, gi) = Vector.sub (ker, j)
                                  val xr = RealArray.sub (frameBuf, 2 * bin)
                                  val xi = RealArray.sub (frameBuf, 2 * bin + 1)
                                  (* X[bin] * conj(G[bin]) *)
                                  val pr = xr * gr + xi * gi
                                  val pi = xi * gr - xr * gi
                                in
                                  dot (j + 1, accR + pr, accI + pi)
                                end
                            val (re, im) = dot (0, 0.0, 0.0)
                            val kBin = kStart + idx
                            val dst = 2 * (outBase + kBin * numFrames + m)
                          in
                            RealArray.update (outArr, dst, re * invN);
                            RealArray.update (outArr, dst + 1, im * invN);
                            binLoop (idx + 1)
                          end
                    in
                      binLoop 0;
                      frameLoop (m + 1)
                    end
              in
                frameLoop 0
              end
          in
            List.app processOct octPlans;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromComplex128RealVector (outShp, RealArray.vector outArr)
    end

  fun cqt (opts : cqt_opts) (x : Tensor.f64) : Tensor.c128 =
    vqt {
      fs = #fs opts,
      hopLength = #hopLength opts,
      fmin = #fmin opts,
      nBins = #nBins opts,
      binsPerOctave = #binsPerOctave opts,
      filterScale = #filterScale opts,
      gamma = 0.0,
      window = #window opts,
      norm = #norm opts,
      limits = #limits opts
    } x

  fun icqtWithLength (opts : cqt_opts, lengthOpt : int option) (c : Tensor.c128) : Tensor.f64 =
    let
      val ctx = "Stft.icqt"
      val _ = validateCqtOpts (ctx, opts)
      val rk = Tensor.rank c
      val () =
        if rk < 2 then
          FftError.fail (FftError.InvalidShape, ctx,
            "icqt requires tensor rank >= 2 ([..., nBins, numFrames]), got rank " ^ Int.toString rk)
        else ()
      val shp = Tensor.shape c
      val (batchDims, batchCount) = splitBatchShape (shp, 2)
      val inBins = List.nth (shp, rk - 2)
      val numFrames = List.nth (shp, rk - 1)
      val nBins = #nBins opts
      val () =
        if inBins <> nBins then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "expected " ^ Int.toString nBins ^ " CQT bins, got " ^ Int.toString inBins)
        else if numFrames <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "numFrames must be positive, got " ^ Int.toString numFrames)
        else ()
      val hop = #hopLength opts
      val lim = #limits opts
      val _ = checkSegmentsLim (ctx, lim, IntInf.fromInt numFrames)
      val outLen =
        case lengthOpt of
          SOME l =>
            if l <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "output length must be positive, got " ^ Int.toString l)
            else l
        | NONE => Int.max (1, (numFrames - 1) * hop)
      val outShp = batchDims @ [outLen]
      val _ = checkOutElemsLim (ctx, lim, outShp, 1)

      val cVec = Tensor.toComplex128RealVector c
      val freqVec = Tensor.toRealVector (cqtFrequencies opts)
      val bpo = #binsPerOctave opts
      val nOctaves = (nBins + bpo - 1) div bpo
      val maxDs = pow2Divs hop
      val sqrt2 = Math.sqrt 2.0
      val outArr = RealArray.array (batchCount * outLen, 0.0)

      fun buildOctSynth oct =
        let
          val kEnd = nBins - oct * bpo
          val kStart = Int.max (0, kEnd - bpo)
          val count = kEnd - kStart
          val ds = Int.min (oct, maxDs)
          val stepFac = pow2Int ds
          val fsOct = (#fs opts) / Real.fromInt stepFac
          val hopOct = hop div stepFac
          val (nFft, _, denseBuf) = buildOctaveKernels (ctx, opts, freqVec, kStart, kEnd, fsOct)
          (* Include neighbor bins in frame energy density so octave crossovers sum to 1.0 *)
          val extStart = Int.max (0, kStart - 4)
          val extEnd = Int.min (nBins, kEnd + 4)
          val bpoReal = Real.fromInt bpo
          val alpha = Math.pow (2.0, 1.0 / bpoReal) - 1.0
          val fScale = #filterScale opts
          val gammaVal = #gamma opts
          val plan = FftPlan.planC128WithLimits lim nFft
          val sc = FftPlan.allocScratch plan
          val tmpBuf = RealArray.array (2 * nFft, 0.0)
          val cFrame = Real.fromInt (nFft div 2)
          val diag = RealArray.array (nFft, 0.0)
          val invHop = 1.0 / Real.fromInt hopOct

          fun addNeighborEnergy k =
            if k >= extEnd then ()
            else
              let
                val fk = RealVector.sub (freqVec, k)
                val bw = alpha * fk + gammaVal
                val raw = if bw > 0.0 then fScale * fsOct / bw else Real.posInf
              in
                if Real.isFinite raw andalso raw <= Real.fromInt nFft then
                  let
                    val nk = Int.max (1, Real.ceil raw)
                    val winT = SpectralWindow.windowWithLimits lim (#window opts, nk, SpectralWindow.Symmetric)
                    val winV = Tensor.toRealVector winT
                    val rawNorm =
                      if #norm opts then
                        let
                          fun sumSq (i, acc) =
                            if i >= nk then acc
                            else let val w = RealVector.sub (winV, i) in sumSq (i + 1, acc + w * w) end
                        in Math.sqrt (sumSq (0, 0.0)) end
                      else
                        let
                          fun sumAbs (i, acc) =
                            if i >= nk then acc
                            else sumAbs (i + 1, acc + Real.abs (RealVector.sub (winV, i)))
                        in sumAbs (0, 0.0) end
                    val invNorm = if rawNorm > 0.0 then 1.0 / rawNorm else 1.0
                    val left = (nFft - nk) div 2
                    val () = zeroReals (tmpBuf, 0, 2 * nFft)
                    fun fill i =
                      if i >= nk then ()
                      else
                        let
                          val pos = left + i
                          val ph = twoPi * fk * (Real.fromInt pos - cFrame) / fsOct
                          val amp = RealVector.sub (winV, i) * invNorm
                        in
                          RealArray.update (tmpBuf, 2 * pos, amp * Math.cos ph);
                          RealArray.update (tmpBuf, 2 * pos + 1, amp * Math.sin ph);
                          fill (i + 1)
                        end
                    val () = fill 0
                    val () = FftPlan.execC128InPlace (plan, sc) {forward = true, norm = FftPlan.Unnormalized} tmpBuf
                    fun accB b =
                      if b >= nFft then ()
                      else
                        let
                          val gr = RealArray.sub (tmpBuf, 2 * b)
                          val gi = RealArray.sub (tmpBuf, 2 * b + 1)
                        in
                          RealArray.update (diag, b, RealArray.sub (diag, b) + (gr * gr + gi * gi) * invHop);
                          accB (b + 1)
                        end
                  in
                    accB 0
                  end
                else ();
                addNeighborEnergy (k + 1)
              end
          val () = addNeighborEnergy extStart

          fun findMaxD (b, mx) =
            if b >= nFft then mx
            else findMaxD (b + 1, Real.max (mx, RealArray.sub (diag, b)))
          val maxDiag = findMaxD (0, 0.0)
          val reg = 0.02 * maxDiag
          val reg2 = reg * reg
          val synthBuf = RealArray.array (count * 2 * nFft, 0.0)
          fun normSynth idx =
            if idx >= count then ()
            else
              let
                val base = idx * 2 * nFft
                fun lp b =
                  if b >= nFft then ()
                  else
                    let
                      val d = RealArray.sub (diag, b)
                      val scale = if d > 0.0 then d / (d * d + reg2) else 0.0
                    in
                      RealArray.update (synthBuf, base + 2 * b,
                        RealArray.sub (denseBuf, base + 2 * b) * scale);
                      RealArray.update (synthBuf, base + 2 * b + 1,
                        RealArray.sub (denseBuf, base + 2 * b + 1) * scale);
                      lp (b + 1)
                    end
              in
                lp 0;
                normSynth (idx + 1)
              end
          val () = normSynth 0
        in
          (kStart, kEnd, ds, stepFac, hopOct, nFft, synthBuf, plan, sc)
        end
      val octSynth = List.tabulate (nOctaves, buildOctSynth)

      fun runBatch b =
        if b >= batchCount then ()
        else
          let
            val cBase = b * nBins * numFrames
            val outBase = b * outLen
            val accOut = RealArray.array (outLen, 0.0)

            fun synthOct (kStart, kEnd, ds, stepFac, hopOct, nFft, synthBuf, plan, sc) =
              let
                val count = kEnd - kStart
                val lenOct = (outLen + stepFac - 1) div stepFac
                val halfN = nFft div 2
                val olaArr = RealArray.array (lenOct, 0.0)
                val specBuf = RealArray.array (2 * nFft, 0.0)

                fun frameLoop m =
                  if m >= numFrames then ()
                  else
                    let
                      val () = zeroReals (specBuf, 0, 2 * nFft)
                      fun addKer idx =
                        if idx >= count then ()
                        else
                          let
                            val kBin = kStart + idx
                            val cIdx = 2 * (cBase + kBin * numFrames + m)
                            val cr = RealVector.sub (cVec, cIdx)
                            val ci = RealVector.sub (cVec, cIdx + 1)
                            val sBase = idx * 2 * nFft
                            fun lpB bb =
                              if bb >= nFft then ()
                              else
                                let
                                  val sr = RealArray.sub (synthBuf, sBase + 2 * bb)
                                  val si = RealArray.sub (synthBuf, sBase + 2 * bb + 1)
                                  val pr = cr * sr - ci * si
                                  val pi = cr * si + ci * sr
                                in
                                  RealArray.update (specBuf, 2 * bb, RealArray.sub (specBuf, 2 * bb) + pr);
                                  RealArray.update (specBuf, 2 * bb + 1, RealArray.sub (specBuf, 2 * bb + 1) + pi);
                                  lpB (bb + 1)
                                end
                          in
                            lpB 0;
                            addKer (idx + 1)
                          end
                      val () = addKer 0
                      val () = FftPlan.execC128InPlace (plan, sc) {forward = false, norm = FftPlan.Backward} specBuf
                      val centerPos = m * hopOct
                      fun ola i =
                        if i >= nFft then ()
                        else
                          let val pos = centerPos + i - halfN
                          in
                            if pos >= 0 andalso pos < lenOct then
                              let val re = 2.0 * RealArray.sub (specBuf, 2 * i)
                              in RealArray.update (olaArr, pos, RealArray.sub (olaArr, pos) + re) end
                            else ();
                            ola (i + 1)
                          end
                    in
                      ola 0;
                      frameLoop (m + 1)
                    end
                val () = frameLoop 0

                (* Upsample ds times back to base rate *)
                fun upLoop (step, vec, curLen) =
                  if step <= 0 then vec
                  else
                    let
                      val nextStep = step - 1
                      val nextDiv = pow2Int nextStep
                      val targetLen = (outLen + nextDiv - 1) div nextDiv
                    in
                      upLoop (nextStep, upsample2 (vec, curLen, targetLen, sqrt2), targetLen)
                    end
                val fullOctVec = upLoop (ds, RealArray.vector olaArr, lenOct)
                fun addToOut i =
                  if i >= outLen then ()
                  else (
                    RealArray.update (accOut, i, RealArray.sub (accOut, i) + RealVector.sub (fullOctVec, i));
                    addToOut (i + 1)
                  )
              in
                addToOut 0
              end
            val () = List.app synthOct octSynth
            fun saveOut i =
              if i >= outLen then ()
              else (
                RealArray.update (outArr, outBase + i, RealArray.sub (accOut, i));
                saveOut (i + 1)
              )
          in
            saveOut 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun icqt (opts : cqt_opts) (c : Tensor.c128) : Tensor.f64 =
    icqtWithLength (opts, NONE) c

  (* ---- Mel Filterbanks, MFCC & Savitzky-Golay Delta ---- *)

  val slaneyFSp : real = 200.0 / 3.0
  val slaneyMinLogHz : real = 1000.0
  val slaneyMinLogMel : real = 1000.0 / (200.0 / 3.0)
  val slaneyLogStep : real = Math.ln 6.4 / 27.0

  fun hzToMel (scale : mel_scale) (hz : real) : real =
    let
      val ctx = "Stft.hzToMel"
      val () = checkFiniteReal (ctx, "hz", hz)
      val () =
        if hz < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "frequency must be non-negative")
        else ()
    in
      case scale of
        Htk => 2595.0 * Math.log10 (1.0 + hz / 700.0)
      | Slaney =>
          if hz >= slaneyMinLogHz then
            slaneyMinLogMel + Math.ln (hz / slaneyMinLogHz) / slaneyLogStep
          else
            hz / slaneyFSp
    end

  fun melToHz (scale : mel_scale) (mel : real) : real =
    let
      val ctx = "Stft.melToHz"
      val () = checkFiniteReal (ctx, "mel", mel)
      val () =
        if mel < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "mel value must be non-negative")
        else ()
    in
      case scale of
        Htk => 700.0 * (Math.pow (10.0, mel / 2595.0) - 1.0)
      | Slaney =>
          if mel >= slaneyMinLogMel then
            slaneyMinLogHz * Math.exp (slaneyLogStep * (mel - slaneyMinLogMel))
          else
            slaneyFSp * mel
    end

  fun melFilterbank (opts : mel_filterbank_opts) : Tensor.f64 =
    let
      val ctx = "Stft.melFilterbank"
      val fs = #fs opts
      val nFft = #nFft opts
      val nMels = #nMels opts
      val fmin = #fmin opts
      val fmax = case #fmax opts of SOME fm => fm | NONE => 0.5 * fs
      val () = checkFiniteReal (ctx, "fs", fs)
      val () = checkFiniteReal (ctx, "fmin", fmin)
      val () = checkFiniteReal (ctx, "fmax", fmax)
      val () =
        if fs <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "fs must be positive")
        else if nFft <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "nFft must be positive")
        else if nMels <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx, "nMels must be positive")
        else if fmin < 0.0 orelse fmin >= fmax orelse fmax > 0.5 * fs then
          FftError.fail (FftError.InvalidArgument, ctx,
            "frequencies must satisfy 0 <= fmin < fmax <= fs / 2")
        else ()
      val nBins = nFft div 2 + 1
      val _ = checkOutElemsLim (ctx, FftError.defaultLimits, [nMels, nBins], 1)

      val scale = #scale opts
      val melMin = hzToMel scale fmin
      val melMax = hzToMel scale fmax
      val nPts = nMels + 2
      val melFreqs = RealVector.tabulate (nPts, fn i =>
        let val frac = Real.fromInt i / Real.fromInt (nPts - 1)
        in melToHz scale (melMin + frac * (melMax - melMin)) end)
      val fftFreqs = RealVector.tabulate (nBins, fn k =>
        Real.fromInt k * fs / Real.fromInt nFft)

      val outArr = RealArray.array (nMels * nBins, 0.0)
      fun fillMel m =
        if m >= nMels then ()
        else
          let
            val fLo = RealVector.sub (melFreqs, m)
            val fMid = RealVector.sub (melFreqs, m + 1)
            val fHi = RealVector.sub (melFreqs, m + 2)
            val dLo = fMid - fLo
            val dHi = fHi - fMid
            val en =
              case #norm opts of
                MelNormNone => 1.0
              | MelNormSlaney =>
                  if fHi > fLo then 2.0 / (fHi - fLo) else 1.0
            val rowBase = m * nBins
            fun fillBin k =
              if k >= nBins then ()
              else
                let
                  val fk = RealVector.sub (fftFreqs, k)
                  val lower = if dLo > 0.0 then (fk - fLo) / dLo else 0.0
                  val upper = if dHi > 0.0 then (fHi - fk) / dHi else 0.0
                  val w = Real.max (0.0, Real.min (lower, upper)) * en
                in
                  RealArray.update (outArr, rowBase + k, w);
                  fillBin (k + 1)
                end
          in
            fillBin 0;
            fillMel (m + 1)
          end
      val () = fillMel 0
    in
      Tensor.fromRealVector ([nMels, nBins], RealArray.vector outArr)
    end

  fun melSpectrogram (opts : mel_spectrogram_opts) (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Stft.melSpectrogram"
      val stOpts = #stft opts
      val power = #power opts
      val () = checkFiniteReal (ctx, "power", power)
      val () =
        if not (#onesided stOpts) then
          FftError.fail (FftError.InvalidArgument, ctx,
            "melSpectrogram requires onesided = true in stft options")
        else if power <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "power exponent must be positive")
        else ()
      val fb = melFilterbank {
        fs = #fs opts,
        nFft = #nFft stOpts,
        nMels = #nMels opts,
        fmin = #fmin opts,
        fmax = #fmax opts,
        scale = #scale opts,
        norm = #norm opts
      }
      val (specC, nBins, numFrames, _) = stftCore (ctx, stOpts, x, false)
      val specShp = Tensor.shape specC
      val (batchDims, batchCount) = splitBatchShape (specShp, 2)
      val nMels = #nMels opts
      val outShp = batchDims @ [nMels, numFrames]
      val lim = #limits stOpts
      val _ = checkOutElemsLim (ctx, lim, outShp, 1)

      val zVec = Tensor.toComplex128RealVector specC
      val fbVec = Tensor.toRealVector fb
      val magPow = RealArray.array (nBins * numFrames, 0.0)
      val outArr = RealArray.array (batchCount * nMels * numFrames, 0.0)
      val isPow2 = Real.== (power, 2.0)
      val isPow1 = Real.== (power, 1.0)

      fun runBatch b =
        if b >= batchCount then ()
        else
          let
            val zBase = b * nBins * numFrames
            val outBase = b * nMels * numFrames
            fun fillMag i =
              if i >= nBins * numFrames then ()
              else
                let
                  val idx2 = 2 * (zBase + i)
                  val re = RealVector.sub (zVec, idx2)
                  val im = RealVector.sub (zVec, idx2 + 1)
                  val v =
                    if isPow2 then re * re + im * im
                    else if isPow1 then Special.hypot (re, im)
                    else Math.pow (Special.hypot (re, im), power)
                in
                  RealArray.update (magPow, i, v);
                  fillMag (i + 1)
                end
            val () = fillMag 0
            fun mulMel m =
              if m >= nMels then ()
              else
                let
                  val fbBase = m * nBins
                  val dstBase = outBase + m * numFrames
                  fun lpF f =
                    if f >= numFrames then ()
                    else
                      let
                        fun dot (k, acc) =
                          if k >= nBins then acc
                          else dot (k + 1, acc + RealVector.sub (fbVec, fbBase + k)
                                                 * RealArray.sub (magPow, k * numFrames + f))
                      in
                        RealArray.update (outArr, dstBase + f, dot (0, 0.0));
                        lpF (f + 1)
                      end
                in
                  lpF 0;
                  mulMel (m + 1)
                end
          in
            mulMel 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  fun mfcc (opts : mfcc_opts) (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Stft.mfcc"
      val melOpts = #mel opts
      val nMels = #nMels melOpts
      val nMfcc = #nMfcc opts
      val lifter = #lifter opts
      val amin = #amin opts
      val () = checkFiniteReal (ctx, "lifter", lifter)
      val () = checkFiniteReal (ctx, "amin", amin)
      val () =
        if nMfcc <= 0 orelse nMfcc > nMels then
          FftError.fail (FftError.InvalidArgument, ctx,
            "nMfcc must satisfy 1 <= nMfcc <= nMels")
        else if lifter < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "lifter must be non-negative")
        else if amin <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "amin must be positive")
        else ()
      val () =
        case #topDb opts of
          NONE => ()
        | SOME td => (
            checkFiniteReal (ctx, "topDb", td);
            if td < 0.0 then
              FftError.fail (FftError.InvalidArgument, ctx, "topDb must be non-negative")
            else ()
          )
      val mSpec = melSpectrogram melOpts x
      val mShp = Tensor.shape mSpec
      val (batchDims, batchCount) = splitBatchShape (mShp, 2)
      val numFrames = List.last mShp
      val mVec = Tensor.toRealVector mSpec
      val tenOverLn10 = 10.0 / ln10
      val totalMel = batchCount * nMels * numFrames
      val logArr = RealArray.array (totalMel, 0.0)
      val maxDbRef = ref Real.negInf
      fun toDb i =
        if i >= totalMel then ()
        else
          let
            val p = RealVector.sub (mVec, i)
            val db = tenOverLn10 * Math.ln (if p < amin then amin else p)
          in
            RealArray.update (logArr, i, db);
            if db > !maxDbRef then maxDbRef := db else ();
            toDb (i + 1)
          end
      val () = toDb 0
      val () =
        case #topDb opts of
          NONE => ()
        | SOME td =>
            if Real.isFinite (!maxDbRef) then
              let
                val floorDb = !maxDbRef - td
                fun clamp i =
                  if i >= totalMel then ()
                  else (
                    if RealArray.sub (logArr, i) < floorDb then
                      RealArray.update (logArr, i, floorDb)
                    else ();
                    clamp (i + 1)
                  )
              in clamp 0 end
            else ()
      val logT = Tensor.fromRealVector (mShp, RealArray.vector logArr)
      val dctT = Dct.dctOpts {
        kind = Dct.Type2,
        n = NONE,
        axis = ~2,
        norm = #dctNorm opts,
        limits = #limits (#stft melOpts)
      } logT
      val dctVec = Tensor.toRealVector dctT
      val outShp = batchDims @ [nMfcc, numFrames]
      val outArr = RealArray.array (batchCount * nMfcc * numFrames, 0.0)
      val useLifter = lifter > 0.0
      val liftWeights = RealVector.tabulate (nMfcc, fn n =>
        if useLifter then 1.0 + 0.5 * lifter * Math.sin (Math.pi * Real.fromInt (n + 1) / lifter)
        else 1.0)
      fun copySlice b =
        if b >= batchCount then ()
        else
          let
            val srcBase = b * nMels * numFrames
            val dstBase = b * nMfcc * numFrames
            fun row c =
              if c >= nMfcc then ()
              else
                let
                  val w = RealVector.sub (liftWeights, c)
                  val sOff = srcBase + c * numFrames
                  val dOff = dstBase + c * numFrames
                  fun col f =
                    if f >= numFrames then ()
                    else (
                      RealArray.update (outArr, dOff + f, w * RealVector.sub (dctVec, sOff + f));
                      col (f + 1)
                    )
                in
                  col 0;
                  row (c + 1)
                end
          in
            row 0;
            copySlice (b + 1)
          end
      val () = copySlice 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  (* ---- Savitzky-Golay Frame Derivatives (`delta`) ---- *)

  fun factorialReal (k : int) : real =
    let
      fun lp (i, acc) = if i > k then acc else lp (i + 1, acc * Real.fromInt i)
    in lp (2, 1.0) end

  (* Savitzky-Golay filter weights of length `width` and polynomial order `polyOrder = order` evaluated at `evalPos` *)
  fun savgolWeightsAt (width : int, polyOrder : int, derivOrder : int, evalPos : real) : RealVector.vector =
    let
      val half = (width - 1) div 2
      val p = polyOrder + 1
      (* Vandermonde matrix A (width x p), A[i, j] = t_i^j *)
      val aMat = RealArray.array (width * p, 0.0)
      fun fillA i =
        if i >= width then ()
        else
          let
            val t = Real.fromInt (i - half)
            fun fillJ (j, powVal) =
              if j >= p then ()
              else (
                RealArray.update (aMat, i * p + j, powVal);
                fillJ (j + 1, powVal * t)
              )
          in
            fillJ (0, 1.0);
            fillA (i + 1)
          end
      val () = fillA 0
      (* Normal equations (A^T A) c = e(evalPos, derivOrder) *)
      val ata = RealArray.array (p * p, 0.0)
      fun fillGram r =
        if r >= p then ()
        else
          let
            fun fillC c =
              if c >= p then ()
              else
                let
                  fun sumI (i, acc) =
                    if i >= width then acc
                    else sumI (i + 1, acc + RealArray.sub (aMat, i * p + r) * RealArray.sub (aMat, i * p + c))
                in
                  RealArray.update (ata, r * p + c, sumI (0, 0.0));
                  fillC (c + 1)
                end
          in
            fillC 0;
            fillGram (r + 1)
          end
      val () = fillGram 0
      val rhs = RealArray.array (p, 0.0)
      fun fillRhs j =
        if j < derivOrder then (RealArray.update (rhs, j, 0.0); fillRhs (j + 1))
        else if j >= p then ()
        else
          let
            (* d^derivOrder / dt^derivOrder (t^j) at evalPos = (j! / (j - derivOrder)!) * evalPos^(j - derivOrder) *)
            val coeff = factorialReal j / factorialReal (j - derivOrder)
            val v = if j = derivOrder then coeff else coeff * Math.pow (evalPos, Real.fromInt (j - derivOrder))
          in
            RealArray.update (rhs, j, v);
            fillRhs (j + 1)
          end
      val () = fillRhs 0
      val ataTen = Tensor.fromRealVector ([p, p], RealArray.vector ata)
      val rhsTen = Tensor.fromRealVector ([p], RealArray.vector rhs)
      val cVec = Tensor.toRealVector (Lapack.solve (ataTen, rhsTen))
      (* Weight for sample i is sum_j A[i, j] * c[j] *)
      val wArr = RealArray.array (width, 0.0)
      fun fillW i =
        if i >= width then ()
        else
          let
            fun sumJ (j, acc) =
              if j >= p then acc
              else sumJ (j + 1, acc + RealArray.sub (aMat, i * p + j) * RealVector.sub (cVec, j))
          in
            RealArray.update (wArr, i, sumJ (0, 0.0));
            fillW (i + 1)
          end
      val () = fillW 0
    in
      RealArray.vector wArr
    end

  fun delta (opts : delta_opts) (feat : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Stft.delta"
      val width = #width opts
      val order = #order opts
      val rk = Tensor.rank feat
      val () =
        if rk < 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "delta requires rank >= 1, got rank 0")
        else if width < 3 orelse width mod 2 = 0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "width must be an odd integer >= 3, got " ^ Int.toString width)
        else if order < 1 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "order must be >= 1, got " ^ Int.toString order)
        else if order >= width then
          FftError.fail (FftError.InvalidArgument, ctx,
            "order (" ^ Int.toString order ^ ") must be < width (" ^ Int.toString width ^ ")")
        else if not (Real.isFinite (factorialReal order)) then
          FftError.fail (FftError.InvalidArgument, ctx,
            "order (" ^ Int.toString order ^ ") exceeds finite floating-point factorial range")
        else ()
      val pInf = IntInf.fromInt (order + 1)
      val workElemsInf = IntInf.* (IntInf.fromInt width, pInf)
      val _ = checkCountAndRealsLim (ctx, FftError.defaultLimits, workElemsInf, 1)
      val () =
        if IntInf.> (IntInf.* (IntInf.fromInt 8, workElemsInf), #maxPlanBytes FftError.defaultLimits) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "Savitzky-Golay Vandermonde matrix exceeds maxPlanBytes")
        else ()
      val ax = FftUtil.normalizeAxis (ctx, rk, #axis opts)
      val shp = Tensor.shape feat
      val axisLen = List.nth (shp, ax)
      val () =
        if axisLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "axis length must be positive, got " ^ Int.toString axisLen)
        else ()
      val fVec = Tensor.toRealVector feat
      val () = checkFiniteVec (ctx, "features", fVec)

      val half = (width - 1) div 2
      val centerWeights = savgolWeightsAt (width, order, order, 0.0)
      val leftInterpWeights =
        if axisLen >= width then
          SOME (Vector.tabulate (half, fn i =>
            savgolWeightsAt (width, order, order, Real.fromInt (i - half))))
        else NONE
      val rightInterpWeights =
        if axisLen >= width then
          SOME (Vector.tabulate (half, fn i =>
            savgolWeightsAt (width, order, order, Real.fromInt (i + 1))))
        else NONE

      val outerCount = List.foldl (op *) 1 (List.take (shp, ax))
      val innerCount = List.foldl (op *) 1 (List.drop (shp, ax + 1))
      val totalElems = outerCount * axisLen * innerCount
      val outArr = RealArray.array (totalElems, 0.0)

      fun readLane (base : int, t : int) : real =
        let val tc = if t < 0 then 0 else if t >= axisLen then axisLen - 1 else t
        in RealVector.sub (fVec, base + tc * innerCount) end

      fun processOuter oIdx =
        if oIdx >= outerCount then ()
        else
          let
            fun processInner iIdx =
              if iIdx >= innerCount then ()
              else
                let
                  val base = oIdx * axisLen * innerCount + iIdx
                  fun lpT t =
                    if t >= axisLen then ()
                    else
                      let
                        val v =
                          case (leftInterpWeights, rightInterpWeights) of
                            (SOME lw, SOME rw) =>
                              if t < half then
                                let
                                  val w = Vector.sub (lw, t)
                                  fun dot (j, acc) =
                                    if j >= width then acc
                                    else dot (j + 1, acc + RealVector.sub (w, j) * readLane (base, j))
                                in dot (0, 0.0) end
                              else if t >= axisLen - half then
                                let
                                  val w = Vector.sub (rw, t - (axisLen - half))
                                  val startT = axisLen - width
                                  fun dot (j, acc) =
                                    if j >= width then acc
                                    else dot (j + 1, acc + RealVector.sub (w, j) * readLane (base, startT + j))
                                in dot (0, 0.0) end
                              else
                                let
                                  fun dot (j, acc) =
                                    if j >= width then acc
                                    else dot (j + 1, acc + RealVector.sub (centerWeights, j)
                                                           * readLane (base, t + j - half))
                                in dot (0, 0.0) end
                          | _ =>
                              let
                                fun dot (j, acc) =
                                  if j >= width then acc
                                  else dot (j + 1, acc + RealVector.sub (centerWeights, j)
                                                         * readLane (base, t + j - half))
                              in dot (0, 0.0) end
                      in
                        RealArray.update (outArr, base + t * innerCount, v);
                        lpT (t + 1)
                      end
                in
                  lpT 0;
                  processInner (iIdx + 1)
                end
          in
            processInner 0;
            processOuter (oIdx + 1)
          end
      val () = processOuter 0
    in
      Tensor.fromRealVector (shp, RealArray.vector outArr)
    end
end
