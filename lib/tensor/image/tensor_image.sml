(* Lossless cross-library tensor bridge between `lib/tensor` and `lib/image`
   (`Image.t`).

   Implements: TENSOR_IMAGE *)
structure TensorImage :> TENSOR_IMAGE =
struct
  datatype image_axis_order = Hwc | Chw

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun checkImageTensorBounds (opName : string, h : int, w : int, ch : int, elemBytes : int) : int =
    let
      val lim = TensorLimits.default
      val hwInf = IntInf.* (IntInf.fromInt h, IntInf.fromInt w)
      val nInf = IntInf.* (hwInf, IntInf.fromInt ch)
      val bytesInf = IntInf.* (nInf, IntInf.fromInt elemBytes)
    in
      if nInf > #maxElements lim orelse nInf > maxIntInf then
        TensorError.fail (TensorError.LimitExceeded,
          opName ^ ": image element count " ^ IntInf.toString nInf ^ " exceeds TensorLimits.maxElements")
      else if bytesInf > #maxBytes lim orelse bytesInf > maxIntInf then
        TensorError.fail (TensorError.LimitExceeded,
          opName ^ ": image tensor byte size " ^ IntInf.toString bytesInf ^ " exceeds TensorLimits.maxBytes")
      else
        IntInf.toInt nInf
    end

  fun fromImageU8 (ord : image_axis_order) (img : Image.t) : Tensor.u8 =
    let
      val w = Image.width img
      val h = Image.height img
      val lay = Image.layout img
      fun fromCompact (ch : int) : Tensor.u8 =
        let
          val _ = checkImageTensorBounds ("fromImageU8", h, w, ch, 1)
          val tHwc = Tensor.fromBytes TensorDtype.u8 {
            shape = [h, w, ch], order = Tensor.COrder, bytes = Image.toCompactBytes img
          }
        in
          case ord of
            Hwc => tHwc
          | Chw => Tensor.contiguous (Tensor.permute (tHwc, [2, 0, 1]))
        end
      fun fromRgba8Expanded () : Tensor.u8 =
        let
          val n = checkImageTensorBounds ("fromImageU8", h, w, 4, 1)
          val arr = Word8Array.array (n, 0w0)
          val hw = h * w
          fun loopY y =
            if y >= h then ()
            else
              let
                fun loopX x =
                  if x >= w then ()
                  else
                    let
                      val (r, g, b, a) = Image.getRgba8 (img, x, y)
                      val pix = y * w + x
                    in
                      case ord of
                        Hwc =>
                          let val base = pix * 4
                          in
                            Word8Array.update (arr, base, r);
                            Word8Array.update (arr, base + 1, g);
                            Word8Array.update (arr, base + 2, b);
                            Word8Array.update (arr, base + 3, a)
                          end
                      | Chw =>
                          (Word8Array.update (arr, pix, r);
                           Word8Array.update (arr, pix + hw, g);
                           Word8Array.update (arr, pix + 2 * hw, b);
                           Word8Array.update (arr, pix + 3 * hw, a));
                      loopX (x + 1)
                    end
              in loopX 0; loopY (y + 1) end
          val () = loopY 0
          val shp = case ord of Hwc => [h, w, 4] | Chw => [4, h, w]
        in
          Tensor.fromBytes TensorDtype.u8 {shape = shp, order = Tensor.COrder, bytes = Word8Array.vector arr}
        end
    in
      case lay of
        Image.Gray8 => fromCompact 1
      | Image.GrayAlpha8 => fromCompact 2
      | Image.Rgb8 => fromCompact 3
      | Image.Rgba8 => fromCompact 4
      | Image.Cmyk8 => fromCompact 4
      | Image.Bgra8 => fromRgba8Expanded ()
      | Image.Indexed8 _ => fromRgba8Expanded ()
      | _ =>
          TensorError.fail (TensorError.UnsupportedDtype,
            "fromImageU8: image layout is not 8-bit (use fromImageF32 or fromImageF64)")
    end

  fun toImageU8 {order : image_axis_order, colorSpace : Image.color_space, alpha : Image.alpha_mode}
                (t : Tensor.u8) : Image.t =
    let
      val (h, w, c) =
        case (order, Tensor.shape t) of
          (Hwc, [h0, w0, c0]) => (h0, w0, c0)
        | (Chw, [c0, h0, w0]) => (h0, w0, c0)
        | _ => TensorError.fail (TensorError.ShapeMismatch,
                 "toImageU8: expected rank-3 [H, W, C] or [C, H, W] u8 tensor")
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
      val tHwc =
        case order of
          Hwc => t
        | Chw => Tensor.contiguous (Tensor.permute (t, [1, 2, 0]))
      val bytes = Tensor.toCompactBytes tHwc
      fun buildImg l =
        Image.fromBytes {
          width = w, height = h, layout = l,
          colorSpace = colorSpace, alpha = alpha, bytes = bytes
        }
    in
      buildImg lay
      handle Image.ImageError {code = Image.IncompatibleColorSpace, message} =>
        (case (c, colorSpace) of
           (4, Image.IccProfile _) =>
             (buildImg Image.Cmyk8
              handle Image.ImageError {message = m2, ...} =>
                TensorError.fail (TensorError.InvalidShape, "toImageU8: " ^ m2))
         | _ => TensorError.fail (TensorError.InvalidShape, "toImageU8: " ^ message))
      | Image.ImageError {message, ...} =>
          TensorError.fail (TensorError.InvalidShape, "toImageU8: " ^ message)
    end

  fun fromImageF64 (ord : image_axis_order) (img : Image.t) : Tensor.f64 =
    let
      val w = Image.width img
      val h = Image.height img
      val ch = Image.channelCount (Image.layout img)
      val n = checkImageTensorBounds ("fromImageF64", h, w, ch, 8)
      val arr = RealArray.array (n, 0.0)
      val hw = h * w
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
            | Chw => hw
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
    let
      val w = Image.width img
      val h = Image.height img
      val lay = Image.layout img
      val ch = Image.channelCount lay
      val n = checkImageTensorBounds ("fromImageF32", h, w, ch, 4)
    in
      case lay of
        Image.Float32x4 =>
          let
            val tHwc = Tensor.fromBytes TensorDtype.f32 {
              shape = [h, w, 4], order = Tensor.COrder, bytes = Image.toCompactBytes img
            }
          in
            case ord of
              Hwc => tHwc
            | Chw => Tensor.contiguous (Tensor.permute (tHwc, [2, 0, 1]))
          end
      | _ =>
          let
            val arr = Word8Array.array (n * 4, 0w0)
            val hw = h * w
            fun putF32 (idx, v) =
              PackReal32Little.update (arr, idx, Real32.fromLarge IEEEReal.TO_NEAREST v)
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
                  | Chw => hw
              in
                case ch of
                  1 => putF32 (base, c0)
                | 2 => (putF32 (base, c0);
                        putF32 (base + step, c3))
                | 3 => (putF32 (base, c0);
                        putF32 (base + step, c1);
                        putF32 (base + 2 * step, c2))
                | _ => (putF32 (base, c0);
                        putF32 (base + step, c1);
                        putF32 (base + 2 * step, c2);
                        putF32 (base + 3 * step, c3))
              end
            fun loopY y =
              if y >= h then ()
              else
                let fun loopX x = if x >= w then () else (writePixel (x, y); loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
            val shp = case ord of Hwc => [h, w, ch] | Chw => [ch, h, w]
          in
            Tensor.fromBytes TensorDtype.f32 {
              shape = shp, order = Tensor.COrder, bytes = Word8Array.vector arr
            }
          end
    end
end
