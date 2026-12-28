(* Lossless cross-library tensor bridge between `lib/tensor` and `lib/image`
   (`Image.t`) for HWC/CHW 8-bit and normalized floating-point formats.

   Supports `[H, W, C]` (`Hwc`) and `[C, H, W]` (`Chw`) axis orders, `Bgra8`
   reordering, and `Indexed8` palette expansion.

   Area: Numerical computing and statistics

   Equivalents: PIL/Pillow `numpy.asarray(img)`; PyTorch
   `torchvision.transforms.functional.to_tensor`. *)
signature TENSOR_IMAGE =
sig
  (* Channel axis placement for 3-D image tensors. *)
  datatype image_axis_order =
      Hwc (* Height x Width x Channels (`[H, W, C]`). *)
    | Chw (* Channels x Height x Width (`[C, H, W]`). *)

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
end
