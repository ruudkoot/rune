(* Sample-format conversion with deterministic dithering, ITU-R BS.775 channel
   remixing, and stateless amplitude/gain/fading/mixing utilities over `Audio.t`.

   Counterpart to `IMAGE_CONVERT`.

   Area: Audio and MIDI

   See also: `AUDIO`, `AUDIO_RESAMPLE`, `RANDOM` *)
signature AUDIO_CONVERT =
sig
  (* ---- Types ---- *)

  (* Quantization and dithering strategy when narrowing precision into an integer PCM format. *)
  datatype dither =
      Truncate      (* Truncate toward zero without dithering. *)
    | RoundNearest  (* Deterministic nearest-level rounding without dithering. *)
    | Rpdf          (* Rectangular PDF dither (`[-0.5, +0.5)` LSB). *)
    | Tpdf          (* Triangular PDF dither (`[-1.0, +1.0)` LSB, studio standard). *)
    | TpdfHighPass  (* High-pass TPDF dither with first-order noise-shaping error feedback. *)

  (* Integer PCM full-scale mapping convention. *)
  datatype scale_mode =
      AsymmetricFullScale  (* Standard `libsndfile`/FFmpeg scale (`-1.0 = -2^(N-1)`, `+1.0` clamps to `2^(N-1)-1`). *)
    | Symmetric            (* Symmetric scale (`+/-1.0 = +/-(2^(N-1)-1)`). *)

  (* Fade envelope curve shape for `fadeIn` and `fadeOut`. *)
  datatype fade_curve =
      Linear      (* Linear amplitude ramp `t`. *)
    | EqualPower  (* Quarter-sine / quarter-cosine constant-power curve. *)
    | Cosine      (* Raised-cosine S-curve `0.5 * (1 - cos(pi * t))`. *)

  (* Full configuration record for `convertWith`. *)
  type options = {
    format : Audio.sample_format, (* Target sample format. *)
    packing : Audio.packing,      (* Target channel packing (`Interleaved` or `Planar`). *)
    dither : dither,              (* Quantization / dithering strategy. *)
    scale : scale_mode,           (* Integer PCM scaling convention. *)
    seed : Word64.word option     (* Optional deterministic PRNG seed (`NONE` uses fixed default seed). *)
  }

  (* ---- Sample-Format & Packing Conversion ---- *)

  (* `convertFormat fmt a` converts `a` to `fmt` preserving packing and channel layout using `RoundNearest` and `AsymmetricFullScale`.

     Example: `let val a = Audio.tabulate {frames = 4, sampleRate = 48000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} (fn (i, _) => Real.fromInt i * 0.25) val b = convertFormat Audio.S16 a in Audio.sampleFormat b = Audio.S16 andalso Audio.maxSampleDiffF64 (a, b) < 1.0e~4 end` *)
  val convertFormat : Audio.sample_format -> Audio.t -> Audio.t

  (* `convertWith opts a` converts `a` with explicit format, packing, dithering, scaling, and optional PRNG seed. *)
  val convertWith : options -> Audio.t -> Audio.t

  (* ---- Channel Remixing (ITU-R BS.775 Downmix / Upmix / Matrix) ---- *)

  (* `remixMatrix {layout, matrix} a` remixes `a` through an explicit `dstChannels x srcChannels` gain matrix.

     Raises: `Audio.AudioError` (`IncompatibleSpec`) if matrix dimensions do not match `layout` and `Audio.channelCount a`. *)
  val remixMatrix : {layout : Audio.channel_layout, matrix : real list list} -> Audio.t -> Audio.t

  (* `remixChannels targetLayout a` converts `a` to `targetLayout` using standard ITU-R BS.775 / ATSC A/52 downmix and upmix rules.

     Supports `Mono <-> Stereo`, `Quad -> Stereo/Mono`, `Surround51/51Side -> Stereo/Mono`, `Surround71 -> Surround51/Stereo/Mono`, and arbitrary discrete folddowns. *)
  val remixChannels : Audio.channel_layout -> Audio.t -> Audio.t

  (* `toMono a` mixes `a` down to a `Mono` clip using `remixChannels Audio.Mono`. *)
  val toMono : Audio.t -> Audio.t

  (* `toStereo a` converts `a` to a `Stereo` clip using `remixChannels Audio.Stereo`. *)
  val toStereo : Audio.t -> Audio.t

  (* ---- Stateless Amplitude, Mixing & Trimming Utilities ---- *)

  (* `applyGainLinear gain a` multiplies every sample of `a` by linear factor `gain`. *)
  val applyGainLinear : real -> Audio.t -> Audio.t

  (* `applyGainDb db a` scales every sample of `a` by `10^(db / 20)`. *)
  val applyGainDb : real -> Audio.t -> Audio.t

  (* `normalizePeak {targetDbfs} a` scales `a` so its peak reaches `targetDbfs` (returns `a` unchanged if silent). *)
  val normalizePeak : {targetDbfs : real} -> Audio.t -> Audio.t

  (* `removeDcOffset a` subtracts each channel's arithmetic mean DC offset independently. *)
  val removeDcOffset : Audio.t -> Audio.t

  (* `fadeIn {frames, curve} a` applies a fade-in ramp over the first `frames` frames of `a`. *)
  val fadeIn : {frames : int, curve : fade_curve} -> Audio.t -> Audio.t

  (* `fadeOut {frames, curve} a` applies a fade-out ramp over the last `frames` frames of `a`. *)
  val fadeOut : {frames : int, curve : fade_curve} -> Audio.t -> Audio.t

  (* `mix tracks` sums `(gain, clip)` pairs sharing sample rate and channel count into one clip of length equal to the longest track.

     Raises: `Audio.AudioError` (`IncompatibleSpec`) if `tracks` is empty or sample rates/channel counts differ. *)
  val mix : (real * Audio.t) list -> Audio.t

  (* `trimSilence {threshold} a` trims leading and trailing frames whose peak across all channels is `<= threshold`. *)
  val trimSilence : {threshold : real} -> Audio.t -> Audio.t
end
