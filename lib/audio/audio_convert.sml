(* Sample-format conversion with deterministic dithering, ITU-R BS.775 channel
   remixing, and amplitude/mixing utilities (docs/plans/lib/audio.md, M3).

   Implements: AUDIO_CONVERT *)
structure AudioConvert :> AUDIO_CONVERT =
struct
  structure P = AudioPack

  datatype dither = Truncate | RoundNearest | Rpdf | Tpdf | TpdfHighPass
  datatype scale_mode = datatype P.scale_mode
  datatype fade_curve = Linear | EqualPower | Cosine

  type options = {
    format : Audio.sample_format,
    packing : Audio.packing,
    dither : dither,
    scale : scale_mode,
    seed : Word64.word option
  }

  val defaultDitherSeed : Word64.word = 0wxA0D10D17BE000001

  fun toPackFmt Audio.U8 = P.U8
    | toPackFmt Audio.S8 = P.S8
    | toPackFmt Audio.S16 = P.S16
    | toPackFmt Audio.S24 = P.S24
    | toPackFmt Audio.S24In32 = P.S24In32
    | toPackFmt Audio.S32 = P.S32
    | toPackFmt Audio.F32 = P.F32
    | toPackFmt Audio.F64 = P.F64

  fun formatEq (a : Audio.sample_format, b : Audio.sample_format) : bool = (a = b)

  fun convertWith ({format, packing, dither, scale, seed} : options) (a : Audio.t) : Audio.t =
    let
      val fastOk =
        formatEq (Audio.sampleFormat a, format)
        andalso (dither = RoundNearest orelse dither = Truncate orelse Audio.isFloatFormat format)
        andalso (scale = AsymmetricFullScale orelse Audio.isFloatFormat format)
    in
    if fastOk andalso Audio.packing a = packing then
      a
    else if fastOk then
      Audio.repack packing a
    else
      let
        val fr = Audio.frameCount a
        val ch = Audio.channelCount a
        val sr = Audio.sampleRate a
        val lay = Audio.channelLayout a
        val bps = Audio.bytesPerSample format
        val bpf =
          case P.safeMul (ch, bps) of
            SOME k => k
          | NONE => raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "convertWith frame byte size overflow"}
        val planeLen =
          case P.safeMul (fr, bps) of
            SOME k => k
          | NONE => raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "convertWith plane byte size overflow"}
        val totalBytes =
          case P.safeMul (fr, bpf) of
            SOME k => k
          | NONE => raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "convertWith buffer byte size overflow"}
        val out = Word8Array.array (totalBytes, 0w0)
        val rngRef = ref (Random.fromSeed (Option.getOpt (seed, defaultDitherSeed)))
        fun nextReal () =
          let val (r, g') = Random.real (!rngRef)
          in rngRef := g'; r end
        val prevRand = Array.tabulate (ch, fn _ => nextReal ())
        val prevErr = Array.array (ch, 0.0)
        val isTrunc = (dither = Truncate)
        val isFloat = Audio.isFloatFormat format
        val pFmt = toPackFmt format
        val fullScale =
          case (format, scale) of
            (Audio.U8, AsymmetricFullScale) => 128.0
          | (Audio.U8, Symmetric) => 127.0
          | (Audio.S8, AsymmetricFullScale) => 128.0
          | (Audio.S8, Symmetric) => 127.0
          | (Audio.S16, AsymmetricFullScale) => 32768.0
          | (Audio.S16, Symmetric) => 32767.0
          | (Audio.S24, AsymmetricFullScale) => 8388608.0
          | (Audio.S24, Symmetric) => 8388607.0
          | (Audio.S24In32, AsymmetricFullScale) => 8388608.0
          | (Audio.S24In32, Symmetric) => 8388607.0
          | (Audio.S32, AsymmetricFullScale) => 2147483648.0
          | (Audio.S32, Symmetric) => 2147483647.0
          | _ => 1.0

        fun writeAt (i : int, c : int) =
          let
            val x = Audio.getSampleF64 (a, i, c)
            val off =
              case packing of
                Audio.Interleaved => i * bpf + c * bps
              | Audio.Planar => c * planeLen + i * bps
          in
            if isFloat then
              P.writeSampleF64ArrWith (scale, pFmt, out, off, x, 0.0, isTrunc)
            else
              case dither of
                Truncate =>
                  P.writeSampleF64ArrWith (scale, pFmt, out, off, x, 0.0, true)
              | RoundNearest =>
                  P.writeSampleF64ArrWith (scale, pFmt, out, off, x, 0.0, false)
              | Rpdf =>
                  P.writeSampleF64ArrWith (scale, pFmt, out, off, x, nextReal () - 0.5, false)
              | Tpdf =>
                  P.writeSampleF64ArrWith (scale, pFmt, out, off, x, (nextReal () + nextReal ()) - 1.0, false)
              | TpdfHighPass =>
                  let
                    val u = nextReal ()
                    val p = Array.sub (prevRand, c)
                    val e = Array.sub (prevErr, c)
                    val () = Array.update (prevRand, c, u)
                    val cx = P.clampReal (~1.0, 1.0, x)
                    val targetLsb = cx * fullScale - 0.5 * e
                    val dOff = (u - p) - 0.5 * e
                    val qLsb = P.writeSampleQuantizedArrWith (scale, pFmt, out, off, cx, dOff, false)
                    val errLsb = qLsb - targetLsb
                  in
                    Array.update (prevErr, c, P.clampReal (~1.0, 1.0, errLsb))
                  end
          end

        fun lpF i =
          if i >= fr then ()
          else
            let fun lpC c = if c >= ch then () else (writeAt (i, c); lpC (c + 1))
            in lpC 0; lpF (i + 1) end
        val () = lpF 0
      in
        Audio.fromBytes {
          frames = fr, sampleRate = sr, format = format,
          layout = lay, packing = packing, bytes = Word8Array.vector out
        }
      end
    end

  fun convertFormat fmt a =
    convertWith {
      format = fmt, packing = Audio.packing a, dither = RoundNearest,
      scale = AsymmetricFullScale, seed = NONE
    } a

  (* ---- Channel Remixing ---- *)

  val invSqrt2 = 1.0 / Math.sqrt 2.0

  fun remixMatrix {layout, matrix} (a : Audio.t) : Audio.t =
    let
      val srcCh = Audio.channelCount a
      val dstCh = Audio.layoutChannelCount layout
      val () =
        if dstCh < 1 orelse dstCh > 65535 then
          raise Audio.AudioError {code = Audio.InvalidChannelLayout, message = "target channelCount must be in 1..65535"}
        else ()
      val () =
        if length matrix <> dstCh orelse List.exists (fn row => length row <> srcCh) matrix then
          raise Audio.AudioError {code = Audio.IncompatibleSpec, message = "remixMatrix dimensions do not match layouts"}
        else ()
      val matVec = Vector.fromList (List.map Vector.fromList matrix)
    in
      Audio.tabulate {
        frames = Audio.frameCount a, sampleRate = Audio.sampleRate a,
        format = Audio.sampleFormat a, layout = layout, packing = Audio.packing a
      } (fn (fr, dc) =>
        let
          val row = Vector.sub (matVec, dc)
          fun sum (sc, acc) =
            if sc >= srcCh then acc
            else sum (sc + 1, acc + Vector.sub (row, sc) * Audio.getSampleF64 (a, fr, sc))
        in sum (0, 0.0) end)
    end

  fun remixChannels (target : Audio.channel_layout) (a : Audio.t) : Audio.t =
    let
      val srcLay = Audio.channelLayout a
      val srcCh = Audio.channelCount a
      val dstCh = Audio.layoutChannelCount target
      val () =
        if dstCh < 1 orelse dstCh > 65535 then
          raise Audio.AudioError {code = Audio.InvalidChannelLayout, message = "target channelCount must be in 1..65535"}
        else ()
    in
      if srcLay = target then a
      else if srcCh = dstCh then Audio.retagChannelLayout target a
      else
        case (srcLay, target) of
          (Audio.Mono, Audio.Stereo) =>
            remixMatrix {layout = Audio.Stereo, matrix = [[1.0], [1.0]]} a
        | (Audio.Stereo, Audio.Mono) =>
            remixMatrix {layout = Audio.Mono, matrix = [[0.5, 0.5]]} a
        | (Audio.Quad, Audio.Stereo) =>
            let val k = 1.0 / (1.0 + invSqrt2)
            in remixMatrix {layout = Audio.Stereo, matrix = [
              [k, 0.0, k * invSqrt2, 0.0],
              [0.0, k, 0.0, k * invSqrt2]
            ]} a end
        | (Audio.Surround51, Audio.Stereo) =>
            (* Normative ITU-R BS.775-3 5.1 -> Stereo: L' = L + 0.707*C + 0.707*Ls, R' = R + 0.707*C + 0.707*Rs *)
            let val k = 1.0 / (1.0 + 2.0 * invSqrt2)
            in remixMatrix {layout = Audio.Stereo, matrix = [
              [k, 0.0, k * invSqrt2, 0.0, k * invSqrt2, 0.0],
              [0.0, k, k * invSqrt2, 0.0, 0.0, k * invSqrt2]
            ]} a end
        | (Audio.Surround51Side, Audio.Stereo) =>
            let val k = 1.0 / (1.0 + 2.0 * invSqrt2)
            in remixMatrix {layout = Audio.Stereo, matrix = [
              [k, 0.0, k * invSqrt2, 0.0, k * invSqrt2, 0.0],
              [0.0, k, k * invSqrt2, 0.0, 0.0, k * invSqrt2]
            ]} a end
        | (Audio.Surround51, Audio.Mono) =>
            remixChannels Audio.Mono (remixChannels Audio.Stereo a)
        | (Audio.Surround51Side, Audio.Mono) =>
            remixChannels Audio.Mono (remixChannels Audio.Stereo a)
        | (Audio.Surround71, Audio.Surround51) =>
            (* 7.1 (FL,FR,FC,LFE,BL,BR,SL,SR) -> 5.1 (FL,FR,FC,LFE,0.5*BL+0.5*SL,0.5*BR+0.5*SR) *)
            remixMatrix {layout = Audio.Surround51, matrix = [
              [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
              [0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
              [0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0],
              [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0],
              [0.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.5, 0.0],
              [0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.5]
            ]} a
        | (Audio.Surround71, Audio.Stereo) =>
            remixChannels Audio.Stereo (remixChannels Audio.Surround51 a)
        | (Audio.Surround71, Audio.Mono) =>
            remixChannels Audio.Mono (remixChannels Audio.Stereo a)
        | (_, Audio.Mono) =>
            let val w = 1.0 / Real.fromInt srcCh
            in remixMatrix {layout = Audio.Mono, matrix = [List.tabulate (srcCh, fn _ => w)]} a end
        | (Audio.Mono, _) =>
            remixMatrix {layout = target, matrix = List.tabulate (dstCh, fn _ => [1.0])} a
        | _ =>
            (* Generic identity copy / zero-pad or uniform fold *)
            let
              val mat = List.tabulate (dstCh, fn dc =>
                List.tabulate (srcCh, fn sc => if sc = dc then 1.0 else 0.0))
            in remixMatrix {layout = target, matrix = mat} a end
    end

  fun toMono a = remixChannels Audio.Mono a
  fun toStereo a = remixChannels Audio.Stereo a

  (* ---- Stateless Amplitude, Mixing & Trimming Utilities ---- *)

  fun applyGainLinear (gain : real) (a : Audio.t) : Audio.t =
    Audio.mapSamples (fn (_, _, x) => x * gain) a

  fun applyGainDb (db : real) (a : Audio.t) : Audio.t =
    applyGainLinear (Math.pow (10.0, db / 20.0)) a

  fun normalizePeak {targetDbfs} (a : Audio.t) : Audio.t =
    let val pk = Audio.peakAmplitude a
    in
      if not (Real.isFinite pk) orelse pk <= 0.0 orelse not (Real.isFinite targetDbfs) then a
      else applyGainLinear (Math.pow (10.0, targetDbfs / 20.0) / pk) a
    end

  fun removeDcOffset (a : Audio.t) : Audio.t =
    let val dcs = Vector.tabulate (Audio.channelCount a, fn c => Audio.dcOffset (a, c))
    in Audio.mapSamples (fn (_, c, x) => x - Vector.sub (dcs, c)) a end

  fun evalCurve (curve : fade_curve, t : real) : real =
    case curve of
      Linear => t
    | EqualPower => Math.sin (0.5 * Math.pi * t)
    | Cosine => 0.5 * (1.0 - Math.cos (Math.pi * t))

  fun fadeIn {frames = fLen, curve} (a : Audio.t) : Audio.t =
    let val n = Int.min (Int.max (0, fLen), Audio.frameCount a)
    in
      if n <= 0 then a
      else
        let val denom = Real.fromInt n
        in Audio.mapSamples (fn (fr, _, x) =>
             if fr < n then x * evalCurve (curve, Real.fromInt fr / denom) else x) a end
    end

  fun fadeOut {frames = fLen, curve} (a : Audio.t) : Audio.t =
    let
      val tot = Audio.frameCount a
      val n = Int.min (Int.max (0, fLen), tot)
    in
      if n <= 0 then a
      else
        let val startF = tot - n val denom = Real.fromInt n
        in Audio.mapSamples (fn (fr, _, x) =>
             if fr >= startF then x * evalCurve (curve, Real.fromInt (tot - 1 - fr) / denom) else x) a end
    end

  fun mix ([] : (real * Audio.t) list) : Audio.t =
        raise Audio.AudioError {code = Audio.IncompatibleSpec, message = "mix requires at least one track"}
    | mix (tracks as ((_, first) :: _)) =
        let
          val sr = Audio.sampleRate first
          val ch = Audio.channelCount first
          val lay = Audio.channelLayout first
          val fmt = Audio.sampleFormat first
          val pk = Audio.packing first
          val () = List.app (fn (_, c) =>
            if Audio.sampleRate c <> sr orelse Audio.channelCount c <> ch then
              raise Audio.AudioError {code = Audio.IncompatibleSpec, message = "mix tracks must share sampleRate and channelCount"}
            else ()) tracks
          val maxFr = List.foldl (fn ((_, c), m) => Int.max (m, Audio.frameCount c)) 0 tracks
          val bps = Audio.bytesPerSample fmt
          val totalSamples =
            case P.safeMul (maxFr, ch) of
              SOME n => n
            | NONE => raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "mix sample count overflow"}
          val () =
            case P.safeMul (totalSamples, bps) of
              SOME _ => ()
            | NONE => raise Audio.AudioError {code = Audio.InvalidFrameCount, message = "mix output byte size overflow"}
          val acc = Array.array (totalSamples, 0.0)
          val () =
            List.app (fn (g, c) =>
              let
                val fr = Audio.frameCount c
                fun lpF i =
                  if i >= fr then ()
                  else
                    let
                      val base = i * ch
                      fun lpC chIdx =
                        if chIdx >= ch then ()
                        else
                          let val idx = base + chIdx
                          in
                            Array.update (acc, idx, Array.sub (acc, idx) + g * Audio.getSampleF64 (c, i, chIdx));
                            lpC (chIdx + 1)
                          end
                    in lpC 0; lpF (i + 1) end
              in lpF 0 end) tracks
        in
          Audio.tabulate {frames = maxFr, sampleRate = sr, format = fmt, layout = lay, packing = pk}
            (fn (i, chIdx) => Array.sub (acc, i * ch + chIdx))
        end

  fun trimSilence {threshold} (a : Audio.t) : Audio.t =
    let
      val fr = Audio.frameCount a
      val ch = Audio.channelCount a
      fun frameLoud i =
        let
          fun lp c =
            if c >= ch then false
            else
              let val x = Audio.getSampleF64 (a, i, c)
              in
                if Real.isNan x orelse Real.abs x > threshold then true
                else lp (c + 1)
              end
        in lp 0 end
      fun findFirst i = if i >= fr then fr else if frameLoud i then i else findFirst (i + 1)
      fun findLast i = if i < 0 then ~1 else if frameLoud i then i else findLast (i - 1)
      val lo = findFirst 0
    in
      if lo >= fr then Audio.cropFrames (a, {start = 0, length = 0})
      else
        let val hi = findLast (fr - 1)
        in Audio.cropFrames (a, {start = lo, length = hi - lo + 1}) end
    end
end
