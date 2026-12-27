(* Lossless cross-library tensor bridge between `lib/tensor` and `lib/audio`
   (`Audio.t`) supporting interleaved `[frames, ch]` and planar `[ch, frames]`
   layouts.

   Area: Numerical computing and statistics

   Equivalents: PyTorch `torchaudio.load` / `torchaudio.save`;
   SciPy `scipy.io.wavfile`. *)
signature TENSOR_AUDIO =
sig
  (* `fromAudioF64 a` extracts normalized `f64` samples (`[frames, ch]` or `[ch, frames]`). *)
  val fromAudioF64 : Audio.t -> Tensor.f64

  (* `fromAudioF32 a` extracts normalized `f32` samples (`[frames, ch]` or `[ch, frames]`). *)
  val fromAudioF32 : Audio.t -> Tensor.f32

  (* `toAudioF64 {sampleRate, layout, packing} t` converts a 2-D `f64` tensor to `Audio.t`.

     Raises: `TensorError` with `ShapeMismatch` or `InvalidShape` on invalid rank or rate. *)
  val toAudioF64 : {
    sampleRate : int,
    layout : Audio.channel_layout,
    packing : Audio.packing
  } -> Tensor.f64 -> Audio.t
end
