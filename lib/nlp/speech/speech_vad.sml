(* Multi-feature adaptive voice activity detection (VAD) over Audio.t.

   Implements: SPEECH_VAD *)
structure SpeechVad :> SPEECH_VAD =
struct
  type options = {
    frameMs : int,
    hopMs : int,
    energyThresholdDb : real,
    flatnessMax : real,
    zcrMin : real,
    zcrMax : real,
    onsetFrames : int,
    hangoverFrames : int,
    minSpeechMs : int,
    minSilenceMs : int
  }

  type segment = {
    startSec : real,
    endSec : real,
    startFrame : int,
    endFrame : int,
    meanEnergyDb : real
  }

  val defaultOptions : options = {
    frameMs = 30,
    hopMs = 10,
    energyThresholdDb = 10.0,
    flatnessMax = 0.42,
    zcrMin = 0.0,
    zcrMax = 0.45,
    onsetFrames = 3,
    hangoverFrames = 10,
    minSpeechMs = 80,
    minSilenceMs = 120
  }

  fun mapFftExn (f : unit -> 'a) : 'a =
    f ()
    handle FftError.FftError {code = FftError.LimitExceeded, message, ...} =>
             SpeechError.fail (SpeechError.LimitExceeded, message)
         | FftError.FftError {message, ...} =>
             SpeechError.fail (SpeechError.AudioFormat, message)

  fun validateOptions (opts : options) : unit =
    if #frameMs opts <= 0 orelse #hopMs opts <= 0 then
      SpeechError.fail (SpeechError.AudioFormat, "VAD frameMs and hopMs must be positive")
    else if #onsetFrames opts < 1 orelse #hangoverFrames opts < 0 then
      SpeechError.fail (SpeechError.AudioFormat, "VAD onsetFrames >= 1 and hangoverFrames >= 0 required")
    else if #minSpeechMs opts < 0 orelse #minSilenceMs opts < 0 then
      SpeechError.fail (SpeechError.AudioFormat, "VAD minSpeechMs and minSilenceMs must be non-negative")
    else if not (Real.isFinite (#energyThresholdDb opts))
            orelse not (Real.isFinite (#flatnessMax opts))
            orelse not (Real.isFinite (#zcrMin opts))
            orelse not (Real.isFinite (#zcrMax opts))
            orelse #flatnessMax opts <= 0.0
            orelse #zcrMin opts < 0.0
            orelse #zcrMax opts < #zcrMin opts then
      SpeechError.fail (SpeechError.AudioFormat, "VAD spectral flatness / ZCR / threshold bounds are invalid")
    else ()

  fun sortReals (arr : real array) : real vector =
    (ArraySort.sortInPlace Real.compare arr;
     Array.vector arr)

  fun msToSamplesInf (sr : int, ms : int) : IntInf.int =
    IntInf.div (IntInf.* (IntInf.fromInt sr, IntInf.fromInt ms), IntInf.fromInt 1000)

  fun extractMonoSamples (a : Audio.t) : RealVector.vector =
    let
      val mono =
        if Audio.channelCount a = 1 then a
        else AudioConvert.toMono a
      val n = Audio.frameCount mono
    in
      if n = 0 then RealVector.fromList []
      else if Audio.sampleFormat mono = Audio.F32 andalso Audio.isCompact mono then
        let val bytes = #bytes (Audio.rawBytes mono)
        in RealVector.tabulate (n, fn i => BinaryFloat.getF32LE (bytes, i * 4)) end
      else
        RealVector.tabulate (n, fn i => Audio.getSampleF64 (mono, i, 0))
    end

  fun frameMask (opts : options) (a : Audio.t)
      : {active : bool vector, hopSec : real, frameEnergyDb : real vector} =
    let
      val () = validateOptions opts
      val lim = SpeechLimits.default
      val sr = Audio.sampleRate a
      val totalSamples = Audio.frameCount a
      val () = SpeechLimits.checkCap ("sampleRate", #maxSampleRate lim, sr)
      val () = SpeechLimits.checkCap ("audioFrames", #maxAudioFrames lim, totalSamples)
      val frameLenInf = IntInf.max (IntInf.fromInt 16, msToSamplesInf (sr, #frameMs opts))
      val () = SpeechLimits.checkCapInf ("fftSize", IntInf.fromInt (#maxFftSize lim), frameLenInf)
      val frameLen = IntInf.toInt frameLenInf
      val hopLenInf = IntInf.max (IntInf.fromInt 1, msToSamplesInf (sr, #hopMs opts))
      val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames lim), hopLenInf)
      val hopLen = IntInf.toInt hopLenInf
      val hopSec = Real.fromInt hopLen / Real.fromInt sr
    in
      if totalSamples < frameLen then
        {active = Vector.fromList [], hopSec = hopSec, frameEnergyDb = Vector.fromList []}
      else
        let
          val samples = extractMonoSamples a
          val nFrames = 1 + (totalSamples - frameLen) div hopLen
          val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames lim),
            IntInf.* (IntInf.fromInt nFrames, IntInf.fromInt frameLen))
          val win = mapFftExn (fn () =>
            Tensor.toRealVector
              (SpectralWindow.window (SpectralWindow.Hann, frameLen, SpectralWindow.Periodic)))
          val framed = RealArray.array (nFrames * frameLen, 0.0)
          val eDbArr = RealArray.array (nFrames, ~120.0)
          val zcrArr = RealArray.array (nFrames, 0.0)
          val frameLenR = Real.fromInt frameLen
          val zcrDenom = Real.fromInt (Int.max (1, frameLen - 1))

          fun prepFrame t =
            if t >= nFrames then ()
            else
              let
                val start = t * hopLen
                val rowOff = t * frameLen
                fun loop (i, eSum, zcCount, prevPos) =
                  if i >= frameLen then (eSum, zcCount)
                  else
                    let
                      val rawS = RealVector.sub (samples, start + i)
                      val s = if Real.isFinite rawS then rawS else 0.0
                      val curPos = s >= 0.0
                      val zc = if i > 0 andalso curPos <> prevPos then zcCount + 1 else zcCount
                    in
                      RealArray.update (framed, rowOff + i, s * RealVector.sub (win, i));
                      loop (i + 1, eSum + s * s, zc, curPos)
                    end
                val (eSum, zcCount) = loop (0, 0.0, 0, true)
                val meanSq = eSum / frameLenR
                val eDb =
                  if not (Real.isFinite meanSq) orelse meanSq < 1.0e~12 then ~120.0
                  else 10.0 * Math.log10 meanSq
              in
                RealArray.update (eDbArr, t, eDb);
                RealArray.update (zcrArr, t, Real.fromInt zcCount / zcrDenom);
                prepFrame (t + 1)
              end
          val () = prepFrame 0

          val spec = mapFftExn (fn () =>
            Fft.rfft (Tensor.fromRealVector ([nFrames, frameLen], RealArray.vector framed)))
          val nBins = frameLen div 2 + 1
          val mag = Tensor.absC128 spec
          val powAll = Tensor.mul (mag, mag)
          val powBand =
            if nBins > 2 then
              Tensor.slice (powAll, [Tensor.All, Tensor.Range {start = SOME 1, stop = SOME (nBins - 1), step = NONE}])
            else powAll
          val sfmVec = mapFftExn (fn () =>
            Tensor.toRealVector
              (Spectral.spectralFlatness {amin = 1.0e~18, power = 1.0, axis = 1} powBand))
          val meanSfm =
            RealVector.foldl (fn (x, acc) => acc + (if Real.isFinite x then Real.min (1.0, x) else 1.0)) 0.0 sfmVec
            / Real.fromInt nFrames

          val sortedEDb = sortReals (Array.tabulate (nFrames, fn i => RealArray.sub (eDbArr, i)))
          val p10Idx = Int.min (nFrames - 1, nFrames div 10)
          val p90Idx = Int.min (nFrames - 1, (nFrames * 9) div 10)
          val p10 = Vector.sub (sortedEDb, p10Idx)
          val p90 = Vector.sub (sortedEDb, p90Idx)
          val initFloor =
            if p90 - p10 < 5.0 andalso meanSfm <= #flatnessMax opts andalso p10 > ~50.0 then
              Real.min (p10 - (#energyThresholdDb opts + 5.0), ~50.0)
            else
              p10

          val noiseFloor = ref initFloor
          val rawArr = Array.array (nFrames, false)
          val absFloorDb = ~55.0

          fun classifyFrame t =
            if t >= nFrames then ()
            else
              let
                val eDb = RealArray.sub (eDbArr, t)
                val zcr = RealArray.sub (zcrArr, t)
                val rawSfm = RealVector.sub (sfmVec, t)
                val sfm = if Real.isFinite rawSfm then Real.min (1.0, rawSfm) else 1.0
                val nf = !noiseFloor
                val rawActive =
                  eDb >= nf + #energyThresholdDb opts
                  andalso eDb >= absFloorDb
                  andalso sfm <= #flatnessMax opts
                  andalso zcr >= #zcrMin opts
                  andalso zcr <= #zcrMax opts
                val () = Array.update (rawArr, t, rawActive)
                val () =
                  if not rawActive then
                    if eDb < nf then
                      noiseFloor := 0.85 * nf + 0.15 * eDb
                    else if eDb < nf + #energyThresholdDb opts then
                      noiseFloor := 0.97 * nf + 0.03 * eDb
                    else ()
                  else ()
              in
                classifyFrame (t + 1)
              end
          val () = classifyFrame 0

          (* Hysteresis state machine with onset lookback and hangover tail. *)
          val activeArr = Array.array (nFrames, false)
          val onsetNeed = #onsetFrames opts
          val hangMax = #hangoverFrames opts

          fun hysteresis (t, inSpeech, onsetCnt, hangCnt) =
            if t >= nFrames then ()
            else
              let
                val raw = Array.sub (rawArr, t)
              in
                if not inSpeech then
                  if raw then
                    let
                      val oc = onsetCnt + 1
                    in
                      if oc >= onsetNeed then
                        let
                          val backStart = Int.max (0, t - onsetNeed + 1)
                          fun mark k =
                            if k > t then ()
                            else (Array.update (activeArr, k, true); mark (k + 1))
                        in
                          mark backStart;
                          hysteresis (t + 1, true, 0, 0)
                        end
                      else
                        hysteresis (t + 1, false, oc, 0)
                    end
                  else
                    hysteresis (t + 1, false, 0, 0)
                else if raw then
                  (Array.update (activeArr, t, true);
                   hysteresis (t + 1, true, 0, 0))
                else
                  let
                    val hc = hangCnt + 1
                  in
                    if hc <= hangMax then
                      (Array.update (activeArr, t, true);
                       hysteresis (t + 1, true, 0, hc))
                    else
                      hysteresis (t + 1, false, 0, 0)
                  end
              end
          val () = hysteresis (0, false, 0, 0)
        in
          {
            active = Array.vector activeArr,
            hopSec = hopSec,
            frameEnergyDb = Vector.tabulate (nFrames, fn i => RealArray.sub (eDbArr, i))
          }
        end
    end

  fun detect (opts : options) (a : Audio.t) : segment list =
    let
      val {active, frameEnergyDb, ...} = frameMask opts a
      val nFrames = Vector.length active
      val sr = Audio.sampleRate a
      val totalSamples = Audio.frameCount a
      val frameLen = IntInf.toInt (IntInf.max (IntInf.fromInt 16, msToSamplesInf (sr, #frameMs opts)))
      val hopLen = IntInf.toInt (IntInf.max (IntInf.fromInt 1, msToSamplesInf (sr, #hopMs opts)))
      val srR = Real.fromInt sr

      (* Collect contiguous active frame intervals (startIdx, endIdxExclusive). *)
      fun collectRuns (t, curStartOpt, acc) =
        if t >= nFrames then
          case curStartOpt of
            NONE => List.rev acc
          | SOME s => List.rev ((s, nFrames) :: acc)
        else if Vector.sub (active, t) then
          case curStartOpt of
            NONE => collectRuns (t + 1, SOME t, acc)
          | SOME _ => collectRuns (t + 1, curStartOpt, acc)
        else
          case curStartOpt of
            NONE => collectRuns (t + 1, NONE, acc)
          | SOME s => collectRuns (t + 1, NONE, (s, t) :: acc)

      val rawRuns = collectRuns (0, NONE, [])

      (* Merge runs separated by less than minSilenceMs. *)
      fun mergeRuns [] = []
        | mergeRuns [r] = [r]
        | mergeRuns ((s1, e1) :: (s2, e2) :: rest) =
            let
              val sampleEnd1 = Int.min (totalSamples, (e1 - 1) * hopLen + frameLen)
              val sampleStart2 = s2 * hopLen
              val gapMs = Real.fromInt (sampleStart2 - sampleEnd1) * 1000.0 / srR
            in
              if #minSilenceMs opts > 0 andalso gapMs < Real.fromInt (#minSilenceMs opts) then
                mergeRuns ((s1, e2) :: rest)
              else
                (s1, e1) :: mergeRuns ((s2, e2) :: rest)
            end

      val merged = mergeRuns rawRuns
      val minSpeechSamplesInf = msToSamplesInf (sr, #minSpeechMs opts)

      fun toSegment (sIdx, eIdx) : segment option =
        let
          val startFrame = sIdx * hopLen
          val endFrame = Int.min (totalSamples, (eIdx - 1) * hopLen + frameLen)
        in
          if IntInf.< (IntInf.fromInt (endFrame - startFrame), minSpeechSamplesInf) then NONE
          else
            let
              fun sumE (t, acc) =
                if t >= eIdx then acc
                else sumE (t + 1, acc + Vector.sub (frameEnergyDb, t))
              val cnt = Int.max (1, eIdx - sIdx)
              val meanE = sumE (sIdx, 0.0) / Real.fromInt cnt
            in
              SOME {
                startSec = Real.fromInt startFrame / srR,
                endSec = Real.fromInt endFrame / srR,
                startFrame = startFrame,
                endFrame = endFrame,
                meanEnergyDb = meanE
              }
            end
        end
    in
      List.mapPartial toSegment merged
    end
end
