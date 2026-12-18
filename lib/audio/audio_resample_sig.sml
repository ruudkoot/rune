(* High-quality sample-rate conversion over `Audio.t`: zero-order hold, linear,
   cubic Hermite, and anti-aliased polyphase Kaiser-windowed sinc resampling.

   Area: Audio and MIDI

   See also: `AUDIO`, `AUDIO_CONVERT`, `RATIONAL` *)
signature AUDIO_RESAMPLE =
sig
  (* Resampling interpolation kernel and quality preset. *)
  datatype quality =
      ZeroOrderHold                           (* Nearest-neighbor sample hold (fastest). *)
    | Linear                                  (* Piece-wise linear interpolation. *)
    | CubicHermite                            (* 4-point Catmull-Rom cubic Hermite interpolation. *)
    | KaiserSinc of {halfTaps : int, beta : real} (* Anti-aliased Kaiser-windowed sinc (`halfTaps >= 4`, `beta > 0.0`). *)

  (* Standard mastering preset (`KaiserSinc {halfTaps = 32, beta = 9.0}`, >90 dB stopband attenuation). *)
  val highQuality : quality

  (* Balanced realtime preset (`KaiserSinc {halfTaps = 16, beta = 7.0}`, >70 dB stopband attenuation). *)
  val mediumQuality : quality

  (* `resample {targetRate, quality} a` resamples `a` to `targetRate` Hz preserving sample format, layout, and packing.

     Returns `a` unchanged in O(1) when `targetRate = Audio.sampleRate a`.

     Raises: `Audio.AudioError` (`InvalidSampleRate`) if `targetRate <= 0`.

     Example: `let val a = Audio.silence {frames = 441, sampleRate = 44100, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val b = resample {targetRate = 48000, quality = Linear} a in Audio.sampleRate b = 48000 andalso Audio.frameCount b = 480 end` *)
  val resample : {targetRate : int, quality : quality} -> Audio.t -> Audio.t

  (* `resampleRatio {ratio, quality} a` resamples `a` by exact `Rational.t` ratio `dstFrames / srcFrames`, scaling `sampleRate` accordingly. *)
  val resampleRatio : {ratio : Rational.t, quality : quality} -> Audio.t -> Audio.t
end
