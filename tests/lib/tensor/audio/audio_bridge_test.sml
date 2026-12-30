(* libraries: test/unit audio tensor tensor/audio *)
(* Black-box acceptance and regression tests for TensorAudio:
   Audio.t (Interleaved/Planar, F64/F32/S16/U8, 0-frame audio, strided/flipped
   tensor views, NaN/Inf headroom preservation, and error handling). *)
structure TensorAudioBridgeTests =
struct
  structure E = TensorError
  structure T = Tensor
  structure TA = TensorAudio

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testAudioBridges () =
    let
      val aInter = Audio.tabulate {
        frames = 3, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Stereo, packing = Audio.Interleaved
      } (fn (f, c) => if c = 0 then Real.fromInt f * 0.25 else ~0.5 + Real.fromInt f * 0.1)
      val aPlanar = Audio.repack Audio.Planar aInter

      val tInter64 = TA.fromAudioF64 aInter
      val tPlanar64 = TA.fromAudioF64 aPlanar
      val tInter32 = TA.fromAudioF32 aInter
      val aBackInter = TA.toAudioF64 {sampleRate = 48000, layout = Audio.Stereo, packing = Audio.Interleaved} tInter64
      val aBackPlanar = TA.toAudioF64 {sampleRate = 48000, layout = Audio.Stereo, packing = Audio.Planar} tPlanar64
    in
      check ("fromAudioF64 Interleaved [frames, ch] vs Planar [ch, frames]",
        T.shape tInter64 = [3, 2] andalso T.shape tPlanar64 = [2, 3]
        andalso T.shape tInter32 = [3, 2]
        andalso approx (1.0e~14, T.get (tInter64, [2, 0]), 0.5)
        andalso approx (1.0e~14, T.get (tPlanar64, [1, 2]), ~0.3)
        andalso approx (1.0e~6, Real32.toLarge (T.get (tInter32, [2, 1])), ~0.3));
      check ("toAudioF64 Interleaved & Planar round-trip",
        Audio.frameCount aBackInter = 3 andalso Audio.channelCount aBackInter = 2
        andalso approx (1.0e~14, Audio.getSampleF64 (aBackInter, 2, 0), 0.5)
        andalso approx (1.0e~14, Audio.getSampleF64 (aBackPlanar, 2, 1), ~0.3))
    end

  fun testEdgeCasesAndViews () =
    let
      (* 0-frame audio round-trip in both Interleaved and Planar *)
      val aZeroInter = Audio.silence {
        frames = 0, sampleRate = 44100, format = Audio.F64,
        layout = Audio.Stereo, packing = Audio.Interleaved
      }
      val aZeroPlanar = Audio.silence {
        frames = 0, sampleRate = 44100, format = Audio.S16,
        layout = Audio.Stereo, packing = Audio.Planar
      }
      val tZero64 = TA.fromAudioF64 aZeroInter
      val tZero32 = TA.fromAudioF32 aZeroPlanar
      val aZeroBack = TA.toAudioF64 {
        sampleRate = 44100, layout = Audio.Stereo, packing = Audio.Interleaved
      } tZero64

      (* Direct F32 fast path & S16 PCM conversion *)
      val aF32Planar = Audio.tabulate {
        frames = 4, sampleRate = 48000, format = Audio.F32,
        layout = Audio.Stereo, packing = Audio.Planar
      } (fn (f, c) => if c = 0 then Real.fromInt f * 0.25 else ~0.75 + Real.fromInt f * 0.5)
      val tF32 = TA.fromAudioF32 aF32Planar
      val aS16 = Audio.tabulate {
        frames = 2, sampleRate = 48000, format = Audio.S16,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (f, _) => if f = 0 then ~1.0 else 0.5)
      val tS16F32 = TA.fromAudioF32 aS16

      (* Non-contiguous transposed & flipped Tensor.f64 view -> toAudioF64 *)
      val baseT = T.fromList TensorDtype.f64 ([2, 3], [0.1, 0.2, 0.3,  ~0.1, ~0.2, ~0.3])
      val flippedT = T.flip (T.transpose baseT, [0]) (* shape [3, 2]: row 0 = [0.3, -0.3], row 2 = [0.1, -0.1] *)
      val aFromView = TA.toAudioF64 {
        sampleRate = 48000, layout = Audio.Stereo, packing = Audio.Interleaved
      } flippedT

      (* NaN / Inf / headroom > 1.0 preserved losslessly in F64 round-trip *)
      val tSpecial = T.fromList TensorDtype.f64 ([3, 1], [2.5, 0.0 / 0.0, Real.posInf])
      val aSpecial = TA.toAudioF64 {
        sampleRate = 48000, layout = Audio.Mono, packing = Audio.Interleaved
      } tSpecial
      val tSpecialBack = TA.fromAudioF64 aSpecial
    in
      check ("0-frame Interleaved & Planar round-trips preserve shapes",
        T.shape tZero64 = [0, 2] andalso T.shape tZero32 = [2, 0]
        andalso Audio.frameCount aZeroBack = 0 andalso Audio.channelCount aZeroBack = 2);
      check ("F32 Planar fast path and S16 -> F32 conversion accurate",
        T.shape tF32 = [2, 4]
        andalso approx (1.0e~6, Real32.toLarge (T.get (tF32, [0, 3])), 0.75)
        andalso approx (1.0e~6, Real32.toLarge (T.get (tF32, [1, 3])), 0.75)
        andalso T.shape tS16F32 = [2, 1]
        andalso approx (1.0e~4, Real32.toLarge (T.get (tS16F32, [0, 0])), ~1.0)
        andalso approx (1.0e~4, Real32.toLarge (T.get (tS16F32, [1, 0])), 0.5));
      check ("non-contiguous transposed+flipped view converts accurately",
        approx (1.0e~14, Audio.getSampleF64 (aFromView, 0, 0), 0.3)
        andalso approx (1.0e~14, Audio.getSampleF64 (aFromView, 0, 1), ~0.3)
        andalso approx (1.0e~14, Audio.getSampleF64 (aFromView, 2, 0), 0.1));
      check ("F64 round-trip preserves headroom (>1), NaN, and +inf",
        approx (1.0e~14, T.get (tSpecialBack, [0, 0]), 2.5)
        andalso Real.isNan (T.get (tSpecialBack, [1, 0]))
        andalso not (Real.isFinite (T.get (tSpecialBack, [2, 0]))));
      expectErr ("toAudioF64 rejects non-positive sampleRate", E.InvalidShape,
        fn () => TA.toAudioF64 {sampleRate = 0, layout = Audio.Mono, packing = Audio.Interleaved} tSpecial);
      expectErr ("toAudioF64 rejects mismatched channel count", E.ShapeMismatch,
        fn () => TA.toAudioF64 {sampleRate = 48000, layout = Audio.Stereo, packing = Audio.Interleaved} tSpecial);
      expectErr ("toAudioF64 rejects rank-1 tensor", E.ShapeMismatch,
        fn () => TA.toAudioF64 {sampleRate = 48000, layout = Audio.Mono, packing = Audio.Interleaved}
          (T.fromList TensorDtype.f64 ([2], [0.0, 1.0])))
    end

  val tests =
    Test.describe "tensor/audio/bridge"
      [Test.it "audio-bridges" testAudioBridges,
       Test.it "edge-cases-and-views" testEdgeCasesAndViews]
end

structure TensorAudioBridgeTestsMain =
  Main (struct val name = "tensor/audio/bridge" val tests = TensorAudioBridgeTests.tests end)
val () = TensorAudioBridgeTestsMain.main ()
