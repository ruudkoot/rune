(* libraries: test/unit collections audio tensor nlp nlp/speech *)
(* Unit tests for lib/nlp/speech Part 1: SpeechError, SpeechFeature, SpeechVad (M13). *)
structure SpeechFeaturesVadTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure SE = SpeechError
  structure SF = SpeechFeature
  structure SV = SpeechVad

  val twoPi = 2.0 * Math.pi

  fun isCat cat (SE.Error {category = c, ...}) = c = cat
    | isCat _ _ = false

  fun cAbsSq ({re, im} : TensorDtype.complex128) : real = re * re + im * im
  fun cDist ({re = r1, im = i1} : TensorDtype.complex128, {re = r2, im = i2}) : real =
    Math.sqrt ((r1 - r2) * (r1 - r2) + (i1 - i2) * (i1 - i2))

  fun makeToneAudio (sr : int, frames : int, freqHz : real, amp : real) : Audio.t =
    Audio.tabulate {
      frames = frames,
      sampleRate = sr,
      format = Audio.F32,
      layout = Audio.Mono,
      packing = Audio.Interleaved
    } (fn (i, _) => amp * Math.sin (twoPi * freqHz * Real.fromInt i / Real.fromInt sr))

  fun testError () =
    let
      val cats = [
        (SE.AudioFormat, "AudioFormat"),
        (SE.ModelFormat, "ModelFormat"),
        (SE.Quantization, "Quantization"),
        (SE.SsmlSyntax, "SsmlSyntax"),
        (SE.Phoneme, "Phoneme"),
        (SE.Decode, "Decode"),
        (SE.LimitExceeded, "LimitExceeded"),
        (SE.BackendError, "BackendError")
      ]
      val badLim : SE.limits = {
        maxAudioFrames = 0,
        maxSampleRate = 16000,
        maxFftSize = 4096,
        maxModelBytes = 1024,
        maxTensors = 16,
        maxSsmlDepth = 8,
        maxBeamWidth = 4,
        maxDecodeTokens = 64
      }
    in
      List.app (fn (c, s) =>
        check ("categoryToString " ^ s, SE.categoryToString c = s)) cats;
      check ("format message",
        SE.format {category = SE.AudioFormat, message = "bad sr"} = "AudioFormat: bad sr");
      check ("exnToString Error",
        SE.exnToString (SE.Error {category = SE.Decode, message = "eof"}) = "Decode: eof");
      check ("exnToString other", String.size (SE.exnToString Subscript) > 0);
      SE.validateLimits SE.defaults;
      SE.validateLimits SE.strict;
      check ("strict tighter than defaults",
        #maxFftSize SE.strict < #maxFftSize SE.defaults
        andalso #maxAudioFrames SE.strict < #maxAudioFrames SE.defaults);
      SE.checkCap ("fft", 400, 400);
      raises ("validateLimits rejects 0", isCat SE.LimitExceeded, fn () => SE.validateLimits badLim);
      raises ("checkCap rejects overflow", isCat SE.LimitExceeded, fn () => SE.checkCap ("fft", 400, 401));
      raises ("fail raises Error", isCat SE.Phoneme, fn () => SE.fail (SE.Phoneme, "bad"))
    end

  fun testFftAndRfft () =
    let
      val lengths = [1, 2, 5, 7, 8, 13, 16, 17, 64, 97, 400]
      fun testLen n =
        let
          val xVec = Vector.tabulate (n, fn k =>
            {re = Math.cos (0.37 * Real.fromInt k) + 0.25 * Real.fromInt (k mod 5),
             im = Math.sin (0.53 * Real.fromInt k) - 0.1 * Real.fromInt (k mod 3)})
          val x = Tensor.fromVector TensorDtype.c128 ([n], xVec)
          val y = SF.fft x
          val xHat = SF.ifft y
          val xHatVec = Tensor.toVector xHat
          val maxErr =
            Vector.foldli (fn (i, v, acc) =>
              Real.max (acc, cDist (v, Vector.sub (xVec, i)))) 0.0 xHatVec
        in
          check ("fft/ifft round-trip n=" ^ Int.toString n, maxErr < 1.0e~10)
        end
      val () = List.app testLen lengths

      (* Batched 2-D complex FFT on prime length 17 *)
      val batchIn = Tensor.tabulate TensorDtype.c128 ([3, 17], fn idx =>
        case idx of
          [r, c] => {re = Real.fromInt (r + 1) * Math.cos (Real.fromInt c),
                      im = Real.fromInt (c) * 0.1}
        | _ => {re = 0.0, im = 0.0})
      val batchRt = SF.ifft (SF.fft batchIn)
      val bInV = Tensor.toVector batchIn
      val bRtV = Tensor.toVector batchRt
      val bErr =
        Vector.foldli (fn (i, v, acc) =>
          Real.max (acc, cDist (v, Vector.sub (bRtV, i)))) 0.0 bInV

      (* Analytic DFT of cosine at bin k=3 in N=16 -> peaks of N/2 = 8 at k=3 and k=13 *)
      val cos16 = Tensor.tabulate TensorDtype.c128 ([16], fn idx =>
        case idx of
          [n] => {re = Math.cos (twoPi * 3.0 * Real.fromInt n / 16.0), im = 0.0}
        | _ => {re = 0.0, im = 0.0})
      val cos16Fft = Tensor.toVector (SF.fft cos16)

      (* Real FFT / IRFFT round-trip for even and odd lengths *)
      fun testRfft n =
        let
          val rv = RealVector.tabulate (n, fn k =>
            0.7 * Math.sin (twoPi * 2.0 * Real.fromInt k / Real.fromInt n)
            + 0.3 * Math.cos (0.41 * Real.fromInt k))
          val rt = Tensor.fromRealVector ([n], rv)
          val spec = SF.rfft rt
          val expBins = n div 2 + 1
          val recT = SF.irfft n spec
          val recV = Tensor.toRealVector recT
          val err =
            RealVector.foldli (fn (i, v, acc) =>
              Real.max (acc, Real.abs (v - RealVector.sub (rv, i)))) 0.0 recV
        in
          check ("rfft shape n=" ^ Int.toString n, Tensor.shape spec = [expBins]);
          check ("rfft/irfft round-trip n=" ^ Int.toString n, err < 1.0e~10)
        end
    in
      check ("batched 2-D Bluestein fft/ifft n=17", bErr < 1.0e~10);
      check ("analytic cosine FFT bin 3",
        Real.abs (#re (Vector.sub (cos16Fft, 3)) - 8.0) < 1.0e~11
        andalso Real.abs (#im (Vector.sub (cos16Fft, 3))) < 1.0e~11
        andalso Real.abs (#re (Vector.sub (cos16Fft, 13)) - 8.0) < 1.0e~11
        andalso Real.abs (#re (Vector.sub (cos16Fft, 0))) < 1.0e~11);
      List.app testRfft [7, 10, 17, 64, 97, 400]
    end

  fun testStftIstftAndGriffinLim () =
    let
      val sr = 16000
      val nSamples = 4096
      val audioSig =
        Audio.tabulate {
          frames = nSamples,
          sampleRate = sr,
          format = Audio.F64,
          layout = Audio.Mono,
          packing = Audio.Interleaved
        } (fn (i, _) =>
          let val t = Real.fromInt i / Real.fromInt sr
          in 0.5 * Math.sin (twoPi * 440.0 * t) + 0.3 * Math.cos (twoPi * 880.0 * t) end)
      val cfgStft = {nFft = 256, hopLength = 64, winLength = 256, window = SF.Hann, center = true}
      val spec = SF.stft cfgStft audioSig
      val recon = SF.istft {hopLength = 64, winLength = 256, window = SF.Hann, sampleRate = sr, center = true} spec
      (* Compare interior frames [256 .. nSamples - 256) to avoid edge reflection boundary *)
      val interiorErr =
        let
          fun loop (i, mx) =
            if i >= nSamples - 256 then mx
            else
              let
                val d = Real.abs (Audio.getSampleF64 (audioSig, i, 0) - Audio.getSampleF64 (recon, i, 0))
              in
                loop (i + 1, Real.max (mx, d))
              end
        in
          loop (256, 0.0)
        end

      (* Griffin-Lim phase reconstruction from magnitude spectrogram *)
      val mag = Tensor.absC128 spec
      val glAudio = SF.griffinLim {
        nIter = 24, hopLength = 64, winLength = 256,
        window = SF.Hann, sampleRate = sr, seed = 0w42
      } mag
      val glSpec = SF.stft cfgStft glAudio
      val glMag = Tensor.absC128 glSpec
      val minFrames = Int.min (Tensor.dim (mag, 1), Tensor.dim (glMag, 1))
      val magSlice = Tensor.slice (mag, [Tensor.All, Tensor.Range {start = SOME 2, stop = SOME (minFrames - 2), step = NONE}])
      val glSlice = Tensor.slice (glMag, [Tensor.All, Tensor.Range {start = SOME 2, stop = SOME (minFrames - 2), step = NONE}])
      val diffNorm = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} (Tensor.sub (magSlice, glSlice)))
      val refNorm = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} magSlice)
    in
      check ("stft shape", Tensor.shape spec = [129, 65]);
      check ("stft/istft interior reconstruction < 1e-6", interiorErr < 1.0e~6);
      check ("griffinLim spectral convergence < 0.15", diffNorm / refNorm < 0.15)
    end

  fun testWhisperLogMel () =
    let
      (* Exact deterministic 1.0s 16 kHz clip matching Python/NumPy golden KAT *)
      val sr = 16000
      val clip16k =
        Audio.tabulate {
          frames = 16000,
          sampleRate = sr,
          format = Audio.F32,
          layout = Audio.Mono,
          packing = Audio.Interleaved
        } (fn (i, _) =>
          let val t = Real.fromInt i / 16000.0
          in
            0.5 * Math.sin (twoPi * 440.0 * t)
            + 0.3 * Math.cos (twoPi * 1200.0 * t)
            + 0.15 * Math.sin (twoPi * 2800.0 * t)
          end)
      val m80 = SF.whisperLogMel {nMels = 80} clip16k
      val m128 = SF.whisperLogMel {nMels = 128} clip16k
      fun f32 (r, c) t = Real32.toLarge (Tensor.get (t, [r, c]))

      (* Also verify 44.1 kHz stereo clip resamples cleanly to [80, 3000] & [128, 3000] *)
      val clip44kStereo =
        Audio.tabulate {
          frames = 44100,
          sampleRate = 44100,
          format = Audio.S16,
          layout = Audio.Stereo,
          packing = Audio.Interleaved
        } (fn (i, _) => 0.4 * Math.sin (twoPi * 440.0 * Real.fromInt i / 44100.0))
      val m80Resamp = SF.whisperLogMel {nMels = 80} clip44kStereo
      val m128Resamp = SF.whisperLogMel {nMels = 128} clip44kStereo
      val peakBinResamp =
        let
          fun best (m, bestM, bestV) =
            if m >= 80 then bestM
            else
              let val v = f32 (m, 50) m80Resamp
              in if v > bestV then best (m + 1, m, v) else best (m + 1, bestM, bestV) end
        in
          best (0, 0, ~1.0e30)
        end
    in
      check ("whisperLogMel 80 shape", Tensor.shape m80 = [80, 3000]);
      check ("whisperLogMel 80 dtype F32", Tensor.dtypeId m80 = TensorDtype.F32);
      check ("whisperLogMel 128 shape", Tensor.shape m128 = [128, 3000]);
      check ("whisperLogMel 128 dtype F32", Tensor.dtypeId m128 = TensorDtype.F32);
      (* Golden Python/NumPy KAT checks (< 1e-5) *)
      check ("whisperLogMel 80 [0,0]", Real.abs (f32 (0, 0) m80 - 0.99214911) < 1.0e~5);
      check ("whisperLogMel 80 [11,50]", Real.abs (f32 (11, 50) m80 - 1.4382038) < 1.0e~5);
      check ("whisperLogMel 80 [31,50]", Real.abs (f32 (31, 50) m80 - 1.2873735) < 1.0e~5);
      check ("whisperLogMel 80 [53,50]", Real.abs (f32 (53, 50) m80 - 1.0757108) < 1.0e~5);
      check ("whisperLogMel 80 [15,50] floor", Real.abs (f32 (15, 50) m80 - ~0.56179625) < 1.0e~5);
      check ("whisperLogMel 80 [40,2999] tail", Real.abs (f32 (40, 2999) m80 - ~0.56179625) < 1.0e~5);
      check ("whisperLogMel 128 [0,0]", Real.abs (f32 (0, 0) m128 - 0.91638988) < 1.0e~5);
      check ("whisperLogMel 128 [18,50]", Real.abs (f32 (18, 50) m128 - 1.4853541) < 1.0e~5);
      check ("whisperLogMel 128 [49,50]", Real.abs (f32 (49, 50) m128 - 1.3314202) < 1.0e~5);
      check ("whisperLogMel 128 [24,50] floor", Real.abs (f32 (24, 50) m128 - ~0.51464587) < 1.0e~5);
      check ("whisperLogMel 44.1kHz stereo shape 80", Tensor.shape m80Resamp = [80, 3000]);
      check ("whisperLogMel 44.1kHz stereo shape 128", Tensor.shape m128Resamp = [128, 3000]);
      check ("whisperLogMel 44.1kHz stereo 440Hz peak at bin 11", peakBinResamp = 11)
    end

  fun testMfcc () =
    let
      val audioSig = makeToneAudio (16000, 8000, 440.0, 0.5)
      val mPlain = SF.mfcc {
        nMels = 40, nMfcc = 13, nFft = 512, hopLength = 160,
        scale = SF.Htk, lifter = 22.0, deltas = false, cmvn = false
      } audioSig
      val mFull = SF.mfcc {
        nMels = 40, nMfcc = 13, nFft = 512, hopLength = 160,
        scale = SF.Slaney, lifter = 22.0, deltas = true, cmvn = true
      } audioSig
      val nFrames = Tensor.dim (mFull, 1)
      val row0Mean =
        let
          fun loop (t, acc) = if t >= nFrames then acc / Real.fromInt nFrames
                              else loop (t + 1, acc + Tensor.get (mFull, [0, t]))
        in loop (0, 0.0) end
    in
      check ("mfcc plain shape", Tensor.shape mPlain = [13, 51]);
      check ("mfcc deltas shape", Tensor.shape mFull = [39, 51]);
      check ("mfcc cmvn zero mean row 0", Real.abs row0Mean < 1.0e~10)
    end

  fun testPitchYin () =
    let
      val sine220 = makeToneAudio (16000, 16000, 220.0, 0.5)
      val {f0Hz, voiced} = SF.pitchYin {
        frameLength = 1024, hopLength = 256, fmin = 60.0, fmax = 600.0, threshold = 0.15
      } sine220
      val nFrames = Vector.length f0Hz
      val voicedOk =
        Vector.foldli (fn (i, v, acc) =>
          acc andalso v andalso Real.abs (Vector.sub (f0Hz, i) - 220.0) < 0.5) true voiced
      val silence = Audio.silence {
        frames = 4096, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val {voiced = silVoiced, ...} = SF.pitchYin {
        frameLength = 1024, hopLength = 256, fmin = 60.0, fmax = 600.0, threshold = 0.15
      } silence
      val allUnvoiced = Vector.foldl (fn (v, acc) => acc andalso not v) true silVoiced
    in
      check ("pitchYin produced frames", nFrames > 50);
      check ("pitchYin 220 Hz sine accuracy < 0.5 Hz", voicedOk);
      check ("pitchYin silence unvoiced", allUnvoiced)
    end

  fun testLpcAndFormants () =
    let
      (* Synthetic 2-formant all-pole vowel at sr=10000 Hz:
         F1 = 500 Hz (BW 60 Hz), F2 = 1500 Hz (BW 90 Hz). *)
      val sr = 10000.0
      fun biquadCoeffs (freqHz, bwHz) =
        let
          val r = Math.exp (~Math.pi * bwHz / sr)
          val w = twoPi * freqHz / sr
        in
          (~2.0 * r * Math.cos w, r * r)
        end
      val (b1, b2) = biquadCoeffs (500.0, 60.0)
      val (c1, c2) = biquadCoeffs (1500.0, 90.0)
      (* A(z) = (1 + b1 z^-1 + b2 z^-2)(1 + c1 z^-1 + c2 z^-2) *)
      val a1 = b1 + c1
      val a2 = b2 + b1 * c1 + c2
      val a3 = b1 * c2 + b2 * c1
      val a4 = b2 * c2
      val n = 600
      val y = Array.array (n, 0.0)
      fun gen i =
        if i >= n then ()
        else
          let
            (* Impulse train with period 100 samples (F0 = 100 Hz) *)
            val x = if i mod 100 = 0 then 1.0 else 0.0
            fun at k = if i - k >= 0 then Array.sub (y, i - k) else 0.0
            val v = x - a1 * at 1 - a2 * at 2 - a3 * at 3 - a4 * at 4
          in
            Array.update (y, i, v);
            gen (i + 1)
          end
      val () = gen 0
      val frame = Vector.tabulate (400, fn i => Array.sub (y, 100 + i))
      val {coeffs, gain} = SF.lpc {order = 4} frame
      val fmts = SF.formants {sampleRate = 10000, order = 4} frame
      val silentFrame = Vector.tabulate (400, fn _ => 0.0)
      val {coeffs = silCoeffs, gain = silGain} = SF.lpc {order = 10} silentFrame
      val silFmts = SF.formants {sampleRate = 16000, order = 10} silentFrame
      val nearZeroFrame = Vector.tabulate (400, fn i => if i mod 2 = 0 then 1.0e~12 else ~1.0e~12)
      val nearZeroFmts = SF.formants {sampleRate = 16000, order = 10} nearZeroFrame
    in
      check ("lpc gain > 0", gain > 0.0);
      check ("lpc coeffs length 4", Vector.length coeffs = 4);
      check ("formants count 2", List.length fmts = 2);
      check ("formant F1 near 500 Hz",
        case fmts of f1 :: _ => Real.abs (#freqHz f1 - 500.0) < 25.0 | _ => false);
      check ("formant F2 near 1500 Hz",
        case fmts of _ :: f2 :: _ => Real.abs (#freqHz f2 - 1500.0) < 25.0 | _ => false);
      check ("lpc silent frame gain = 0", Real.== (silGain, 0.0));
      check ("lpc silent frame coeffs all zero",
        Vector.foldl (fn (c, acc) => acc andalso Real.== (c, 0.0)) true silCoeffs);
      check ("formants silent frame returns empty", null silFmts);
      check ("formants near-zero frame returns empty", null nearZeroFmts)
    end

  fun testVad () =
    let
      val sr = 16000
      (* 0.4s silence + 0.8s harmonic vowel (150+300+450+600 Hz) + 0.4s silence *)
      val total = 25600
      val speechClip =
        Audio.tabulate {
          frames = total,
          sampleRate = sr,
          format = Audio.F32,
          layout = Audio.Mono,
          packing = Audio.Interleaved
        } (fn (i, _) =>
          if i < 6400 orelse i >= 19200 then 0.0
          else
            let val t = Real.fromInt i / Real.fromInt sr
            in
              0.25 * Math.sin (twoPi * 150.0 * t)
              + 0.20 * Math.sin (twoPi * 300.0 * t)
              + 0.15 * Math.sin (twoPi * 450.0 * t)
              + 0.10 * Math.sin (twoPi * 600.0 * t)
            end)
      val segs = SV.detect SV.defaultOptions speechClip
      val {active, ...} = SV.frameMask SV.defaultOptions speechClip

      val silClip = Audio.silence {
        frames = 16000, sampleRate = sr, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val silSegs = SV.detect SV.defaultOptions silClip

      (* Two bursts separated by 0.3s silence *)
      val twoBurst =
        Audio.tabulate {
          frames = 32000,
          sampleRate = sr,
          format = Audio.F32,
          layout = Audio.Mono,
          packing = Audio.Interleaved
        } (fn (i, _) =>
          let
            val in1 = i >= 3200 andalso i < 11200
            val in2 = i >= 16000 andalso i < 24000
          in
            if not (in1 orelse in2) then 0.0
            else
              let val t = Real.fromInt i / Real.fromInt sr
              in 0.3 * Math.sin (twoPi * 180.0 * t) + 0.2 * Math.sin (twoPi * 360.0 * t) end
          end)
      val twoSegs = SV.detect SV.defaultOptions twoBurst

      (* Broadband pseudo-random white noise should be rejected by spectral flatness / ZCR *)
      fun splitMix (s : Word64.word) : Word64.word * real =
        let
          val s' = s + 0wx9E3779B97F4A7C15
          val z0 = Word64.xorb (s', Word64.>> (s', 0w30)) * 0wxBF58476D1CE4E5B9
          val z1 = Word64.xorb (z0, Word64.>> (z0, 0w27)) * 0wx94D049BB133111EB
          val z = Word64.xorb (z1, Word64.>> (z1, 0w31))
          val u = Real.fromLargeInt (Word64.toLargeInt (Word64.>> (z, 0w11))) / 9007199254740992.0
        in
          (s', u)
        end
      val noiseBuf = Audio.Buffer.create {
        frames = 16000, sampleRate = sr, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val () =
        let
          fun fill (i, st) =
            if i >= 16000 then ()
            else
              let
                val (st', u) = splitMix st
              in
                Audio.Buffer.setSampleF64 (noiseBuf, i, 0, (u - 0.5) * 0.4);
                fill (i + 1, st')
              end
        in
          fill (0, 0w1234567)
        end
      val noiseSegs = SV.detect SV.defaultOptions (Audio.Buffer.snapshot noiseBuf)
    in
      check ("vad detects 1 speech segment", List.length segs = 1);
      check ("vad segment bounds near [0.4, 1.2]",
        case segs of
          [s] => #startSec s >= 0.35 andalso #startSec s <= 0.46
                 andalso #endSec s >= 1.15 andalso #endSec s <= 1.38
        | _ => false);
      check ("vad detects 2 separated speech segments", List.length twoSegs = 2);
      check ("vad frameMask has active and inactive frames",
        Vector.length active > 100
        andalso not (Vector.sub (active, 0))
        andalso Vector.sub (active, 60)
        andalso not (Vector.sub (active, Vector.length active - 1)));
      check ("vad silence returns empty", null silSegs);
      check ("vad broadband white noise rejected", null noiseSegs)
    end

  fun testLimitsBombs () =
    let
      val tiny = makeToneAudio (16000, 64, 440.0, 0.5)
      val badRate = Audio.retagSampleRate 1000000 tiny
      val clip2000 = makeToneAudio (16000, 2000, 440.0, 0.5)
      val strictFrames : SE.limits = {
        maxAudioFrames = 500,
        maxSampleRate = 48000,
        maxFftSize = 512,
        maxModelBytes = 1024,
        maxTensors = 16,
        maxSsmlDepth = 8,
        maxBeamWidth = 4,
        maxDecodeTokens = 64
      }
    in
      raises ("stft rejects huge nFft bomb", isCat SE.LimitExceeded, fn () =>
        SF.stft {nFft = 1000000, hopLength = 160, winLength = 400, window = SF.Hann, center = true} tiny);
      raises ("stft rejects huge sampleRate bomb", isCat SE.LimitExceeded, fn () =>
        SF.stft {nFft = 64, hopLength = 32, winLength = 64, window = SF.Hann, center = true} badRate);
      raises ("stftWithLimits rejects oversized frame count", isCat SE.LimitExceeded, fn () =>
        SF.stftWithLimits strictFrames
          {nFft = 64, hopLength = 32, winLength = 64, window = SF.Hann, center = true} clip2000);
      raises ("whisperLogMelWithLimits rejects frame cap", isCat SE.LimitExceeded, fn () =>
        SF.whisperLogMelWithLimits strictFrames {nMels = 80} clip2000);
      raises ("vad rejects excessive sampleRate", isCat SE.LimitExceeded, fn () =>
        SV.detect SV.defaultOptions badRate)
    end

  val tests =
    Test.describe "nlp/speech/features_vad"
      [Test.it "error" testError,
       Test.it "fft-rfft" testFftAndRfft,
       Test.it "stft-istft-griffin-lim" testStftIstftAndGriffinLim,
       Test.it "whisper-log-mel" testWhisperLogMel,
       Test.it "mfcc" testMfcc,
       Test.it "pitch-yin" testPitchYin,
       Test.it "lpc-formants" testLpcAndFormants,
       Test.it "vad" testVad,
       Test.it "limits-bombs" testLimitsBombs]
end

structure SpeechFeaturesVadMain = Main (struct val name = "nlp/speech/features_vad" val tests = SpeechFeaturesVadTests.tests end)
val () = SpeechFeaturesVadMain.main ()
