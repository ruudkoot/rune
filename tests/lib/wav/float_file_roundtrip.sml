(* libraries: test/unit audio wav *)
(* Regression test: Wav.encodeFile, Wav.writeFile, and Wav.writeAtomic must
   preserve floating-point sample formats (Audio.F32 / Audio.F64) identically
   to Wav.encode rather than quantizing to PCM. *)
structure WavFloatFileRoundtripTests =
struct
  val check = Expect.that

  fun testFloatFilePreservation () =
    let
      val f32 = Audio.tabulate {frames = 32, sampleRate = 48000, format = Audio.F32, layout = Audio.Surround51, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (Real.fromInt (i + c) * 0.1))
      val f64 = Audio.tabulate {frames = 32, sampleRate = 48000, format = Audio.F64, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.25 * Math.cos (Real.fromInt (i + c) * 0.1))
      fun roundtripWith (writeFn, a, suffix) =
        let
          val p = OS.FileSys.tmpName () ^ suffix
          val () = writeFn p a
          val rt = Wav.decodeFile p
          val () = (OS.FileSys.remove p handle _ => ())
        in
          Audio.sampleFormat rt = Audio.sampleFormat a
          andalso Audio.toCompactBytes rt = Audio.toCompactBytes a
        end
    in
      check ("Wav.encodeFile preserves Audio.F32 and Audio.F64",
             roundtripWith (Wav.encodeFile, f32, "_enc_f32.wav")
             andalso roundtripWith (Wav.encodeFile, f64, "_enc_f64.wav"));
      check ("Wav.writeFile preserves Audio.F32 and Audio.F64",
             roundtripWith (Wav.writeFile, f32, "_wr_f32.wav")
             andalso roundtripWith (Wav.writeFile, f64, "_wr_f64.wav"));
      check ("Wav.writeAtomic preserves Audio.F32 and Audio.F64",
             roundtripWith (Wav.writeAtomic, f32, "_at_f32.wav")
             andalso roundtripWith (Wav.writeAtomic, f64, "_at_f64.wav"))
    end

  val tests =
    Test.describe "wav/float_file_roundtrip"
      [Test.it "float-file-preservation" testFloatFilePreservation]
end

structure WavFloatFileRoundtripMain = Main (struct val name = "wav/float_file_roundtrip" val tests = WavFloatFileRoundtripTests.tests end)
val () = WavFloatFileRoundtripMain.main ()
