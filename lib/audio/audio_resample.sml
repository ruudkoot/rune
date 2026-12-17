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

  (* Self-contained modified Bessel I_0(x) so lib/audio has zero dependency on lib/math. *)
  fun besselI0 (x : real) : real =
    let
      val ax = Real.abs x
      val h = 0.25 * ax * ax
      fun series (k, term, sum) =
        if k > 60 then sum
        else
          let
            val rk = Real.fromInt k
            val term' = term * h / (rk * rk)
            val sum' = sum + term'
          in if term' <= 1.0e~15 * sum' then sum' else series (k + 1, term', sum') end
    in series (1, 1.0, 1.0) end

  fun sinc (x : real) : real =
    if Real.abs x < 1.0e~8 then 1.0
    else let val px = Math.pi * x in Math.sin px / px end

  fun resampleCore (dstRate : int, dstFrames : int, step : real, qual : quality, a : Audio.t) : Audio.t =
    let
      val srcFrames = Audio.frameCount a
      val ch = Audio.channelCount a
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

          fun at (arr : real array, idx : int) : real =
            if idx < 0 orelse idx >= srcFrames then 0.0
            else Array.sub (arr, idx)

          fun atClamp (arr : real array, idx : int) : real =
            if idx < 0 then Array.sub (arr, 0)
            else if idx >= srcFrames then Array.sub (arr, srcFrames - 1)
            else Array.sub (arr, idx)

          val evalAt : real array * real -> real =
            case qual of
              ZeroOrderHold =>
                (fn (arr, pos) => atClamp (arr, Real.round pos))
            | Linear =>
                (fn (arr, pos) =>
                  let
                    val i0 = Real.floor pos
                    val f = pos - Real.fromInt i0
                  in (1.0 - f) * atClamp (arr, i0) + f * atClamp (arr, i0 + 1) end)
            | CubicHermite =>
                (fn (arr, pos) =>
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
                  val ht = Int.max (4, halfTaps)
                  val b = if beta > 0.0 then beta else 7.0
                  val invI0 = 1.0 / besselI0 b
                  (* Cutoff ratio prevents aliasing when downsampling (step > 1.0) *)
                  val fc = if step > 1.0 then 0.94 / step else 0.98
                  val halfW = if step > 1.0 then Real.ceil (Real.fromInt ht * step) else ht
                  val halfWR = Real.fromInt halfW
                  (* Precompute polyphase filter bank (256 phases x (2*halfW + 2) taps) for speed! *)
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
                                    val win = besselI0 (b * Math.sqrt (if arg > 0.0 then arg else 0.0)) * invI0
                                  in fc * sinc (fc * d) * win end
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
                    let
                      val i0 = Real.floor pos
                      val frac = pos - Real.fromInt i0
                      val pScaled = frac * Real.fromInt nPhases
                      val pIdx = Int.min (nPhases - 1, Real.floor pScaled)
                      val pAlpha = pScaled - Real.fromInt pIdx
                      val row0 = Vector.sub (bank, pIdx)
                      val row1 = Vector.sub (bank, pIdx + 1)
                      val base = i0 - halfW
                      fun conv (k, acc) =
                        if k >= tapLen then acc
                        else
                          let
                            val s = at (arr, base + k)
                            val w = Vector.sub (row0, k) * (1.0 - pAlpha) + Vector.sub (row1, k) * pAlpha
                          in conv (k + 1, acc + s * w) end
                    in conv (0, 0.0) end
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
        val dstFrames = Real.round (Real.fromInt srcFrames * Real.fromInt targetRate / Real.fromInt srcRate)
        val step = Real.fromInt srcRate / Real.fromInt targetRate
      in resampleCore (targetRate, dstFrames, step, quality, a) end

  fun resampleRatio {ratio, quality} (a : Audio.t) : Audio.t =
    let
      val r = Rational.toReal ratio
      val () =
        if not (Real.isFinite r) orelse r <= 0.0 then
          raise Audio.AudioError {code = Audio.InvalidSampleRate, message = "resample ratio must be positive"}
        else ()
      val dstRate = Int.max (1, Real.round (Real.fromInt (Audio.sampleRate a) * r))
      val dstFrames = Real.round (Real.fromInt (Audio.frameCount a) * r)
    in resampleCore (dstRate, dstFrames, 1.0 / r, quality, a) end
end
