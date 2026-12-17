(* libraries: test/unit audio wav *)
(* Deterministic micro-benchmark for lib/audio and lib/wav
   (docs/plans/lib/audio.md, M9). *)
structure WavBench =
struct
  val check = Expect.that

  fun benchPipeline () =
    let
      val clip = Audio.tabulate {frames = 4800, sampleRate = 48000, format = Audio.F32, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 660.0) * Real.fromInt i / 48000.0))
      val ok = ref true
      fun lp 0 = ()
        | lp k =
            let
              val s16 = AudioConvert.convertWith {format = Audio.S16, packing = Audio.Interleaved, dither = AudioConvert.Tpdf, scale = AudioConvert.AsymmetricFullScale, seed = SOME (Word64.fromInt k)} clip
              val res = AudioResample.resample {targetRate = 44100, quality = AudioResample.mediumQuality} s16
              val wavB = Wav.encode res
              val rt = Wav.decode wavB
            in
              if Audio.frameCount rt <> 4410 then ok := false else ();
              lp (k - 1)
            end
      val () = lp 10
    in
      check ("10x F32->TPDF S16 + KaiserSinc 48->44.1 kHz + WAV encode/decode pipeline", !ok)
    end

  val tests = Test.describe "wav/bench" [Test.it "wav-pipeline-10x" benchPipeline]
end

structure WavBenchMain = Main (struct val name = "wav/bench" val tests = WavBench.tests end)
val () = WavBenchMain.main ()
