(* Lossless cross-library tensor bridge between `lib/tensor` and `lib/audio`
   (`Audio.t`).

   Implements: TENSOR_AUDIO *)
structure TensorAudio :> TENSOR_AUDIO =
struct
  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun checkAudioTensorBounds (opName : string, fr : int, ch : int, elemBytes : int) : int =
    let
      val lim = TensorLimits.default
      val nInf = IntInf.* (IntInf.fromInt fr, IntInf.fromInt ch)
      val bytesInf = IntInf.* (nInf, IntInf.fromInt elemBytes)
    in
      if nInf > #maxElements lim orelse nInf > maxIntInf then
        TensorError.fail (TensorError.LimitExceeded,
          opName ^ ": audio sample count " ^ IntInf.toString nInf ^ " exceeds TensorLimits.maxElements")
      else if bytesInf > #maxBytes lim orelse bytesInf > maxIntInf then
        TensorError.fail (TensorError.LimitExceeded,
          opName ^ ": audio tensor byte size " ^ IntInf.toString bytesInf ^ " exceeds TensorLimits.maxBytes")
      else
        IntInf.toInt nInf
    end

  fun fromAudioF64 (a : Audio.t) : Tensor.f64 =
    let
      val fr = Audio.frameCount a
      val ch = Audio.channelCount a
      val pk = Audio.packing a
      val n = checkAudioTensorBounds ("fromAudioF64", fr, ch, 8)
      val shp =
        case pk of
          Audio.Interleaved => [fr, ch]
        | Audio.Planar => [ch, fr]
    in
      if Audio.sampleFormat a = Audio.F64 then
        Tensor.fromBytes TensorDtype.f64 {
          shape = shp,
          order = Tensor.COrder,
          bytes = Audio.toCompactBytes a
        }
      else
        let
          val arr = RealArray.array (n, 0.0)
          val () =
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
                          else (RealArray.update (arr, base + c, Audio.getSampleF64 (a, f, c));
                                loopC (c + 1))
                      in loopC 0; loopF (f + 1) end
                in loopF 0 end
            | Audio.Planar =>
                let
                  fun loopC c =
                    if c >= ch then ()
                    else
                      let
                        val base = c * fr
                        fun loopF f =
                          if f >= fr then ()
                          else (RealArray.update (arr, base + f, Audio.getSampleF64 (a, f, c));
                                loopF (f + 1))
                      in loopF 0; loopC (c + 1) end
                in loopC 0 end
        in
          Tensor.fromRealVector (shp, RealArray.vector arr)
        end
    end

  fun fromAudioF32 (a : Audio.t) : Tensor.f32 =
    let
      val fr = Audio.frameCount a
      val ch = Audio.channelCount a
      val pk = Audio.packing a
      val n = checkAudioTensorBounds ("fromAudioF32", fr, ch, 4)
      val shp =
        case pk of
          Audio.Interleaved => [fr, ch]
        | Audio.Planar => [ch, fr]
    in
      if Audio.sampleFormat a = Audio.F32 then
        Tensor.fromBytes TensorDtype.f32 {
          shape = shp,
          order = Tensor.COrder,
          bytes = Audio.toCompactBytes a
        }
      else
        let
          val arr = Word8Array.array (n * 4, 0w0)
          fun putSample (idx, v) =
            PackReal32Little.update (arr, idx, Real32.fromLarge IEEEReal.TO_NEAREST v)
          val () =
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
                          else (putSample (base + c, Audio.getSampleF64 (a, f, c));
                                loopC (c + 1))
                      in loopC 0; loopF (f + 1) end
                in loopF 0 end
            | Audio.Planar =>
                let
                  fun loopC c =
                    if c >= ch then ()
                    else
                      let
                        val base = c * fr
                        fun loopF f =
                          if f >= fr then ()
                          else (putSample (base + f, Audio.getSampleF64 (a, f, c));
                                loopF (f + 1))
                      in loopF 0; loopC (c + 1) end
                in loopC 0 end
        in
          Tensor.fromBytes TensorDtype.f32 {
            shape = shp,
            order = Tensor.COrder,
            bytes = Word8Array.vector arr
          }
        end
    end

  fun toAudioF64 {sampleRate : int, layout : Audio.channel_layout, packing : Audio.packing}
                 (t : Tensor.f64) : Audio.t =
    let
      val () =
        if sampleRate <= 0 then
          TensorError.fail (TensorError.InvalidShape,
            "toAudioF64: sampleRate must be strictly positive, got " ^ Int.toString sampleRate)
        else ()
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
      val bytes = Tensor.toCompactBytes t
    in
      Audio.fromBytes {
        frames = frames, sampleRate = sampleRate, format = Audio.F64,
        layout = layout, packing = packing, bytes = bytes
      }
      handle Audio.AudioError {message, ...} =>
        TensorError.fail (TensorError.InvalidShape, "toAudioF64: " ^ message)
    end
end
