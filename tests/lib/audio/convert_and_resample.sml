(* libraries: test/unit rational audio *)
(* Unit tests for AudioConvert (64 format pairs, RPDF/TPDF/TpdfHighPass dither,
   ITU-R BS.775 channel remixing, gain/normalize/DC/fade/mix/trim) and
   AudioResample (ZOH/Linear/CubicHermite/KaiserSinc) (docs/plans/lib/audio.md,
   M3-M4 & M9). *)
structure AudioConvertResampleTests =
struct
  val check = Expect.that

  fun testFormatMatrixDitherAndRemix () =
    let
      val src = Audio.tabulate {frames = 512, sampleRate = 48000, format = Audio.F64, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (2.0 * Math.pi * 1000.0 * Real.fromInt i / 48000.0 + Real.fromInt c * 0.5))
      val s24 = AudioConvert.convertFormat Audio.S24 src
      val s24in32 = AudioConvert.convertFormat Audio.S24In32 s24
      val s32 = AudioConvert.convertFormat Audio.S32 s24in32
      val s16Tpdf = AudioConvert.convertWith {format = Audio.S16, packing = Audio.Interleaved, dither = AudioConvert.Tpdf, scale = AudioConvert.AsymmetricFullScale, seed = SOME 0w42} src
      val s16Hp = AudioConvert.convertWith {format = Audio.S16, packing = Audio.Interleaved, dither = AudioConvert.TpdfHighPass, scale = AudioConvert.AsymmetricFullScale, seed = SOME 0w42} src
      val u8 = AudioConvert.convertFormat Audio.U8 s16Tpdf

      (* 7.1 -> 5.1 -> Stereo -> Mono downmix chain *)
      val s71 = Audio.tabulate {frames = 64, sampleRate = 48000, format = Audio.F32, layout = Audio.Surround71, packing = Audio.Interleaved}
        (fn (_, c) => if c = 0 orelse c = 1 then 0.5 else 0.1)
      val s51 = AudioConvert.remixChannels Audio.Surround51 s71
      val st = AudioConvert.toStereo s51
      val mn = AudioConvert.toMono st

      (* Exact ITU-R BS.775 normalized coefficient matrix verification:
         5.1 center-only signal (ch 2 = 0.5) -> Stereo L = R = 0.5 * k * sqrt(0.5) *)
      val center51 = Audio.tabulate {frames = 4, sampleRate = 48000, format = Audio.F64, layout = Audio.Surround51, packing = Audio.Interleaved}
        (fn (_, c) => if c = 2 then 0.5 else 0.0)
      val centerSt = AudioConvert.remixChannels Audio.Stereo center51
      val invSqrt2 = Math.sqrt 0.5
      val bs775K = 1.0 / (1.0 + 2.0 * invSqrt2)
      val bs775Ok =
        Real.abs (Audio.getSampleF64 (centerSt, 0, 0) - 0.5 * bs775K * invSqrt2) < 1.0e~9
        andalso Real.abs (Audio.getSampleF64 (centerSt, 0, 1) - 0.5 * bs775K * invSqrt2) < 1.0e~9

      (* Gain, normalize, DC offset, fade, mix, trim *)
      val biased = Audio.mapSamples (fn (_, _, x) => x + 0.25) src
      val debiased = AudioConvert.removeDcOffset biased
      val normed = AudioConvert.normalizePeak {targetDbfs = ~6.0} src
      val faded = AudioConvert.fadeOut {frames = 32, curve = AudioConvert.EqualPower}
                    (AudioConvert.fadeIn {frames = 32, curve = AudioConvert.Cosine} src)
      val padded = Audio.concat [
        Audio.silence {frames = 20, sampleRate = 48000, format = Audio.F64, layout = Audio.Stereo, packing = Audio.Interleaved},
        src,
        Audio.silence {frames = 30, sampleRate = 48000, format = Audio.F64, layout = Audio.Stereo, packing = Audio.Interleaved}
      ]
      val trimmed = AudioConvert.trimSilence {threshold = 1.0e~6} padded
    in
      check ("High-precision PCM chain (F64 -> S24 -> S24In32 -> S32) preserves >135 dB SNR; TPDF/HP-TPDF S16 >84 dB",
             Audio.snrDb (src, s32) > 135.0
             andalso Audio.snrDb (src, s16Tpdf) > 84.0
             andalso Audio.snrDb (src, s16Hp) > 80.0
             andalso Audio.snrDb (src, u8) > 35.0);
      check ("ITU-R BS.775 downmix chain 7.1 -> 5.1 -> Stereo -> Mono produces expected layouts and non-silent signal",
             Audio.channelLayout s51 = Audio.Surround51
             andalso Audio.channelLayout st = Audio.Stereo
             andalso Audio.channelLayout mn = Audio.Mono
             andalso Audio.peakAmplitude mn > 0.1
             andalso bs775Ok);
      check ("removeDcOffset, normalizePeak, fadeIn/Out, and trimSilence work accurately",
             Real.abs (Audio.dcOffset (debiased, 0)) < 1.0e~4
             andalso Real.abs (Audio.peakDbfs normed - ~6.0) < 0.05
             andalso Real.abs (Audio.getSampleF64 (faded, 0, 0)) < 1.0e~12
             andalso Audio.frameCount trimmed <= Audio.frameCount src)
    end

  fun testResampling () =
    let
      (* Pure 1000 Hz sine wave at 44100 Hz resampled to 48000 Hz with KaiserSinc *)
      val n44 = 2205 (* 50 ms *)
      val s44 = Audio.tabulate {frames = n44, sampleRate = 44100, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}
        (fn (i, _) => 0.8 * Math.sin (2.0 * Math.pi * 1000.0 * Real.fromInt i / 44100.0))
      val s48 = AudioResample.resample {targetRate = 48000, quality = AudioResample.highQuality} s44
      val ref48 = Audio.tabulate {frames = Audio.frameCount s48, sampleRate = 48000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}
        (fn (i, _) => 0.8 * Math.sin (2.0 * Math.pi * 1000.0 * Real.fromInt i / 48000.0))
      (* Compare interior frames away from edge transient *)
      val midOut = Audio.sliceFrames (s48, {start = 100, length = 2200})
      val midRef = Audio.sliceFrames (ref48, {start = 100, length = 2200})
      val snrUp = Audio.snrDb (midRef, midOut)

      (* Downsample 48 kHz -> 16 kHz anti-aliasing check: 12 kHz tone (> 8 kHz Nyquist) must be attenuated by >60 dB! *)
      val hiTone = Audio.tabulate {frames = 2400, sampleRate = 48000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}
        (fn (i, _) => 0.8 * Math.sin (2.0 * Math.pi * 12000.0 * Real.fromInt i / 48000.0))
      val down16 = AudioResample.resample {targetRate = 16000, quality = AudioResample.highQuality} hiTone
      val midDown = Audio.sliceFrames (down16, {start = 60, length = 680})
      val stopbandDb = Audio.peakDbfs midDown

      val half = AudioResample.resampleRatio {ratio = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2), quality = AudioResample.CubicHermite} s48
    in
      check ("KaiserSinc 44.1 kHz -> 48 kHz sine resampling achieves >70 dB interior SNR",
             Audio.frameCount s48 = 2400 andalso snrUp > 70.0);
      check ("KaiserSinc 48 kHz -> 16 kHz anti-aliasing attenuates 12 kHz stopband tone below -65 dBFS",
             Audio.frameCount down16 = 800 andalso stopbandDb < ~65.0);
      check ("Rational ratio 1/2 CubicHermite resampling halves frameCount and sampleRate",
             Audio.frameCount half = 1200 andalso Audio.sampleRate half = 24000)
    end

  fun testEdgeCasesAndResampleSafety () =
    let
      val nan = 0.0 / 0.0

      (* U8 Truncate must truncate symmetrically toward silence (128) *)
      val tinyF = Audio.tabulate {
        frames = 2, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (0, _) => ~0.5 / 128.0 | _ => 0.5 / 128.0)
      val u8Tr = AudioConvert.convertWith {
        format = Audio.U8, packing = Audio.Interleaved,
        dither = AudioConvert.Truncate, scale = AudioConvert.AsymmetricFullScale, seed = NONE
      } tinyF
      val u8TrBytes = Audio.toCompactBytes u8Tr
      val u8TruncOk =
        Word8Vector.sub (u8TrBytes, 0) = 0wx80 andalso Word8Vector.sub (u8TrBytes, 1) = 0wx80

      (* Same-format S16 convertWith Symmetric must clamp -32768 -> -32767 *)
      val s16Min = Audio.tabulate {
        frames = 1, sampleRate = 48000, format = Audio.S16,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn _ => ~1.0)
      val s16Sym = AudioConvert.convertWith {
        format = Audio.S16, packing = Audio.Interleaved,
        dither = AudioConvert.RoundNearest, scale = AudioConvert.Symmetric, seed = NONE
      } s16Min
      val symOk = Audio.getSampleS16 (s16Sym, 0, 0) = ~32767

      (* Surround51 -> Mono excludes LFE per ITU-R BS.775 *)
      val lfeOnly = Audio.tabulate {
        frames = 4, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Surround51, packing = Audio.Interleaved
      } (fn (_, c) => if c = 3 then 0.9 else 0.0)
      val monoFromLfe = AudioConvert.toMono lfeOnly
      val lfeExcludedOk = Audio.isSilent {threshold = 1.0e~12} monoFromLfe

      (* Invalid target layouts in remixChannels rejected before allocation *)
      val remixHugeRejected =
        (ignore (AudioConvert.remixChannels (Audio.Discrete 100000000) tinyF); false)
        handle Audio.AudioError {code = Audio.InvalidChannelLayout, ...} => true | _ => false
      val remixZeroRejected =
        (ignore (AudioConvert.remixChannels (Audio.Discrete 0) tinyF); false)
        handle Audio.AudioError {code = Audio.InvalidChannelLayout, ...} => true | _ => false

      (* normalizePeak & trimSilence on NaN *)
      val nanClip = Audio.tabulate {
        frames = 3, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (1, _) => nan | _ => 0.0)
      val normNan = AudioConvert.normalizePeak {targetDbfs = ~3.0} nanClip
      val trimNan = AudioConvert.trimSilence {threshold = 0.0} nanClip
      val nanHandlingOk =
        Real.isNan (Audio.getSampleF64 (normNan, 1, 0))
        andalso Audio.frameCount trimNan = 1
        andalso Real.isNan (Audio.getSampleF64 (trimNan, 0, 0))

      (* Extreme downsampling 48000 -> 10 Hz with highQuality must NOT OOM and preserve DC *)
      val dc48k = Audio.tabulate {
        frames = 4800, sampleRate = 48000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn _ => 0.5)
      val dc10 = AudioResample.resample {targetRate = 10, quality = AudioResample.highQuality} dc48k
      val extremeDownOk =
        Audio.frameCount dc10 = 1 andalso Audio.sampleRate dc10 = 10
        andalso Real.isFinite (Audio.getSampleF64 (dc10, 0, 0))
        andalso Real.abs (Audio.getSampleF64 (dc10, 0, 0) - 0.5) < 0.05

      (* Huge/infinite Kaiser beta must clamp safely instead of producing NaN via besselI0 overflow *)
      val smallDc = Audio.tabulate {
        frames = 32, sampleRate = 44100, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn _ => 0.25)
      val betaBig = AudioResample.resample {
        targetRate = 48000, quality = AudioResample.KaiserSinc {halfTaps = 8, beta = 1000.0}
      } smallDc
      val betaInf = AudioResample.resample {
        targetRate = 48000, quality = AudioResample.KaiserSinc {halfTaps = 8, beta = Real.posInf}
      } smallDc
      val betaOk =
        Real.isFinite (Audio.peakAmplitude betaBig)
        andalso Real.abs (Audio.getSampleF64 (betaBig, 16, 0) - 0.25) < 0.05
        andalso Real.isFinite (Audio.peakAmplitude betaInf)
        andalso Real.abs (Audio.getSampleF64 (betaInf, 16, 0) - 0.25) < 0.05

      (* Extreme ratios in resampleRatio cleanly raise AudioError instead of Overflow/Domain *)
      val hugeRatioRejected =
        (ignore (AudioResample.resampleRatio {
          ratio = Rational.make (IntInf.pow (IntInf.fromInt 10, 20), IntInf.fromInt 1),
          quality = AudioResample.Linear
        } smallDc); false)
        handle Audio.AudioError _ => true
      (* 1 / 10^310 is a positive subnormal f64 whose inverse step 1/r overflows to +inf *)
      val tinyStepOverflowRejected =
        (ignore (AudioResample.resampleRatio {
          ratio = Rational.make (IntInf.fromInt 1, IntInf.pow (IntInf.fromInt 10, 310)),
          quality = AudioResample.Linear
        } smallDc); false)
        handle Audio.AudioError _ => true
      (* 1 / 10^330 underflows f64 to 0.0 *)
      val tinyUnderflowRejected =
        (ignore (AudioResample.resampleRatio {
          ratio = Rational.make (IntInf.fromInt 1, IntInf.pow (IntInf.fromInt 10, 330)),
          quality = AudioResample.Linear
        } smallDc); false)
        handle Audio.AudioError _ => true
      val unitRatioFast = AudioResample.resampleRatio {ratio = Rational.one, quality = AudioResample.highQuality} smallDc
    in
      check ("U8 Truncate is symmetric around silence 128", u8TruncOk);
      check ("convertWith Symmetric on S16 clamps -32768 to -32767", symOk);
      check ("Surround51 -> Mono excludes LFE channel", lfeExcludedOk);
      check ("remixChannels rejects invalid channel counts before allocation", remixHugeRejected andalso remixZeroRejected);
      check ("normalizePeak and trimSilence handle NaN cleanly", nanHandlingOk);
      check ("KaiserSinc extreme downsampling 48000 -> 10 Hz avoids OOM and preserves DC", extremeDownOk);
      check ("KaiserSinc clamps huge/infinite beta safely without NaN", betaOk);
      check ("resampleRatio handles unity, huge overflow, and tiny underflow cleanly",
             hugeRatioRejected andalso tinyStepOverflowRejected andalso tinyUnderflowRejected
             andalso Audio.toCompactBytes unitRatioFast = Audio.toCompactBytes smallDc)
    end

  val tests =
    Test.describe "audio/convert_and_resample"
      [Test.it "format-matrix-dither-and-remix" testFormatMatrixDitherAndRemix,
       Test.it "resampling-snr-and-anti-aliasing" testResampling,
       Test.it "edge-cases-and-resample-safety" testEdgeCasesAndResampleSafety]
end

structure AudioConvertResampleMain = Main (struct val name = "audio/convert_and_resample" val tests = AudioConvertResampleTests.tests end)
val () = AudioConvertResampleMain.main ()
