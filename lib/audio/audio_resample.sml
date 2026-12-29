(* Sample-rate conversion: ZeroOrderHold, Linear, CubicHermite, and anti-aliased
   polyphase Kaiser-windowed sinc resampling (docs/plans/lib/audio.md, M4).

   Implements: AUDIO_RESAMPLE *)
structure AudioResample :> AUDIO_RESAMPLE =
struct
  datatype quality =
      ZeroOrderHold
    | Linear
    | CubicHermite
    | KaiserSinc of {halfTaps : int, beta : real}

  val highQuality : quality = KaiserSinc {halfTaps = 32, beta = 9.0}
  val mediumQuality : quality = KaiserSinc {halfTaps = 16, beta = 7.0}

  fun safeRoundNonNeg (x : real, code : Audio.error_code, msg : string) : int =
    if not (Real.isFinite x) orelse x < 0.0 then
      raise Audio.AudioError {code = code, message = msg}
    else
      let
        val maxI = Option.getOpt (Int.maxInt, 1073741823)
      in
        if x >= Real.fromInt maxI then
          raise Audio.AudioError {code = code, message = msg}
        else
          Real.round x handle Overflow => raise Audio.AudioError {code = code, message = msg}
      end

  fun resampleCore (dstRate : int, dstFrames : int, step : real, qual : quality, a : Audio.t) : Audio.t =
    let
      val () =
        if dstRate <= 0 then
          raise Audio.AudioError {code = Audio.InvalidSampleRate, message = "targetRate must be positive"}
        else if not (Real.isFinite step) orelse step <= 0.0 then
          raise Audio.AudioError {code = Audio.InvalidSampleRate, message = "resample step must be finite and positive"}
        else ()
      val srcFrames = Audio.frameCount a
      val ch = Audio.channelCount a
      val bps = Audio.bytesPerSample (Audio.sampleFormat a)
      val () =
        if dstFrames < 0 then
          raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "target frameCount is negative"}
        else
          case AudioPack.safeMul (ch, bps) of
            NONE => raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "frame byte size overflow"}
          | SOME bpf =>
              (case AudioPack.safeMul (dstFrames, bpf) of
                 NONE => raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "resampled buffer byte size overflow"}
               | SOME _ => ())
    in
      if srcFrames = 0 orelse dstFrames <= 0 then
        Audio.silence {
          frames = Int.max (0, dstFrames), sampleRate = dstRate,
          format = Audio.sampleFormat a, layout = Audio.channelLayout a, packing = Audio.packing a
        }
      else
        let
          (* Unpack source channels once into flat real arrays for fast inner loop *)
          val planes =
            Vector.tabulate (ch, fn c =>
              Array.tabulate (srcFrames, fn i => Audio.getSampleF64 (a, i, c)))
          val srcFramesR = Real.fromInt srcFrames
          val lastIdx = srcFrames - 1

          fun atClamp (arr : real array, idx : int) : real =
            if idx < 0 then Array.sub (arr, 0)
            else if idx >= srcFrames then Array.sub (arr, lastIdx)
            else Array.sub (arr, idx)

          val evalAt : real array * real -> real =
            case qual of
              ZeroOrderHold =>
                (fn (arr, pos) =>
                  if pos <= 0.0 then Array.sub (arr, 0)
                  else if pos >= srcFramesR then Array.sub (arr, lastIdx)
                  else atClamp (arr, Real.round pos))
            | Linear =>
                (fn (arr, pos) =>
                  if pos <= 0.0 then Array.sub (arr, 0)
                  else if pos >= Real.fromInt lastIdx then Array.sub (arr, lastIdx)
                  else
                    let
                      val i0 = Real.floor pos
                      val f = pos - Real.fromInt i0
                    in (1.0 - f) * atClamp (arr, i0) + f * atClamp (arr, i0 + 1) end)
            | CubicHermite =>
                (fn (arr, pos) =>
                  if pos <= ~2.0 then Array.sub (arr, 0)
                  else if pos >= srcFramesR + 1.0 then Array.sub (arr, lastIdx)
                  else
                    let
                      val i0 = Real.floor pos
                      val t = pos - Real.fromInt i0
                      val y0 = atClamp (arr, i0 - 1)
                      val y1 = atClamp (arr, i0)
                      val y2 = atClamp (arr, i0 + 1)
                      val y3 = atClamp (arr, i0 + 2)
                      val c0 = y1
                      val c1 = 0.5 * (y2 - y0)
                      val c2 = y0 - 2.5 * y1 + 2.0 * y2 - 0.5 * y3
                      val c3 = 0.5 * (y3 - y0) + 1.5 * (y1 - y2)
                    in ((c3 * t + c2) * t + c1) * t + c0 end)
            | KaiserSinc {halfTaps, beta} =>
                let
                  val ht = Int.min (256, Int.max (4, halfTaps))
                  (* Clamp beta <= 50.0 to prevent Special.besselI0 overflow (>400 dB attenuation) *)
                  val b = if Real.isFinite beta andalso beta > 0.0 then Real.min (50.0, beta) else 7.0
                  val invI0 = 1.0 / Special.besselI0 b
                  (* Cutoff ratio prevents aliasing when downsampling (step > 1.0) *)
                  val fc = if step > 1.0 then 0.94 / step else 0.98
                  val halfWRRaw = if step > 1.0 then Real.fromInt ht * step else Real.fromInt ht
                  val maxHalfW = 512
                in
                  if halfWRRaw > Real.fromInt maxHalfW then
                    (* Extreme downsampling: evaluate Kaiser-windowed sinc on the fly over
                       only the overlapping in-bounds source samples (O(1) extra memory). *)
                    let
                      val maxIntR = Real.fromInt (Option.getOpt (Int.maxInt, 1073741823) div 2)
                      val halfWR = Real.min (halfWRRaw, maxIntR)
                      fun evalTap (d : real) : real =
                        let val u = d / halfWR
                        in
                          if Real.abs u >= 1.0 then 0.0
                          else
                            let
                              val arg = 1.0 - u * u
                              val win = Special.besselI0 (b * Math.sqrt (if arg > 0.0 then arg else 0.0)) * invI0
                            in fc * Special.sincPi (fc * d) * win end
                        end
                    in
                      fn (arr, pos) =>
                        if pos + halfWR < 0.0 orelse pos - halfWR >= srcFramesR then 0.0
                        else
                          let
                            val lo =
                              if pos - halfWR <= 0.0 then 0
                              else Int.max (0, Real.floor (pos - halfWR))
                            val hi =
                              if pos + halfWR >= srcFramesR then lastIdx
                              else Int.min (lastIdx, Real.ceil (pos + halfWR))
                            fun conv (m, acc, sumW) =
                              if m > hi then
                                if Real.abs sumW > 1.0e~12 then acc / sumW else 0.0
                              else
                                let
                                  val w = evalTap (Real.fromInt m - pos)
                                in
                                  conv (m + 1, acc + Array.sub (arr, m) * w, sumW + w)
                                end
                          in
                            if lo > hi then 0.0 else conv (lo, 0.0, 0.0)
                          end
                    end
                  else
                    let
                      val halfW = if step > 1.0 then Real.ceil halfWRRaw else ht
                      val halfWR = Real.fromInt halfW
                      (* Precompute polyphase filter bank (256 phases x (2*halfW + 2) taps). *)
                      val nPhases = 256
                      val tapLen = 2 * halfW + 2
                      val bank =
                        Vector.tabulate (nPhases + 1, fn p =>
                          let
                            val frac = Real.fromInt p / Real.fromInt nPhases
                            val ws = Array.array (tapLen, 0.0)
                            val sumW = ref 0.0
                            fun fill k =
                              if k >= tapLen then ()
                              else
                                let
                                  val offset = k - halfW
                                  val d = Real.fromInt offset - frac
                                  val u = d / halfWR
                                  val w =
                                    if Real.abs u >= 1.0 then 0.0
                                    else
                                      let
                                        val arg = 1.0 - u * u
                                        val win = Special.besselI0 (b * Math.sqrt (if arg > 0.0 then arg else 0.0)) * invI0
                                      in fc * Special.sincPi (fc * d) * win end
                                in
                                  Array.update (ws, k, w);
                                  sumW := !sumW + w;
                                  fill (k + 1)
                                end
                            val () = fill 0
                            val invS = if Real.abs (!sumW) > 1.0e~12 then 1.0 / !sumW else 1.0
                          in Vector.tabulate (tapLen, fn k => Array.sub (ws, k) * invS) end)
                    in
                      fn (arr, pos) =>
                        if pos + halfWR + 1.0 < 0.0 orelse pos - halfWR - 1.0 >= srcFramesR then 0.0
                        else
                          let
                            val i0 = Real.floor pos
                            val frac = pos - Real.fromInt i0
                            val pScaled = frac * Real.fromInt nPhases
                            val pIdx = Int.max (0, Int.min (nPhases - 1, Real.floor pScaled))
                            val pAlpha = pScaled - Real.fromInt pIdx
                            val oneMinusAlpha = 1.0 - pAlpha
                            val row0 = Vector.sub (bank, pIdx)
                            val row1 = Vector.sub (bank, pIdx + 1)
                            val base = i0 - halfW
                            val kStart = Int.max (0, ~base)
                            val kStop = Int.min (tapLen, srcFrames - base)
                            fun conv (k, acc) =
                              if k >= kStop then acc
                              else
                                let
                                  val s = Array.sub (arr, base + k)
                                  val w = Vector.sub (row0, k) * oneMinusAlpha + Vector.sub (row1, k) * pAlpha
                                in conv (k + 1, acc + s * w) end
                          in
                            if kStart >= kStop then 0.0 else conv (kStart, 0.0)
                          end
                    end
                end

          val out =
            Audio.tabulate {
              frames = dstFrames, sampleRate = dstRate,
              format = Audio.sampleFormat a, layout = Audio.channelLayout a, packing = Audio.packing a
            } (fn (i, c) => evalAt (Vector.sub (planes, c), Real.fromInt i * step))
        in out end
    end

  fun resample {targetRate, quality} (a : Audio.t) : Audio.t =
    if targetRate <= 0 then
      raise Audio.AudioError {code = Audio.InvalidSampleRate, message = "targetRate must be positive"}
    else if targetRate = Audio.sampleRate a then a
    else
      let
        val srcRate = Audio.sampleRate a
        val srcFrames = Audio.frameCount a
        val dstFramesR = Real.fromInt srcFrames * (Real.fromInt targetRate / Real.fromInt srcRate)
        val dstFrames = safeRoundNonNeg (dstFramesR, Audio.InvalidFrameCount, "resampled frameCount overflows integer range")
        val step = Real.fromInt srcRate / Real.fromInt targetRate
      in resampleCore (targetRate, dstFrames, step, quality, a) end

  fun resampleRatio {ratio, quality} (a : Audio.t) : Audio.t =
    if Rational.compare (ratio, Rational.one) = EQUAL then a
    else
      let
        val r = Rational.toReal ratio
        val () =
          if not (Real.isFinite r) orelse r <= 0.0 then
            raise Audio.AudioError {code = Audio.InvalidSampleRate, message = "resample ratio must be positive"}
          else ()
        val step = 1.0 / r
        val () =
          if not (Real.isFinite step) orelse step <= 0.0 then
            raise Audio.AudioError {code = Audio.InvalidSampleRate, message = "resample ratio underflows inverse step"}
          else ()
        val dstRate = Int.max (1, safeRoundNonNeg (Real.fromInt (Audio.sampleRate a) * r, Audio.InvalidSampleRate, "resampled sampleRate overflows integer range"))
        val dstFrames = safeRoundNonNeg (Real.fromInt (Audio.frameCount a) * r, Audio.InvalidFrameCount, "resampled frameCount overflows integer range")
      in resampleCore (dstRate, dstFrames, step, quality, a) end
end
