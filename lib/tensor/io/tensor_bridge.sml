(* Lossless cross-library tensor bridges between `lib/tensor` and `Image.t`,
   `Audio.t`, zero-copy `RelCol.col_data`, and certified `RealBall.t` /
   `ComplexBall.t` matrices (`BallLinAlg`).

   Implements: TENSOR_BRIDGE *)
structure TensorBridge :> TENSOR_BRIDGE =
struct
  datatype image_axis_order = Hwc | Chw

  (* ---- Image Bridges ---- *)

  fun fromImageU8 (ord : image_axis_order) (img : Image.t) : Tensor.u8 =
    let
      val w = Image.width img
      val h = Image.height img
      val lay = Image.layout img
      val ch = Image.channelCount lay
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
      val _ = ch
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
          (Hwc, [h, w, c]) => t
        | (Chw, [c, h, w]) => Tensor.contiguous (Tensor.permute (t, [1, 2, 0]))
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

  (* ---- Audio Bridges ---- *)

  fun fromAudioF64 (a : Audio.t) : Tensor.f64 =
    let
      val fr = Audio.frameCount a
      val ch = Audio.channelCount a
      val pk = Audio.packing a
      val arr = RealArray.array (fr * ch, 0.0)
      val shp =
        case pk of
          Audio.Interleaved =>
            let
              fun loopF f =
                if f >= fr then ()
                else
                  let
                    val base = f * ch
                    fun loopC c =
                      if c >= ch then ()
                      else (RealArray.update (arr, base + c, Audio.getSampleF64 (a, f, c)); loopC (c + 1))
                  in loopC 0; loopF (f + 1) end
              val () = loopF 0
            in
              [fr, ch]
            end
        | Audio.Planar =>
            let
              fun loopC c =
                if c >= ch then ()
                else
                  let
                    val base = c * fr
                    fun loopF f =
                      if f >= fr then ()
                      else (RealArray.update (arr, base + f, Audio.getSampleF64 (a, f, c)); loopF (f + 1))
                  in loopF 0; loopC (c + 1) end
              val () = loopC 0
            in
              [ch, fr]
            end
    in
      Tensor.fromRealVector (shp, RealArray.vector arr)
    end

  fun fromAudioF32 (a : Audio.t) : Tensor.f32 =
    Tensor.cast TensorDtype.f32 (fromAudioF64 a)

  fun toAudioF64 {sampleRate : int, layout : Audio.channel_layout, packing : Audio.packing}
                 (t : Tensor.f64) : Audio.t =
    let
      val expectedCh =
        Audio.layoutChannelCount layout
        handle Audio.AudioError {message, ...} =>
          TensorError.fail (TensorError.InvalidShape, "toAudioF64: " ^ message)
      val (d0, d1) =
        case Tensor.shape t of
          [a, b] => (a, b)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "toAudioF64: expected rank-2 f64 tensor")
      val (frames, ch) =
        case packing of
          Audio.Interleaved => (d0, d1)
        | Audio.Planar => (d1, d0)
      val () =
        if ch <> expectedCh then
          TensorError.fail (TensorError.ShapeMismatch,
            "toAudioF64: tensor channel count " ^ Int.toString ch
            ^ " does not match layout channel count " ^ Int.toString expectedCh)
        else ()
      val rv = Tensor.toRealVector t
    in
      Audio.tabulate {
        frames = frames, sampleRate = sampleRate, format = Audio.F64,
        layout = layout, packing = packing
      } (fn (f, c) =>
        case packing of
          Audio.Interleaved => RealVector.sub (rv, f * ch + c)
        | Audio.Planar => RealVector.sub (rv, c * frames + f))
      handle Audio.AudioError {message, ...} =>
        TensorError.fail (TensorError.InvalidShape, "toAudioF64: " ^ message)
    end

  (* ---- Relational Column Bridges ---- *)

  fun fromRelColF64 (d : RelCol.col_data) : Tensor.f64 =
    case RelCol.dataKind d of
      RelCol.KReal =>
        if RelCol.hasNulls d then
          TensorError.fail (TensorError.InvalidFormat,
            "fromRelColF64: column '" ^ RelCol.dataName d ^ "' contains nulls")
        else
          let
            val col = RelCol.real (RelCol.dataName d)
            val rv = RelCol.toRealVector col d
          in
            Tensor.fromRealVector ([RealVector.length rv], rv)
          end
    | k =>
        TensorError.fail (TensorError.UnsupportedDtype,
          "fromRelColF64: expected KReal column, got " ^ RelCol.kindToString k)

  fun toRelColF64 (col : real RelCol.col, t : Tensor.f64) : RelCol.col_data =
    case Tensor.shape t of
      [_] => RelCol.fromRealVector col (Tensor.toRealVector t)
    | _ => TensorError.fail (TensorError.ShapeMismatch, "toRelColF64: expected 1-D f64 tensor")

  (* ---- Certified Ball Linear Algebra Bridges ---- *)

  fun checkPrec (opName : string, prec : int) : unit =
    if prec <= 0 then
      TensorError.fail (TensorError.InvalidShape, opName ^ ": precision must be positive")
    else ()

  fun realBallDtype (prec : int) : RealBall.t TensorDtype.dtype =
    let
      val () = checkPrec ("realBallDtype", prec)
      val ringOps : RealBall.t TensorDtype.ring_ops = {
        zero = RealBall.zero,
        one = RealBall.one,
        add = RealBall.add prec,
        sub = RealBall.sub prec,
        mul = RealBall.mul prec,
        neg = RealBall.neg,
        eq = fn (a, b) => RealBall.eq (a, b) = RealBall.SurelyTrue,
        toString = fn a => RealBall.toBallString (16, a)
      }
      val fieldOps : RealBall.t TensorDtype.field_ops = {
        ring = ringOps,
        div = RealBall.divide prec,
        inv = RealBall.inv prec,
        isZero = RealBall.isZero,
        abs = SOME (fn a => Real.abs (RealBall.toReal a))
      }
    in
      TensorDtype.field ("RealBall(" ^ Int.toString prec ^ ")", fieldOps)
    end

  fun complexBallDtype (prec : int) : ComplexBall.t TensorDtype.dtype =
    let
      val () = checkPrec ("complexBallDtype", prec)
      val ringOps : ComplexBall.t TensorDtype.ring_ops = {
        zero = ComplexBall.zero,
        one = ComplexBall.one,
        add = ComplexBall.add prec,
        sub = ComplexBall.sub prec,
        mul = ComplexBall.mul prec,
        neg = ComplexBall.neg,
        eq = fn (a, b) => ComplexBall.eq (a, b) = RealBall.SurelyTrue,
        toString = fn z => ComplexBall.toBallString (16, z)
      }
      val fieldOps : ComplexBall.t TensorDtype.field_ops = {
        ring = ringOps,
        div = ComplexBall.divide prec,
        inv = ComplexBall.inv prec,
        isZero = ComplexBall.isZero,
        abs = SOME (fn z => Real.abs (RealBall.toReal (ComplexBall.abs prec z)))
      }
    in
      TensorDtype.field ("ComplexBall(" ^ Int.toString prec ^ ")", fieldOps)
    end

  fun toBallMat (t : RealBall.t Tensor.t) : BallLinAlg.real_mat =
    case Tensor.shape t of
      [r, c] =>
        if r = 0 orelse c = 0 then
          TensorError.fail (TensorError.InvalidShape, "toBallMat: BallLinAlg requires non-empty matrices")
        else
          let
            val rows = List.tabulate (r, fn i => List.tabulate (c, fn j => Tensor.get (t, [i, j])))
          in
            BallLinAlg.realFromLists rows
            handle BallLinAlg.LinAlgError msg =>
              TensorError.fail (TensorError.LimitExceeded, "toBallMat: " ^ msg)
          end
    | _ => TensorError.fail (TensorError.ShapeMismatch, "toBallMat: expected rank-2 RealBall tensor")

  fun fromBallMat (prec : int) (m : BallLinAlg.real_mat) : RealBall.t Tensor.t =
    let
      val dt = realBallDtype prec
      val r = BallLinAlg.realRows m
      val c = BallLinAlg.realCols m
      val rows = BallLinAlg.realToLists m
    in
      Tensor.fromList dt ([r, c], List.concat rows)
    end

  fun toComplexBallMat (t : ComplexBall.t Tensor.t) : BallLinAlg.complex_mat =
    case Tensor.shape t of
      [r, c] =>
        if r = 0 orelse c = 0 then
          TensorError.fail (TensorError.InvalidShape, "toComplexBallMat: BallLinAlg requires non-empty matrices")
        else
          let
            val rows = List.tabulate (r, fn i => List.tabulate (c, fn j => Tensor.get (t, [i, j])))
          in
            BallLinAlg.complexFromLists rows
            handle BallLinAlg.LinAlgError msg =>
              TensorError.fail (TensorError.LimitExceeded, "toComplexBallMat: " ^ msg)
          end
    | _ => TensorError.fail (TensorError.ShapeMismatch, "toComplexBallMat: expected rank-2 ComplexBall tensor")

  fun fromComplexBallMat (prec : int) (m : BallLinAlg.complex_mat) : ComplexBall.t Tensor.t =
    let
      val dt = complexBallDtype prec
      val r = BallLinAlg.complexRows m
      val c = BallLinAlg.complexCols m
      val rows = BallLinAlg.complexToLists m
    in
      Tensor.fromList dt ([r, c], List.concat rows)
    end
end
