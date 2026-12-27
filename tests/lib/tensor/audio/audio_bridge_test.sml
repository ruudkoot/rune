(* libraries: test/unit audio tensor tensor/audio *)
(* Black-box acceptance tests for TensorAudio:
   Audio.t (Interleaved/Planar, fromAudioF64/fromAudioF32/toAudioF64). *)
structure TensorAudioBridgeTests =
struct
  structure T = Tensor
  structure TA = TensorAudio

  val check = Expect.that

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

  val tests =
    Test.describe "tensor/audio/bridge"
      [Test.it "audio-bridges" testAudioBridges]
end

structure TensorAudioBridgeTestsMain =
  Main (struct val name = "tensor/audio/bridge" val tests = TensorAudioBridgeTests.tests end)
val () = TensorAudioBridgeTestsMain.main ()
