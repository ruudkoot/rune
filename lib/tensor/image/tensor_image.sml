(* Lossless cross-library tensor bridge between `lib/tensor` and `lib/image`
   (`Image.t`).

   Implements: TENSOR_IMAGE *)
structure TensorImage :> TENSOR_IMAGE =
struct
  datatype image_axis_order = Hwc | Chw

  fun fromImageU8 (ord : image_axis_order) (img : Image.t) : Tensor.u8 =
    let
      val w = Image.width img
      val h = Image.height img
      val lay = Image.layout img
      val tHwc =
        case lay of
          Image.Gray8 =>
            Tensor.fromBytes TensorDtype.u8 {shape = [h, w, 1], order = Tensor.COrder, bytes = Image.toCompactBytes img}
        | Image.GrayAlpha8 =>
            Tensor.fromBytes TensorDtype.u8 {shape = [h, w, 2], order = Tensor.COrder, bytes = Image.toCompactBytes img}
        | Image.Rgb8 =>
            Tensor.fromBytes TensorDtype.u8 {shape = [h, w, 3], order = Tensor.COrder, bytes = Image.toCompactBytes img}
        | Image.Rgba8 =>
            Tensor.fromBytes TensorDtype.u8 {shape = [h, w, 4], order = Tensor.COrder, bytes = Image.toCompactBytes img}
        | Image.Cmyk8 =>
            Tensor.fromBytes TensorDtype.u8 {shape = [h, w, 4], order = Tensor.COrder, bytes = Image.toCompactBytes img}
        | Image.Bgra8 =>
            let
              val arr = Word8Array.array (h * w * 4, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    fun loopX x =
                      if x >= w then ()
                      else
                        let
                          val (r, g, b, a) = Image.getRgba8 (img, x, y)
                          val base = (y * w + x) * 4
                        in
                          Word8Array.update (arr, base, r);
                          Word8Array.update (arr, base + 1, g);
                          Word8Array.update (arr, base + 2, b);
                          Word8Array.update (arr, base + 3, a);
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in
              Tensor.fromBytes TensorDtype.u8 {shape = [h, w, 4], order = Tensor.COrder, bytes = Word8Array.vector arr}
            end
        | Image.Indexed8 _ =>
            let
              val arr = Word8Array.array (h * w * 4, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    fun loopX x =
                      if x >= w then ()
                      else
                        let
                          val (r, g, b, a) = Image.getRgba8 (img, x, y)
                          val base = (y * w + x) * 4
                        in
                          Word8Array.update (arr, base, r);
                          Word8Array.update (arr, base + 1, g);
                          Word8Array.update (arr, base + 2, b);
                          Word8Array.update (arr, base + 3, a);
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in
              Tensor.fromBytes TensorDtype.u8 {shape = [h, w, 4], order = Tensor.COrder, bytes = Word8Array.vector arr}
            end
        | _ =>
            TensorError.fail (TensorError.UnsupportedDtype,
              "fromImageU8: image layout is not 8-bit (use fromImageF32 or fromImageF64)")
    in
      case ord of
        Hwc => tHwc
      | Chw => Tensor.contiguous (Tensor.permute (tHwc, [2, 0, 1]))
    end

  fun toImageU8 {order : image_axis_order, colorSpace : Image.color_space, alpha : Image.alpha_mode}
                (t : Tensor.u8) : Image.t =
    let
      val tHwc =
        case (order, Tensor.shape t) of
          (Hwc, [_, _, _]) => t
        | (Chw, [_, _, _]) => Tensor.contiguous (Tensor.permute (t, [1, 2, 0]))
        | _ => TensorError.fail (TensorError.ShapeMismatch,
                 "toImageU8: expected rank-3 [H, W, C] or [C, H, W] u8 tensor")
      val (h, w, c) =
        case Tensor.shape tHwc of
          [h0, w0, c0] => (h0, w0, c0)
        | _ => (0, 0, 0)
      val () =
        if h <= 0 orelse w <= 0 then
          TensorError.fail (TensorError.InvalidShape, "toImageU8: height and width must be positive")
        else ()
      val lay =
        case c of
          1 => Image.Gray8
        | 2 => Image.GrayAlpha8
        | 3 => Image.Rgb8
        | 4 => (case colorSpace of Image.DeviceCmyk => Image.Cmyk8 | _ => Image.Rgba8)
        | _ => TensorError.fail (TensorError.ShapeMismatch,
                 "toImageU8: unsupported channel count " ^ Int.toString c ^ " (expected 1..4)")
      val bytes = Tensor.toCompactBytes tHwc
    in
      Image.fromBytes {
        width = w, height = h, layout = lay,
        colorSpace = colorSpace, alpha = alpha, bytes = bytes
      }
      handle Image.ImageError {message, ...} =>
        TensorError.fail (TensorError.InvalidShape, "toImageU8: " ^ message)
    end

  fun fromImageF64 (ord : image_axis_order) (img : Image.t) : Tensor.f64 =
    let
      val w = Image.width img
      val h = Image.height img
      val ch = Image.channelCount (Image.layout img)
      val arr = RealArray.array (h * w * ch, 0.0)
      fun writePixel (x, y) =
        let
          val (c0, c1, c2, c3) = Image.getChannelsF64 (img, x, y)
          val base =
            case ord of
              Hwc => (y * w + x) * ch
            | Chw => y * w + x
          val step =
            case ord of
              Hwc => 1
            | Chw => h * w
        in
          case ch of
            1 => RealArray.update (arr, base, c0)
          | 2 => (RealArray.update (arr, base, c0);
                  RealArray.update (arr, base + step, c3))
          | 3 => (RealArray.update (arr, base, c0);
                  RealArray.update (arr, base + step, c1);
                  RealArray.update (arr, base + 2 * step, c2))
          | _ => (RealArray.update (arr, base, c0);
                  RealArray.update (arr, base + step, c1);
                  RealArray.update (arr, base + 2 * step, c2);
                  RealArray.update (arr, base + 3 * step, c3))
        end
      fun loopY y =
        if y >= h then ()
        else
          let fun loopX x = if x >= w then () else (writePixel (x, y); loopX (x + 1))
          in loopX 0; loopY (y + 1) end
      val () = loopY 0
      val shp = case ord of Hwc => [h, w, ch] | Chw => [ch, h, w]
    in
      Tensor.fromRealVector (shp, RealArray.vector arr)
    end

  fun fromImageF32 (ord : image_axis_order) (img : Image.t) : Tensor.f32 =
    Tensor.cast TensorDtype.f32 (fromImageF64 ord img)
end
