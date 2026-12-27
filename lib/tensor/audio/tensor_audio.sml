(* Lossless cross-library tensor bridge between `lib/tensor` and `lib/audio`
   (`Audio.t`).

   Implements: TENSOR_AUDIO *)
structure TensorAudio :> TENSOR_AUDIO =
struct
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
end
