(* Synthesize harmonic chords into Audio.Buffer, apply equal-power fade,
   resample 44.1 kHz -> 48 kHz via Kaiser-windowed sinc, and encode 24-bit
   WAVEFORMATEXTENSIBLE + RF64 WAV. *)
structure SynthAndResample =
struct
  fun main () =
    let
      val buf = Audio.Buffer.create {frames = 4410, sampleRate = 44100, format = Audio.F32, layout = Audio.Stereo, packing = Audio.Interleaved}
      val () =
        let
          fun lp i =
            if i >= 4410 then ()
            else
              let
                val t = Real.fromInt i / 44100.0
                val l = 0.3 * Math.sin (2.0 * Math.pi * 440.0 * t) + 0.2 * Math.sin (2.0 * Math.pi * 659.25 * t)
                val r = 0.3 * Math.sin (2.0 * Math.pi * 554.37 * t) + 0.2 * Math.sin (2.0 * Math.pi * 880.0 * t)
              in
                Audio.Buffer.setSampleF64 (buf, i, 0, l);
                Audio.Buffer.setSampleF64 (buf, i, 1, r);
                lp (i + 1)
              end
        in lp 0 end
      val shaped = AudioConvert.fadeOut {frames = 441, curve = AudioConvert.EqualPower}
                     (AudioConvert.fadeIn {frames = 441, curve = AudioConvert.EqualPower} (Audio.Buffer.snapshot buf))
      val res48 = AudioResample.resample {targetRate = 48000, quality = AudioResample.mediumQuality} shaped
      val s24 = AudioConvert.convertFormat Audio.S24 res48
      val rf64 = Wav.encodeWith {container = SOME Wav.Rf64Wave, encoding = Wav.Pcm, extensible = SOME true, blockAlign = NONE, emitPeak = true, metadata = Wav.defaultMetadata} s24
      val hdr = Wav.inspectHeader rf64
    in
      if #container hdr <> Wav.Rf64Wave orelse #sampleRate hdr <> 48000 orelse #frameCount hdr <> IntInf.fromInt 4800 then
        raise Fail "synth_and_resample: verification failed"
      else
        print ("audio/synth_and_resample: rf64Bytes=" ^ Int.toString (Word8Vector.length rf64) ^ " rate=48000 frames=4800\n")
    end
end

val () = SynthAndResample.main ()
