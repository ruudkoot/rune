(* Acoustic DSP transforms, Whisper-exact log-Mel spectrograms, MFCCs, YIN F0
   pitch tracking, and Levinson-Durbin LPC/formant estimation backed by `lib/fft`.

   Implements: SPEECH_FEATURE *)
structure SpeechFeature :> SPEECH_FEATURE =
struct
  datatype window_kind =
      Hann
    | Hamming
    | Blackman
    | Povey
    | Rect

  datatype mel_scale =
      Slaney
    | Htk

  val twoPi = 2.0 * Math.pi

  fun failAudio msg = SpeechError.fail (SpeechError.AudioFormat, msg)

  fun mapFftExn (f : unit -> 'a) : 'a =
    f ()
    handle FftError.FftError {code = FftError.LimitExceeded, message, ...} =>
             SpeechError.fail (SpeechError.LimitExceeded, message)
         | FftError.FftError {message, ...} =>
             failAudio message

  fun toSpectralWindow (kind : window_kind) : SpectralWindow.window_kind =
    case kind of
      Hann => SpectralWindow.Hann
    | Hamming => SpectralWindow.Hamming
    | Blackman => SpectralWindow.Blackman
    | Povey => SpectralWindow.Povey
    | Rect => SpectralWindow.Boxcar

  fun toMelScale (scale : mel_scale) : Stft.mel_scale * Stft.mel_norm =
    case scale of
      Slaney => (Stft.Slaney, Stft.MelNormSlaney)
    | Htk => (Stft.Htk, Stft.MelNormNone)

  fun toFftLimits (lim : SpeechLimits.t) : FftLimits.t = {
    maxElements = IntInf.fromInt (#maxAudioFrames lim),
    maxPlanBytes = #maxPlanBytes FftLimits.default,
    maxRank = #maxRank FftLimits.default,
    maxNufftGrid = #maxNufftGrid FftLimits.default,
    maxSegments = Int.max (#maxSegments FftLimits.default, #maxAudioFrames lim),
    maxWaveletLevel = #maxWaveletLevel FftLimits.default
  }

  (* ---- Window Generation (delegated to SpectralWindow) ---- *)

  fun window (kind : window_kind, n : int) : real vector =
    let
      val () =
        if n <= 0 then failAudio ("window length must be positive, got " ^ Int.toString n)
        else SpeechLimits.checkCap ("fftSize", #maxFftSize SpeechLimits.default, n)
      val wT = mapFftExn (fn () =>
        SpectralWindow.window (toSpectralWindow kind, n, SpectralWindow.Periodic))
      val rv = Tensor.toRealVector wT
    in
      Vector.tabulate (n, fn i => RealVector.sub (rv, i))
    end

  (* ---- Mel Filterbank (delegated to Stft.melFilterbank) ---- *)

  fun melFilterbank {nFft : int, nMels : int, sampleRate : int,
                     fmin : real, fmax : real, scale : mel_scale} : real Tensor.t =
    let
      val () =
        if nFft <= 0 then failAudio "melFilterbank: nFft must be positive"
        else SpeechLimits.checkCap ("fftSize", #maxFftSize SpeechLimits.default, nFft)
      val () =
        if nMels <= 0 orelse nMels > 1024 then
          failAudio ("melFilterbank: nMels must be in 1..1024, got " ^ Int.toString nMels)
        else ()
      val () =
        if sampleRate <= 0 then failAudio "melFilterbank: sampleRate must be positive"
        else SpeechLimits.checkCap ("sampleRate", #maxSampleRate SpeechLimits.default, sampleRate)
      val nyquist = Real.fromInt sampleRate * 0.5
      val () =
        if not (Real.isFinite fmin) orelse not (Real.isFinite fmax)
           orelse fmin < 0.0 orelse fmin >= fmax orelse fmax > nyquist + 1.0e~6 then
          failAudio "melFilterbank: invalid [fmin, fmax] bounds"
        else ()
      val fmaxClamped = Real.min (fmax, nyquist)
      val (sc, nm) = toMelScale scale
    in
      mapFftExn (fn () =>
        Stft.melFilterbank {
          fs = Real.fromInt sampleRate,
          nFft = nFft,
          nMels = nMels,
          fmin = fmin,
          fmax = SOME fmaxClamped,
          scale = sc,
          norm = nm
        })
    end

  (* ---- Audio Extraction & Reflect Padding ---- *)

  fun checkAudioLimits (lim : SpeechLimits.t, a : Audio.t) : unit =
    (SpeechLimits.checkCap ("sampleRate", #maxSampleRate lim, Audio.sampleRate a);
     SpeechLimits.checkCap ("audioFrames", #maxAudioFrames lim, Audio.frameCount a))

  fun extractMono (a : Audio.t) : RealVector.vector =
    let
      val mono =
        if Audio.channelCount a = 1 then a
        else AudioConvert.toMono a
      val n = Audio.frameCount mono
    in
      if n = 0 then RealVector.fromList []
      else if Audio.sampleFormat mono = Audio.F32 andalso Audio.isCompact mono then
        let
          val bytes = #bytes (Audio.rawBytes mono)
        in
          RealVector.tabulate (n, fn i => BinaryFloat.getF32LE (bytes, i * 4))
        end
      else if Audio.sampleFormat mono = Audio.F64 andalso Audio.isCompact mono then
        let
          val bytes = #bytes (Audio.rawBytes mono)
        in
          RealVector.tabulate (n, fn i => BinaryFloat.getF64LE (bytes, i * 8))
        end
      else
        RealVector.tabulate (n, fn i => Audio.getSampleF64 (mono, i, 0))
    end

  fun reflectIndex (n : int, idx : int) : int =
    if n <= 1 then 0
    else
      let
        val period = 2 * (n - 1)
        val m = idx mod period
        val r = if m < 0 then m + period else m
      in
        if r < n then r else period - r
      end

  fun reflectPad (samples : RealVector.vector, pad : int) : RealVector.vector =
    let
      val n = RealVector.length samples
    in
      if n = 0 orelse pad <= 0 then samples
      else
        RealVector.tabulate (n + 2 * pad, fn i =>
          let
            val src = i - pad
          in
            if src >= 0 andalso src < n then RealVector.sub (samples, src)
            else RealVector.sub (samples, reflectIndex (n, src))
          end)
    end

  (* ---- STFT / ISTFT / Griffin-Lim (delegated to lib/fft Stft) ---- *)

  fun makeStftOpts (lim : SpeechLimits.t, nFft : int, hopLength : int,
                    winLength : int, wKind : window_kind) : Stft.stft_opts =
    {
      nFft = nFft,
      hopLength = hopLength,
      winLength = SOME winLength,
      window = toSpectralWindow wKind,
      windowSym = SpectralWindow.Periodic,
      center = false,
      padMode = Stft.Reflect,
      onesided = true,
      limits = toFftLimits lim
    }

  fun validateStftParams (lim : SpeechLimits.t, nFft : int, hopLength : int, winLength : int) : unit =
    (if nFft <= 0 then failAudio "stft: nFft must be positive"
     else SpeechLimits.checkCap ("fftSize", #maxFftSize lim, nFft);
     if hopLength <= 0 then failAudio "stft: hopLength must be positive"
     else if winLength <= 0 orelse winLength > nFft then
       failAudio ("winLength (" ^ Int.toString winLength ^ ") must satisfy 1 <= winLength <= nFft (" ^ Int.toString nFft ^ ")")
     else ())

  fun stftWithLimits (lim : SpeechLimits.t)
      ({nFft : int, hopLength : int, winLength : int, window : window_kind, center : bool})
      (a : Audio.t) : TensorDtype.complex128 Tensor.t =
    let
      val () = SpeechLimits.validate lim
      val () = checkAudioLimits (lim, a)
      val () = validateStftParams (lim, nFft, hopLength, winLength)
      val samples = extractMono a
      val padded = if center then reflectPad (samples, nFft div 2) else samples
      val paddedLen = RealVector.length padded
      val nFreqs = nFft div 2 + 1
    in
      if paddedLen < nFft then
        Tensor.zeros TensorDtype.c128 [nFreqs, 0]
      else
        let
          val nFrames = 1 + (paddedLen - nFft) div hopLength
          val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames lim),
            IntInf.* (IntInf.fromInt nFreqs, IntInf.fromInt nFrames))
          val opts = makeStftOpts (lim, nFft, hopLength, winLength, window)
        in
          mapFftExn (fn () => Stft.stft opts (Tensor.fromRealVector ([paddedLen], padded)))
        end
    end

  fun stft cfg a = stftWithLimits SpeechLimits.default cfg a

  fun samplesToAudio (sampleRate : int, samples : RealVector.vector) : Audio.t =
    let
      val () =
        if sampleRate <= 0 then failAudio "sampleRate must be positive"
        else SpeechLimits.checkCap ("sampleRate", #maxSampleRate SpeechLimits.default, sampleRate)
      val n = RealVector.length samples
      val bytes = Word8Array.array (n * 4, 0w0)
      fun fill i =
        if i >= n then ()
        else
          (BinaryFloat.setF32LE (bytes, i * 4, RealVector.sub (samples, i));
           fill (i + 1))
      val () = fill 0
    in
      Audio.fromBytes {
        frames = n,
        sampleRate = sampleRate,
        format = Audio.F32,
        layout = Audio.Mono,
        packing = Audio.Interleaved,
        bytes = Word8Array.vector bytes
      }
    end

  fun istft {hopLength : int, winLength : int, window : window_kind, sampleRate : int, center : bool}
      (spec : TensorDtype.complex128 Tensor.t) : Audio.t =
    let
      val () =
        if sampleRate <= 0 then failAudio "istft: sampleRate must be positive"
        else SpeechLimits.checkCap ("sampleRate", #maxSampleRate SpeechLimits.default, sampleRate)
      val (nFreqs, nFrames) =
        case Tensor.shape spec of
          [nf, nt] => (nf, nt)
        | _ => failAudio "istft: expected 2-D spectrogram [nFreqs, nFrames]"
      val () = if nFreqs < 2 then failAudio "istft: frequency bin count must be >= 2" else ()
      val nFft = 2 * (nFreqs - 1)
      val () = SpeechLimits.checkCap ("fftSize", #maxFftSize SpeechLimits.default, nFft)
      val () =
        if hopLength <= 0 then failAudio "istft: hopLength must be positive"
        else if winLength <= 0 orelse winLength > nFft then
          failAudio ("winLength (" ^ Int.toString winLength ^ ") must satisfy 1 <= winLength <= nFft (" ^ Int.toString nFft ^ ")")
        else ()
    in
      if nFrames = 0 then samplesToAudio (sampleRate, RealVector.fromList [])
      else
        let
          val fullLenInf = IntInf.+ (IntInf.fromInt nFft,
            IntInf.* (IntInf.fromInt (nFrames - 1), IntInf.fromInt hopLength))
          val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default), fullLenInf)
          val opts : Stft.istft_opts = {
            nFft = nFft,
            hopLength = hopLength,
            winLength = SOME winLength,
            window = toSpectralWindow window,
            windowSym = SpectralWindow.Periodic,
            center = center,
            onesided = true,
            length = NONE,
            nolaTol = 1.0e~11,
            limits = toFftLimits SpeechLimits.default
          }
          val wavT = mapFftExn (fn () => Stft.istft opts spec)
        in
          samplesToAudio (sampleRate, Tensor.toRealVector wavT)
        end
    end

  fun griffinLim {nIter : int, hopLength : int, winLength : int, window : window_kind,
                  sampleRate : int, seed : Word64.word}
      (mag : real Tensor.t) : Audio.t =
    let
      val () =
        if nIter <= 0 then failAudio "griffinLim: nIter must be positive"
        else SpeechLimits.checkCap ("decodeTokens", #maxDecodeTokens SpeechLimits.default, nIter)
      val () =
        if sampleRate <= 0 then failAudio "griffinLim: sampleRate must be positive"
        else SpeechLimits.checkCap ("sampleRate", #maxSampleRate SpeechLimits.default, sampleRate)
      val (nFreqs, nFrames) =
        case Tensor.shape mag of
          [nf, nt] => (nf, nt)
        | _ => failAudio "griffinLim: expected 2-D magnitude spectrogram [nFreqs, nFrames]"
      val () = if nFreqs < 2 then failAudio "griffinLim: nFreqs must be >= 2" else ()
      val nFft = 2 * (nFreqs - 1)
      val () = SpeechLimits.checkCap ("fftSize", #maxFftSize SpeechLimits.default, nFft)
      val () =
        if hopLength <= 0 then failAudio "griffinLim: hopLength must be positive"
        else if winLength <= 0 orelse winLength > nFft then
          failAudio ("winLength (" ^ Int.toString winLength ^ ") must satisfy 1 <= winLength <= nFft (" ^ Int.toString nFft ^ ")")
        else ()
      val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default),
        IntInf.* (IntInf.fromInt nFreqs, IntInf.fromInt nFrames))
    in
      if nFrames = 0 then samplesToAudio (sampleRate, RealVector.fromList [])
      else
        let
          val fullLenInf = IntInf.+ (IntInf.fromInt nFft,
            IntInf.* (IntInf.fromInt (nFrames - 1), IntInf.fromInt hopLength))
          val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default), fullLenInf)
          val nonNegMag = Tensor.maximum (mag, Tensor.zerosLike mag)
          val glOpts : Stft.griffin_lim_opts = {
            stft = {
              nFft = nFft,
              hopLength = hopLength,
              winLength = SOME winLength,
              window = toSpectralWindow window,
              windowSym = SpectralWindow.Periodic,
              center = true,
              padMode = Stft.Reflect,
              onesided = true,
              limits = toFftLimits SpeechLimits.default
            },
            nIter = nIter,
            momentum = 0.99,
            seed = SOME seed,
            length = NONE,
            nolaTol = 1.0e~11
          }
          val wavT = mapFftExn (fn () => Stft.griffinLim glOpts nonNegMag)
        in
          samplesToAudio (sampleRate, Tensor.toRealVector wavT)
        end
    end

  (* ---- Whisper-Exact Log-Mel Spectrogram (delegated to Stft.melSpectrogram) ---- *)

  fun whisperLogMelWithLimits (lim : SpeechLimits.t) {nMels : int} (a : Audio.t) : Real32.real Tensor.t =
    let
      val () = SpeechLimits.validate lim
      val () = checkAudioLimits (lim, a)
      val () =
        if nMels <= 0 orelse nMels > 1024 then
          failAudio ("whisperLogMel: nMels must be in 1..1024, got " ^ Int.toString nMels)
        else ()
      val nFft = 400
      val hopLength = 160
      val targetSamples = 480000
      val nFrames = 3000
      val pad = nFft div 2
      val () = SpeechLimits.checkCap ("fftSize", #maxFftSize lim, nFft)
      val () = SpeechLimits.checkCap ("audioFrames", #maxAudioFrames lim, targetSamples)

      val mono =
        if Audio.channelCount a = 1 then a
        else AudioConvert.toMono a
      val resampled =
        if Audio.frameCount mono = 0 orelse Audio.sampleRate mono = 16000 then mono
        else AudioResample.resample {targetRate = 16000, quality = AudioResample.highQuality} mono
      val rawSamples = extractMono resampled
      val nCopy = Int.min (targetSamples, RealVector.length rawSamples)

      (* Zero-pad/trim to 480,000 samples first, then reflect-pad by 200 on each side. *)
      val clipped = RealVector.tabulate (targetSamples, fn i =>
        if i < nCopy then RealVector.sub (rawSamples, i) else 0.0)
      val padded = reflectPad (clipped, pad)
      val paddedLen = RealVector.length padded

      val melOpts : Stft.mel_spectrogram_opts = {
        stft = makeStftOpts (lim, nFft, hopLength, nFft, Hann),
        fs = 16000.0,
        nMels = nMels,
        fmin = 0.0,
        fmax = SOME 8000.0,
        scale = Stft.Slaney,
        norm = Stft.MelNormSlaney,
        power = 2.0
      }
      val melSpec = mapFftExn (fn () =>
        Stft.melSpectrogram melOpts (Tensor.fromRealVector ([paddedLen], padded)))
      val rawCols = Tensor.dim (melSpec, 1)
      val melVec = Tensor.toRealVector melSpec

      val logMel = RealArray.array (nMels * nFrames, 0.0)
      val maxVal = ref ~1.0e30

      fun fillRow m =
        if m >= nMels then ()
        else
          let
            val srcOff = m * rawCols
            val dstOff = m * nFrames
            fun fillCol t =
              if t >= nFrames then ()
              else
                let
                  val energy = RealVector.sub (melVec, srcOff + t)
                  val clamped =
                    if not (Real.isFinite energy) orelse energy < 1.0e~10 then 1.0e~10
                    else energy
                  val lv = Math.log10 clamped
                in
                  if lv > !maxVal then maxVal := lv else ();
                  RealArray.update (logMel, dstOff + t, lv);
                  fillCol (t + 1)
                end
          in
            fillCol 0;
            fillRow (m + 1)
          end
      val () = fillRow 0

      val floorVal = !maxVal - 8.0
      val total = nMels * nFrames
      val bytes = Word8Array.array (total * 4, 0w0)
      fun packOut idx =
        if idx >= total then ()
        else
          let
            val v0 = RealArray.sub (logMel, idx)
            val v1 = if v0 < floorVal then floorVal else v0
            val v2 = (v1 + 4.0) * 0.25
          in
            BinaryFloat.setF32LE (bytes, idx * 4, v2);
            packOut (idx + 1)
          end
      val () = packOut 0
    in
      Tensor.fromBytes TensorDtype.f32 {
        shape = [nMels, nFrames],
        order = Tensor.COrder,
        bytes = Word8Array.vector bytes
      }
    end

  fun whisperLogMel cfg a = whisperLogMelWithLimits SpeechLimits.default cfg a

  (* ---- MFCC + Lifter + CMVN + Deltas (delegated to Stft.melSpectrogram & Dct) ---- *)

  fun computeDelta (rows : int, cols : int, src : RealArray.array, dst : RealArray.array) : unit =
    let
      val denom = 10.0 (* 2 * (1^2 + 2^2) *)
      fun clampCol c = if c < 0 then 0 else if c >= cols then cols - 1 else c
      fun rowLoop r =
        if r >= rows then ()
        else
          let
            val rowOff = r * cols
            fun colLoop t =
              if t >= cols then ()
              else
                let
                  val d1 = RealArray.sub (src, rowOff + clampCol (t + 1)) - RealArray.sub (src, rowOff + clampCol (t - 1))
                  val d2 = RealArray.sub (src, rowOff + clampCol (t + 2)) - RealArray.sub (src, rowOff + clampCol (t - 2))
                in
                  RealArray.update (dst, rowOff + t, (d1 + 2.0 * d2) / denom);
                  colLoop (t + 1)
                end
          in
            colLoop 0;
            rowLoop (r + 1)
          end
    in
      rowLoop 0
    end

  fun mfcc {nMels : int, nMfcc : int, nFft : int, hopLength : int, scale : mel_scale,
            lifter : real, deltas : bool, cmvn : bool} (a : Audio.t) : real Tensor.t =
    let
      val () = checkAudioLimits (SpeechLimits.default, a)
      val () = validateStftParams (SpeechLimits.default, nFft, hopLength, nFft)
      val () =
        if nMels <= 0 orelse nMels > 1024 then
          failAudio ("mfcc: nMels must be in 1..1024, got " ^ Int.toString nMels)
        else if nMfcc <= 0 orelse nMfcc > nMels then
          failAudio ("mfcc: nMfcc must satisfy 1 <= nMfcc <= nMels")
        else if not (Real.isFinite lifter) then
          failAudio "mfcc: lifter must be finite"
        else ()
      val samples = extractMono a
      val sr = Audio.sampleRate a
      val padded = reflectPad (samples, nFft div 2)
      val paddedLen = RealVector.length padded
      val nRowsOut = if deltas then 3 * nMfcc else nMfcc
    in
      if paddedLen < nFft then Tensor.zeros TensorDtype.f64 [nRowsOut, 0]
      else
        let
          val nFrames = 1 + (paddedLen - nFft) div hopLength
          val nFreqs = nFft div 2 + 1
          val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default),
            IntInf.* (IntInf.fromInt nFreqs, IntInf.fromInt nFrames))
          val (sc, nm) = toMelScale scale
          val melOpts : Stft.mel_spectrogram_opts = {
            stft = makeStftOpts (SpeechLimits.default, nFft, hopLength, nFft, Hann),
            fs = Real.fromInt sr,
            nMels = nMels,
            fmin = 0.0,
            fmax = SOME (Real.fromInt sr * 0.5),
            scale = sc,
            norm = nm,
            power = 2.0
          }
          val melEnergy = mapFftExn (fn () =>
            Stft.melSpectrogram melOpts (Tensor.fromRealVector ([paddedLen], padded)))
          val melVec = Tensor.toRealVector melEnergy
          val logMelVec = RealVector.tabulate (nMels * nFrames, fn idx =>
            let val e = RealVector.sub (melVec, idx)
            in Math.ln (if not (Real.isFinite e) orelse e < 1.0e~10 then 1.0e~10 else e) end)
          val logMelT = Tensor.fromRealVector ([nMels, nFrames], logMelVec)
          val dctT = mapFftExn (fn () =>
            Dct.dctOpts {
              kind = Dct.Type2,
              n = NONE,
              axis = ~2,
              norm = Dct.Ortho,
              limits = toFftLimits SpeechLimits.default
            } logMelT)
          val dctVec = Tensor.toRealVector dctT
          val liftVec =
            RealVector.tabulate (nMfcc, fn k =>
              if lifter > 0.0 then 1.0 + 0.5 * lifter * Math.sin (Math.pi * Real.fromInt k / lifter)
              else 1.0)
          val cep = RealArray.tabulate (nMfcc * nFrames, fn idx =>
            let
              val k = idx div nFrames
              val t = idx mod nFrames
            in
              RealVector.sub (dctVec, k * nFrames + t) * RealVector.sub (liftVec, k)
            end)

          val () =
            if cmvn then
              let
                val nfR = Real.fromInt nFrames
                fun normRow k =
                  if k >= nMfcc then ()
                  else
                    let
                      val rowOff = k * nFrames
                      fun sumLoop (t, acc) =
                        if t >= nFrames then acc
                        else sumLoop (t + 1, acc + RealArray.sub (cep, rowOff + t))
                      val mean = sumLoop (0, 0.0) / nfR
                      fun varLoop (t, acc) =
                        if t >= nFrames then acc
                        else
                          let val d = RealArray.sub (cep, rowOff + t) - mean
                          in varLoop (t + 1, acc + d * d) end
                      val std = Math.sqrt (varLoop (0, 0.0) / nfR)
                      val invStd = if std > 1.0e~12 then 1.0 / std else 1.0
                      fun applyNorm t =
                        if t >= nFrames then ()
                        else
                          (RealArray.update (cep, rowOff + t, (RealArray.sub (cep, rowOff + t) - mean) * invStd);
                           applyNorm (t + 1))
                    in
                      applyNorm 0;
                      normRow (k + 1)
                    end
              in
                normRow 0
              end
            else ()
        in
          if not deltas then
            Tensor.fromRealVector ([nMfcc, nFrames], RealArray.vector cep)
          else
            let
              val d1 = RealArray.array (nMfcc * nFrames, 0.0)
              val d2 = RealArray.array (nMfcc * nFrames, 0.0)
              val () = computeDelta (nMfcc, nFrames, cep, d1)
              val () = computeDelta (nMfcc, nFrames, d1, d2)
              val block = nMfcc * nFrames
              val full =
                RealVector.tabulate (3 * block, fn idx =>
                  if idx < block then RealArray.sub (cep, idx)
                  else if idx < 2 * block then RealArray.sub (d1, idx - block)
                  else RealArray.sub (d2, idx - 2 * block))
            in
              Tensor.fromRealVector ([3 * nMfcc, nFrames], full)
            end
        end
    end

  (* ---- YIN F0 Pitch Tracking ---- *)

  fun pitchYin {frameLength : int, hopLength : int, fmin : real, fmax : real, threshold : real}
      (a : Audio.t) : {f0Hz : real vector, voiced : bool vector} =
    let
      val () = checkAudioLimits (SpeechLimits.default, a)
      val sr = Audio.sampleRate a
      val srR = Real.fromInt sr
      val () =
        if frameLength < 4 orelse hopLength <= 0 then
          failAudio "pitchYin: frameLength must be >= 4 and hopLength > 0"
        else SpeechLimits.checkCap ("fftSize", #maxFftSize SpeechLimits.default, frameLength)
      val () =
        if not (Real.isFinite fmin) orelse not (Real.isFinite fmax)
           orelse fmin <= 0.0 orelse fmin >= fmax orelse fmax > srR * 0.5 then
          failAudio "pitchYin: invalid frequency bounds"
        else if not (Real.isFinite threshold) orelse threshold <= 0.0 orelse threshold >= 1.0 then
          failAudio "pitchYin: threshold must lie in (0, 1)"
        else ()
      val samples = extractMono a
      val nSamples = RealVector.length samples
      val halfW = frameLength div 2
      val halfWR = Real.fromInt halfW
      val rawTauMinR = srR / fmax
      val rawTauMaxR = srR / fmin
      val tauMin =
        if rawTauMinR >= halfWR then halfW
        else Int.max (1, Real.floor rawTauMinR)
      val tauMax =
        if rawTauMaxR >= Real.fromInt (halfW - 1) then halfW - 1
        else Int.min (halfW - 1, Real.ceil rawTauMaxR)
      val () =
        if tauMin >= tauMax then
          failAudio "pitchYin: frameLength too short for requested fmin/fmax range"
        else ()
    in
      if nSamples < frameLength then
        {f0Hz = Vector.fromList [], voiced = Vector.fromList []}
      else
        let
          val nFrames = 1 + (nSamples - frameLength) div hopLength
          val diff = RealArray.array (tauMax + 1, 0.0)
          val cmndf = RealArray.array (tauMax + 1, 1.0)
          val f0Arr = Array.array (nFrames, 0.0)
          val voicedArr = Array.array (nFrames, false)

          fun frameLoop t =
            if t >= nFrames then ()
            else
              let
                val start = t * hopLength
                fun scanFrame (j, sumS, sumSq, allFin) =
                  if j >= frameLength then (sumS, sumSq, allFin)
                  else
                    let val s = RealVector.sub (samples, start + j)
                    in
                      if not (Real.isFinite s) then (0.0, 0.0, false)
                      else if j < halfW then scanFrame (j + 1, sumS + s, sumSq + s * s, true)
                      else scanFrame (j + 1, sumS, sumSq, allFin)
                    end
                val (sumS, energy, allFin) = scanFrame (0, 0.0, 0.0, true)
                val meanS = sumS / halfWR
                fun acLoop (j, acc) =
                  if j >= halfW then acc
                  else
                    let val d = RealVector.sub (samples, start + j) - meanS
                    in acLoop (j + 1, acc + d * d) end
                val acEnergy = if allFin then acLoop (0, 0.0) else 0.0
              in
                if not allFin orelse not (Real.isFinite energy) orelse not (Real.isFinite acEnergy)
                   orelse energy < 1.0e~12 orelse acEnergy < 1.0e~12 then
                  (Array.update (f0Arr, t, 0.0);
                   Array.update (voicedArr, t, false))
                else
                  let
                    val () = RealArray.update (cmndf, 0, 1.0)
                    fun computeCmndf (tau, runSum) =
                      if tau > tauMax then ()
                      else
                        let
                          fun sumDiff (j, acc) =
                            if j >= halfW then acc
                            else
                              let
                                val d = RealVector.sub (samples, start + j) - RealVector.sub (samples, start + j + tau)
                              in
                                sumDiff (j + 1, acc + d * d)
                              end
                          val dv = sumDiff (0, 0.0)
                          val rs = runSum + dv
                          val cv =
                            if Real.isFinite rs andalso rs > 1.0e~18 then dv * Real.fromInt tau / rs
                            else 1.0
                        in
                          RealArray.update (diff, tau, dv);
                          RealArray.update (cmndf, tau, cv);
                          computeCmndf (tau + 1, rs)
                        end
                    val () = computeCmndf (1, 0.0)

                    fun findDip tau =
                      if tau > tauMax then ~1
                      else if RealArray.sub (cmndf, tau) < threshold then
                        let
                          fun walkLocal u =
                            if u + 1 <= tauMax andalso RealArray.sub (cmndf, u + 1) < RealArray.sub (cmndf, u) then
                              walkLocal (u + 1)
                            else u
                        in
                          walkLocal tau
                        end
                      else findDip (tau + 1)

                    val tauHit = findDip tauMin
                  in
                    if tauHit < 0 then
                      (Array.update (f0Arr, t, 0.0);
                       Array.update (voicedArr, t, false))
                    else
                      let
                        val tauBetter =
                          if tauHit > 1 andalso tauHit < tauMax then
                            let
                              val s0 = RealArray.sub (cmndf, tauHit - 1)
                              val s1 = RealArray.sub (cmndf, tauHit)
                              val s2 = RealArray.sub (cmndf, tauHit + 1)
                              val denom = 2.0 * (2.0 * s1 - s2 - s0)
                            in
                              if denom < ~1.0e~12 then
                                let
                                  val delta = (s2 - s0) / denom
                                  val clamped = Real.max (~0.5, Real.min (0.5, delta))
                                in
                                  Real.fromInt tauHit + clamped
                                end
                              else Real.fromInt tauHit
                            end
                          else Real.fromInt tauHit
                      in
                        Array.update (f0Arr, t, srR / tauBetter);
                        Array.update (voicedArr, t, true)
                      end
                  end;
                frameLoop (t + 1)
              end
          val () = frameLoop 0
        in
          {f0Hz = Array.vector f0Arr, voiced = Array.vector voicedArr}
        end
    end

  (* ---- Levinson-Durbin LPC & Formants ---- *)

  fun lpc {order : int} (frame : real vector) : {coeffs : real vector, gain : real} =
    let
      val n = Vector.length frame
      val () =
        if order < 1 then failAudio "lpc: order must be >= 1"
        else (
          SpeechLimits.checkCap ("fftSize", #maxFftSize SpeechLimits.default, order);
          if n <= order then failAudio "lpc: frame length must exceed order"
          else ()
        )
      val maxAbs =
        Vector.foldl (fn (x, mx) =>
          if not (Real.isFinite x) then failAudio "lpc: frame contains non-finite sample"
          else Real.max (mx, Real.abs x)) 0.0 frame
    in
      if maxAbs <= 0.0 then
        {coeffs = Vector.tabulate (order, fn _ => 0.0), gain = 0.0}
      else
        let
          val invScale = 1.0 / maxAbs
          val scaled = RealVector.tabulate (n, fn i => Vector.sub (frame, i) * invScale)
          val r =
            RealVector.tabulate (order + 1, fn k =>
              let
                val lim = n - k
                fun sum (i, acc) =
                  if i >= lim then acc
                  else sum (i + 1, acc + RealVector.sub (scaled, i) * RealVector.sub (scaled, i + k))
              in
                sum (0, 0.0)
              end)
          val r0Norm = RealVector.sub (r, 0)
          val isSilent =
            r0Norm <= 1.0e~18
            orelse (maxAbs <= 1.0e~9 andalso r0Norm * maxAbs * maxAbs <= 1.0e~18)
        in
          if isSilent then
            {coeffs = Vector.tabulate (order, fn _ => 0.0), gain = 0.0}
          else
            let
              val a = RealArray.array (order + 1, 0.0)
              val aNext = RealArray.array (order + 1, 0.0)
              val () = RealArray.update (a, 0, 1.0)

              fun step (i, err) =
                if i > order then err
                else if err <= 1.0e~18 then err
                else
                  let
                    fun dot (j, acc) =
                      if j >= i then acc
                      else dot (j + 1, acc + RealArray.sub (a, j) * RealVector.sub (r, i - j))
                    val lambda = ~(RealVector.sub (r, i) + dot (1, 0.0)) / err
                  in
                    if not (Real.isFinite lambda) orelse Real.abs lambda >= 1.0 - 1.0e~12 then
                      err
                    else
                      let
                        fun update j =
                          if j >= i then ()
                          else
                            (RealArray.update (aNext, j, RealArray.sub (a, j) + lambda * RealArray.sub (a, i - j));
                             update (j + 1))
                        val () = update 1
                        val () = RealArray.update (aNext, i, lambda)
                        fun commit j =
                          if j > i then ()
                          else (RealArray.update (a, j, RealArray.sub (aNext, j)); commit (j + 1))
                        val () = commit 1
                        val errNext = err * (1.0 - lambda * lambda)
                      in
                        step (i + 1, errNext)
                      end
                  end

              val finalErr = step (1, r0Norm)
              val gain = maxAbs * Math.sqrt (Real.max (0.0, finalErr))
            in
              {
                coeffs = Vector.tabulate (order, fn i => RealArray.sub (a, i + 1)),
                gain = gain
              }
            end
        end
    end

  fun polyRootsAberth (coeffs : real vector) : Complex.t list =
    let
      val p = Vector.length coeffs
      val z = Array.tabulate (p, fn k =>
        let
          val r = 0.85 + 0.1 * (Real.fromInt k / Real.fromInt (Int.max (1, p)))
          val theta = twoPi * Real.fromInt k / Real.fromInt p + 0.123456789
        in
          Complex.polar (r, theta)
        end)

      fun evalPolyDeriv (zj : Complex.t) : Complex.t * Complex.t =
        let
          fun loop (k, pv, dpv) =
            if k >= p then (pv, dpv)
            else
              let
                val ak = Complex.fromReal (Vector.sub (coeffs, k))
                val dpv' = Complex.add (Complex.mul (dpv, zj), pv)
                val pv' = Complex.add (Complex.mul (pv, zj), ak)
              in
                loop (k + 1, pv', dpv')
              end
        in
          loop (0, Complex.one, Complex.zero)
        end

      fun iterate it =
        if it >= 120 then ()
        else
          let
            val maxStep = ref 0.0
            fun updateRoot j =
              if j >= p then ()
              else
                let
                  val zj = Array.sub (z, j)
                  val (pv, dpv) = evalPolyDeriv zj
                in
                  if Complex.abs pv > 1.0e~13 andalso Complex.abs dpv > 1.0e~18 then
                    let
                      val w = Complex.divide (pv, dpv)
                      fun sumInv (m, acc) =
                        if m >= p then acc
                        else if m = j then sumInv (m + 1, acc)
                        else
                          let
                            val dz = Complex.sub (zj, Array.sub (z, m))
                          in
                            if Complex.abs dz > 1.0e~18 then
                              sumInv (m + 1, Complex.add (acc, Complex.divide (Complex.one, dz)))
                            else sumInv (m + 1, acc)
                          end
                      val s = sumInv (0, Complex.zero)
                      val denom = Complex.sub (Complex.one, Complex.mul (w, s))
                      val step =
                        if Complex.abs denom > 1.0e~18 then Complex.divide (w, denom)
                        else w
                      val sm = Complex.abs step
                    in
                      if Real.isFinite (#re step) andalso Real.isFinite (#im step) andalso Real.isFinite sm then (
                        if sm > !maxStep then maxStep := sm else ();
                        Array.update (z, j, Complex.sub (zj, step))
                      ) else ()
                    end
                  else ();
                  updateRoot (j + 1)
                end
          in
            updateRoot 0;
            if !maxStep < 1.0e~11 then () else iterate (it + 1)
          end
      val () = iterate 0
    in
      Array.foldr op :: [] z
    end

  fun sortFormants (xs : {freqHz : real, bandwidthHz : real} list) =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            if #freqHz x <= #freqHz y then x :: y :: ys
            else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun trimTrailingZeros (coeffs : real vector) : real vector =
    let
      fun findLast i =
        if i < 0 then 0
        else if Real.abs (Vector.sub (coeffs, i)) > 1.0e~18 then i + 1
        else findLast (i - 1)
      val len = findLast (Vector.length coeffs - 1)
    in
      Vector.tabulate (len, fn i => Vector.sub (coeffs, i))
    end

  fun formants {sampleRate : int, order : int} (frame : real vector) : {freqHz : real, bandwidthHz : real} list =
    let
      val () =
        if sampleRate <= 0 then failAudio "formants: sampleRate must be positive"
        else SpeechLimits.checkCap ("sampleRate", #maxSampleRate SpeechLimits.default, sampleRate)
      val () =
        if order < 2 then failAudio "formants: order must be >= 2"
        else ()
      val {coeffs, ...} = lpc {order = order} frame
      val trimmed = trimTrailingZeros coeffs
    in
      if Vector.length trimmed < 2 then
        []
      else
        let
          val roots = polyRootsAberth trimmed
          val srR = Real.fromInt sampleRate
          val nyq = srR * 0.5
          fun keep (z : Complex.t, acc) =
            if #im z <= 1.0e~6 then acc
            else
              let
                val r = Complex.abs z
                val ang = Complex.arg z
                val freq = ang * srR / twoPi
                val bw = if r > 1.0e~12 then ~(Math.ln r) * srR / Math.pi else ~1.0
              in
                if freq > 50.0 andalso freq < nyq - 50.0 andalso bw > 0.0 then
                  {freqHz = freq, bandwidthHz = bw} :: acc
                else acc
              end
        in
          sortFormants (List.foldl keep [] roots)
        end
    end
end
