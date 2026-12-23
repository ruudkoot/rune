(* Lossless cross-library tensor bridges between `lib/tensor` and `Image.t`,
   `Audio.t`, zero-copy `RelCol.col_data`, and certified `RealBall.t` /
   `ComplexBall.t` matrices (`BallLinAlg`).

   External equivalents: PIL/Pillow numpy.asarray(img), torchaudio / scipy.io.wavfile,
   Pandas/Polars `to_numpy`, Arb/Flint matrix wrappers.

   Area: Mathematics, time, and finance *)
signature TENSOR_BRIDGE =
sig
  (* Channel axis placement for 3-D image tensors. *)
  datatype image_axis_order =
      Hwc (* Height x Width x Channels (`[H, W, C]`). *)
    | Chw (* Channels x Height x Width (`[C, H, W]`). *)

  (* ---- Image Bridges (`lib/image`) ---- *)

  (* `fromImageU8 order img` converts an 8-bit `Image.t` to `[H, W, C]` or `[C, H, W]` `u8`.

     Resolves `Bgra8` to logical RGBA order and expands `Indexed8` palettes.

     Raises: `TensorError` with `UnsupportedDtype` on 16-bit or floating-point image layouts. *)
  val fromImageU8 : image_axis_order -> Image.t -> Tensor.u8

  (* `toImageU8 {order, colorSpace, alpha} t` converts an `[H, W, C]` or `[C, H, W]` `u8` tensor to `Image.t`.

     Raises: `TensorError` with `InvalidShape` or `ShapeMismatch` on invalid shape or metadata. *)
  val toImageU8 : {
    order : image_axis_order,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode
  } -> Tensor.u8 -> Image.t

  (* `fromImageF32 order img` converts any `Image.t` to normalized `f32` channels. *)
  val fromImageF32 : image_axis_order -> Image.t -> Tensor.f32

  (* `fromImageF64 order img` converts any `Image.t` to normalized `f64` channels. *)
  val fromImageF64 : image_axis_order -> Image.t -> Tensor.f64

  (* ---- Audio Bridges (`lib/audio`) ---- *)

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

  (* ---- Relational Column Bridges (`lib/relation`) ---- *)

  (* `fromRelColF64 d` wraps a non-null `RelCol.KReal` column as 1-D `f64` in O(1) zero-copy.

     Raises: `TensorError` with `UnsupportedDtype` or `InvalidFormat` if non-real or nullable. *)
  val fromRelColF64 : RelCol.col_data -> Tensor.f64

  (* `toRelColF64 (col, t)` wraps 1-D `f64` tensor `t` as a `RelCol.col_data` in O(1) if contiguous.

     Raises: `TensorError` with `ShapeMismatch` if `t` is not 1-D. *)
  val toRelColF64 : real RelCol.col * Tensor.f64 -> RelCol.col_data

  (* ---- Certified Ball Linear Algebra Bridges (`lib/realinf`) ---- *)

  (* `realBallDtype prec` constructs a `RealBall.t` field witness operating at `prec` bits.

     Raises: `TensorError` with `InvalidShape` if `prec <= 0`. *)
  val realBallDtype : int -> RealBall.t TensorDtype.dtype

  (* `complexBallDtype prec` constructs a `ComplexBall.t` field witness operating at `prec` bits.

     Raises: `TensorError` with `InvalidShape` if `prec <= 0`. *)
  val complexBallDtype : int -> ComplexBall.t TensorDtype.dtype

  (* `toBallMat t` converts a non-empty 2-D `RealBall.t` tensor to `BallLinAlg.real_mat`.

     Raises: `TensorError` with `ShapeMismatch` or `LimitExceeded`. *)
  val toBallMat : RealBall.t Tensor.t -> BallLinAlg.real_mat

  (* `fromBallMat prec m` converts `BallLinAlg.real_mat` `m` into a 2-D tensor at precision `prec`. *)
  val fromBallMat : int -> BallLinAlg.real_mat -> RealBall.t Tensor.t

  (* `toComplexBallMat t` converts a non-empty 2-D `ComplexBall.t` tensor to `BallLinAlg.complex_mat`.

     Raises: `TensorError` with `ShapeMismatch` or `LimitExceeded`. *)
  val toComplexBallMat : ComplexBall.t Tensor.t -> BallLinAlg.complex_mat

  (* `fromComplexBallMat prec m` converts `BallLinAlg.complex_mat` `m` into a 2-D tensor at precision `prec`. *)
  val fromComplexBallMat : int -> BallLinAlg.complex_mat -> ComplexBall.t Tensor.t
end
