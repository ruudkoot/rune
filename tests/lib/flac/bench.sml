(* libraries: test/unit audio flac *)
(* Deterministic micro-benchmark for lib/flac (docs/plans/lib/flac.md, M7). *)
structure FlacBench =
struct
  val check = Expect.that

  fun benchEncodeDecode () =
    let
      val clip = Audio.tabulate {frames = 4096, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.6 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 659.25) * Real.fromInt i / 48000.0))
      val ok = ref true
      fun lp 0 = ()
        | lp k =
            let
              val enc = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} clip
              val dec = Flac.decodeWithLimits Flac.strictLimits enc
            in
              if Audio.frameCount dec <> 4096 orelse Word8Vector.length enc > 8192 then ok := false else ();
              lp (k - 1)
            end
      val () = lp 5
    in
      check ("5x 4096-frame stereo S16 LPC level-5 FLAC encode + strict CRC/MD5 decode (<50% size)", !ok)
    end

  val tests = Test.describe "flac/bench" [Test.it "flac-encode-decode-5x" benchEncodeDecode]
end

structure FlacBenchMain = Main (struct val name = "flac/bench" val tests = FlacBench.tests end)
val () = FlacBenchMain.main ()
