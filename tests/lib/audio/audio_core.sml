(* libraries: test/unit binary rational audio *)
(* Unit tests for Audio core: 8 sample formats, Interleaved/Planar packing,
   O(1) sliceFrames & planar extractChannel, speaker masks, Audio.Buffer, and
   signal metrics (docs/plans/lib/audio.md, M2 & M9). *)
structure AudioCoreTests =
struct
  val check = Expect.that

  fun testAllSampleFormatsAndPacking () =
    let
      val fmts = [Audio.U8, Audio.S8, Audio.S16, Audio.S24, Audio.S24In32, Audio.S32, Audio.F32, Audio.F64]
      fun okFmt fmt =
        let
          val a = Audio.tabulate {frames = 32, sampleRate = 48000, format = fmt, layout = Audio.Stereo, packing = Audio.Interleaved}
            (fn (i, c) => 0.5 * Math.sin (2.0 * Math.pi * Real.fromInt i / 32.0 + Real.fromInt c))
          val pl = Audio.repack Audio.Planar a
          val back = Audio.repack Audio.Interleaved pl
          val ch1 = Audio.extractChannel (pl, 1)
          val sl = Audio.sliceFrames (a, {start = 8, length = 16})
          val rev2 = Audio.reverse (Audio.reverse a)
        in
          Audio.toCompactBytes a = Audio.toCompactBytes back
          andalso Audio.toCompactBytes a = Audio.toCompactBytes rev2
          andalso Audio.frameCount sl = 16
          andalso Real.== (Audio.getSampleF64 (sl, 0, 0), Audio.getSampleF64 (a, 8, 0))
          andalso Audio.channelCount ch1 = 1
          andalso Real.== (Audio.getSampleF64 (ch1, 5, 0), Audio.getSampleF64 (a, 5, 1))
        end
    in
      check ("All 8 sample formats roundtrip Interleaved <-> Planar, reverse, O(1) sliceFrames, and planar extractChannel",
             List.all okFmt fmts)
    end

  fun testSpeakerMasksBufferAndMetrics () =
    let
      val masksOk =
        Audio.speakerMask Audio.Mono = 0wx4
        andalso Audio.speakerMask Audio.Stereo = 0wx3
        andalso Audio.speakerMask Audio.Surround51 = 0wx3F
        andalso Audio.speakerMask Audio.Surround71 = 0wx63F
        andalso Audio.layoutFromMask (6, 0wx3F) = Audio.Surround51
        andalso Audio.layoutFromMask (8, 0wx63F) = Audio.Surround71
        andalso Audio.layoutFromMask (12, 0w0) = Audio.Discrete 12
        andalso Audio.defaultLayout 1 = Audio.Mono
        andalso Audio.defaultLayout 2 = Audio.Stereo
        andalso Audio.layoutChannelCount (Audio.defaultLayout 3) = 3
        andalso Audio.defaultLayout 4 = Audio.Quad
        andalso Audio.layoutChannelCount (Audio.defaultLayout 5) = 5
        andalso Audio.defaultLayout 6 = Audio.Surround51
        andalso Audio.layoutChannelCount (Audio.defaultLayout 7) = 7
        andalso Audio.defaultLayout 8 = Audio.Surround71
        andalso Audio.defaultLayout 12 = Audio.Discrete 12
        andalso ((ignore (Audio.defaultLayout 0); false)
                 handle Audio.AudioError {code = Audio.InvalidChannelLayout, ...} => true | _ => false)
        andalso ((ignore (Audio.defaultLayout 65536); false)
                 handle Audio.AudioError {code = Audio.InvalidChannelLayout, ...} => true | _ => false)

      val buf = Audio.Buffer.create {frames = 100, sampleRate = 44100, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}
      val () =
        let fun lp i = if i >= 100 then () else (Audio.Buffer.setSampleF64 (buf, i, 0, 0.5); lp (i + 1))
        in lp 0 end
      val snap = Audio.Buffer.snapshot buf
      val () = Audio.Buffer.fillSilence buf
      val sil = Audio.Buffer.snapshot buf
      val scoped = Audio.Buffer.withBuffer {
        frames = 4, sampleRate = 48000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn b => Audio.Buffer.setSampleF64 (b, 2, 0, 0.25))

      val cat = Audio.concat [snap, snap]
      val merged = Audio.mergeChannels {layout = Audio.Stereo, channels = [snap, sil]}
      val split = Audio.splitChannels merged

      (* Bug #21: fromStridedBytes overflow/bounds + mixInto rate/channel incompatibility *)
      val hugeFrames = Option.getOpt (Int.maxInt, 1073741823) div 2
      val stridedOverflow =
        (ignore (Audio.fromStridedBytes {
          frames = hugeFrames, offset = 0, planeStride = 16,
          sampleRate = 48000, format = Audio.F64, layout = Audio.Stereo,
          packing = Audio.Planar, bytes = Word8Vector.fromList []
        }); false)
        handle Audio.AudioError _ => true
      val mismatchRate = Audio.silence {frames = 4, sampleRate = 48000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}
      val mixRateRejected =
        (Audio.Buffer.mixInto {dst = buf, dstFrame = 0, gain = 1.0, src = mismatchRate}; false)
        handle Audio.AudioError {code = Audio.IncompatibleSpec, ...} => true | _ => false
      val mismatchCh = Audio.silence {frames = 4, sampleRate = 44100, format = Audio.F32, layout = Audio.Stereo, packing = Audio.Interleaved}
      val mixChRejected =
        (Audio.Buffer.mixInto {dst = buf, dstFrame = 0, gain = 1.0, src = mismatchCh}; false)
        handle Audio.AudioError {code = Audio.IncompatibleSpec, ...} => true | _ => false
    in
      check ("WAVEFORMATEXTENSIBLE speaker masks and arbitrary discrete channel layouts", masksOk);
      check ("fromStridedBytes integer overflow and mixInto rate/channel checks",
             stridedOverflow andalso mixRateRejected andalso mixChRejected);
      check ("Audio.Buffer snapshot/freeze isolation, concat, mergeChannels/splitChannels, and metrics",
             Real.abs (Audio.peakAmplitude snap - 0.5) < 1e~6
             andalso Real.abs (Audio.rms snap - 0.5) < 1e~6
             andalso Real.abs (Audio.dcOffset (snap, 0) - 0.5) < 1e~6
             andalso Audio.isSilent {threshold = 0.0} sil
             andalso Audio.frameCount cat = 200
             andalso Audio.durationRational (Audio.silence {frames = 44100, sampleRate = 44100, format = Audio.S16, layout = Audio.Mono, packing = Audio.Interleaved}) = Rational.one
             andalso Vector.length split = 2
             andalso Real.abs (Audio.peakAmplitude (Vector.sub (split, 0)) - 0.5) < 1e~6
             andalso Audio.isSilent {threshold = 0.0} (Vector.sub (split, 1))
             andalso Real.abs (Audio.peakAmplitude scoped - 0.25) < 1e~6)
    end

  fun testEdgeCasesNanOverflowAndS32Clip () =
    let
      val nan = 0.0 / 0.0
      (* Asymmetric full-scale +1.0 must clamp without wrapping to minInt across all integer PCM formats *)
      val s16Ext = Audio.tabulate {
        frames = 5, sampleRate = 48000, format = Audio.S16,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (0, _) => ~1.0 | (1, _) => 1.0 | (2, _) => Real.posInf | (3, _) => Real.negInf | _ => nan)
      val s16Ok =
        Audio.getSampleS16 (s16Ext, 0, 0) = ~32768
        andalso Audio.getSampleS16 (s16Ext, 1, 0) = 32767
        andalso Audio.getSampleS16 (s16Ext, 2, 0) = 32767
        andalso Audio.getSampleS16 (s16Ext, 3, 0) = ~32768
        andalso Audio.getSampleS16 (s16Ext, 4, 0) = 0

      (* S32 clippedCount must count BOTH -2147483648 and +2147483647 *)
      val s32Ext = Audio.tabulate {
        frames = 3, sampleRate = 48000, format = Audio.S32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (0, _) => ~1.0 | (1, _) => 0.0 | _ => 1.0)
      val s32PosOk = Audio.getSampleF64 (s32Ext, 2, 0) > 0.999999999
      val s32ClipOk = Audio.clippedCount s32Ext = 2

      (* NaN propagation in peakAmplitude, rms, isSilent, maxSampleDiffF64 *)
      val nanClip = Audio.tabulate {
        frames = 2, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (0, _) => 0.0 | _ => nan)
      val silClip = Audio.silence {
        frames = 2, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val nanOk =
        Real.isNan (Audio.peakAmplitude nanClip)
        andalso Real.isNan (Audio.rms nanClip)
        andalso Real.isNan (Audio.peakDbfs nanClip)
        andalso not (Audio.isSilent {threshold = 1.0} nanClip)
        andalso Real.isNan (Audio.maxSampleDiffF64 (nanClip, silClip))

      (* Silence dBFS = -inf *)
      val silDbfsOk =
        not (Real.isFinite (Audio.peakDbfs silClip)) andalso Audio.peakDbfs silClip < 0.0
        andalso not (Real.isFinite (Audio.rmsDbfs silClip)) andalso Audio.rmsDbfs silClip < 0.0

      (* Overflow/underflow-safe RMS on extreme F64 magnitudes *)
      val hugeClip = Audio.tabulate {
        frames = 4, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn _ => 1.0e200)
      val tinyClip = Audio.tabulate {
        frames = 4, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn _ => 1.0e~200)
      val rmsScaleOk =
        Real.isFinite (Audio.rms hugeClip)
        andalso Real.abs (Audio.rms hugeClip / 1.0e200 - 1.0) < 1.0e~12
        andalso Audio.rms tinyClip > 0.0
        andalso Real.abs (Audio.rms tinyClip / 1.0e~200 - 1.0) < 1.0e~12

      (* timeToFrame overflow raises AudioError InvalidFrameCount *)
      val ttfOverflow =
        (ignore (Audio.timeToFrame (48000, Real.posInf)); false)
        handle Audio.AudioError {code = Audio.InvalidFrameCount, ...} => true | _ => false
      val ttfBig =
        (ignore (Audio.timeToFrame (48000, 1.0e30)); false)
        handle Audio.AudioError {code = Audio.InvalidFrameCount, ...} => true | _ => false

      (* Planar concat with mixed Interleaved clip *)
      val plA = Audio.tabulate {frames = 4, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Planar}
        (fn (i, c) => Real.fromInt (i + c * 10) / 100.0)
      val ilB = Audio.tabulate {frames = 4, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => Real.fromInt (i + 4 + c * 10) / 100.0)
      val catPl = Audio.concat [plA, ilB]
      val catPlOk =
        Audio.frameCount catPl = 8
        andalso Audio.packing catPl = Audio.Planar
        andalso Real.== (Audio.getSampleF64 (catPl, 5, 1), Audio.getSampleF64 (ilB, 1, 1))
    in
      check ("S16 +1.0/inf/NaN clamping without wrap-around", s16Ok);
      check ("S32 +1.0 clamping and clippedCount includes +2147483647", s32PosOk andalso s32ClipOk);
      check ("NaN propagates through peak/rms/dbfs/isSilent/maxSampleDiff", nanOk);
      check ("Digital silence peakDbfs and rmsDbfs return -inf", silDbfsOk);
      check ("RMS avoids overflow at 1e200 and underflow at 1e-200", rmsScaleOk);
      check ("timeToFrame rejects posInf and 1e30 with AudioError", ttfOverflow andalso ttfBig);
      check ("Planar concat with Interleaved clip succeeds accurately", catPlOk)
    end

  val tests =
    Test.describe "audio/audio_core"
      [Test.it "all-sample-formats-and-packing" testAllSampleFormatsAndPacking,
       Test.it "speaker-masks-buffer-and-metrics" testSpeakerMasksBufferAndMetrics,
       Test.it "edge-cases-nan-overflow-s32-clip" testEdgeCasesNanOverflowAndS32Clip]
end

structure AudioCoreMain = Main (struct val name = "audio/audio_core" val tests = AudioCoreTests.tests end)
val () = AudioCoreMain.main ()
