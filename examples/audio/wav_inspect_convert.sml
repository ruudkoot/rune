(* O(1) Wav.inspectHeader, WAV decode, peak/RMS dBFS metrics, ITU-R BS.775
   5.1 -> Stereo downmix, and F32 -> S16 TPDF-dithered conversion. *)
structure WavInspectConvert =
struct
  fun main () =
    let
      val src51 = Audio.tabulate {frames = 4800, sampleRate = 48000, format = Audio.F32, layout = Audio.Surround51, packing = Audio.Interleaved}
        (fn (i, c) =>
          let val f = 220.0 * Real.fromInt (c + 1)
          in 0.25 * Math.sin (2.0 * Math.pi * f * Real.fromInt i / 48000.0) end)
      val wavBytes = Wav.encode src51
      val hdr = Wav.inspectHeader wavBytes
      val decoded = Wav.decode wavBytes
      val stereo = AudioConvert.normalizePeak {targetDbfs = ~3.0} (AudioConvert.toStereo decoded)
      val s16 = AudioConvert.convertWith {
        format = Audio.S16, packing = Audio.Interleaved,
        dither = AudioConvert.Tpdf, scale = AudioConvert.AsymmetricFullScale, seed = SOME 0w1
      } stereo
      val snr = Audio.snrDb (stereo, s16)
    in
      if not (#extensible hdr) orelse #channels hdr <> 6 orelse snr < 80.0 then
        raise Fail "wav_inspect_convert: verification failed"
      else
        print ("audio/wav_inspect_convert: 5.1->Stereo S16 TPDF snr=" ^ Real.fmt (StringCvt.FIX (SOME 1)) snr
               ^ "dB peak=" ^ Real.fmt (StringCvt.FIX (SOME 1)) (Audio.peakDbfs s16) ^ "dBFS\n")
    end
end

val () = WavInspectConvert.main ()
