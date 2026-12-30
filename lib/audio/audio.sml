(* Immutable unboxed strided audio buffers, scoped mutable sample buffers,
   lossless frame/channel operations, and signal metrics
   (docs/plans/lib/audio.md, M2).

   Implements: AUDIO *)
structure Audio :> AUDIO =
struct
  structure P = AudioPack

  datatype sample_format = datatype P.sample_format
  datatype packing = datatype P.packing
  datatype speaker = datatype P.speaker
  datatype channel_layout = datatype P.channel_layout

  type frame_range = {start : int, length : int}

  datatype error_code =
      InvalidSampleRate
    | InvalidChannelLayout
    | InvalidFrameCount
    | InvalidStride
    | InvalidBufferSize
    | IncompatibleSpec
    | OutOfBounds

  exception AudioError of {code : error_code, message : string}

  fun fail (code, msg) = raise AudioError {code = code, message = msg}

  type t = {
    bytes : Word8Vector.vector,
    offset : int,
    planeStride : int, (* 0 for Interleaved; >= frames * bps for Planar *)
    frames : int,
    sampleRate : int,
    format : sample_format,
    layout : channel_layout,
    channels : int,
    packing : packing
  }

  val bytesPerSample = P.bytesPerSample
  val bitsPerSample = P.bitsPerSample
  val isFloatFormat = P.isFloatFormat
  val layoutChannelCount = P.channelCount
  val speakersOf = P.speakersOf
  val speakerMask = P.speakerMask
  val layoutFromMask = P.layoutFromMask

  fun defaultLayout (channels : int) : channel_layout =
    if channels < 1 orelse channels > 65535 then
      fail (InvalidChannelLayout, "channelCount must be in 1..65535")
    else
      case channels of
        1 => Mono
      | 2 => Stereo
      | 3 => CustomSpeakers [FrontLeft, FrontRight, FrontCenter]
      | 4 => Quad
      | 5 => CustomSpeakers [FrontLeft, FrontRight, FrontCenter, BackLeft, BackRight]
      | 6 => Surround51
      | 7 => CustomSpeakers [FrontLeft, FrontRight, FrontCenter, LowFrequency, BackCenter, SideLeft, SideRight]
      | 8 => Surround71
      | n => Discrete n

  fun frameCount (a : t) = #frames a
  fun sampleRate (a : t) = #sampleRate a
  fun sampleFormat (a : t) = #format a
  fun channelLayout (a : t) = #layout a
  fun channelCount (a : t) = #channels a
  fun packing (a : t) = #packing a
  fun bytesPerFrame (a : t) = #channels a * bytesPerSample (#format a)

  fun validateSpec (frames, rate, fmt, lay) =
    let
      val () = if rate <= 0 then fail (InvalidSampleRate, "sampleRate must be positive") else ()
      val () = if frames < 0 then fail (InvalidFrameCount, "frameCount must be non-negative") else ()
      val ch = layoutChannelCount lay
      val () = if ch < 1 orelse ch > 65535 then fail (InvalidChannelLayout, "channelCount must be in 1..65535") else ()
      val bps = bytesPerSample fmt
      val bpf =
        case P.safeMul (ch, bps) of
          SOME k => k
        | NONE => fail (InvalidFrameCount, "frame byte size overflow")
      val total =
        case P.safeMul (frames, bpf) of
          SOME k => k
        | NONE => fail (InvalidFrameCount, "audio buffer byte size overflow")
      val planeMin =
        case P.safeMul (frames, bps) of
          SOME k => k
        | NONE => fail (InvalidFrameCount, "audio plane byte size overflow")
    in (ch, bps, bpf, planeMin, total) end

  fun isCompact (a : t) : bool =
    let
      val bps = bytesPerSample (#format a)
      val req = #frames a * #channels a * bps
      val strideOk =
        case #packing a of
          Interleaved => true
        | Planar => #planeStride a = #frames a * bps
    in
      #offset a = 0 andalso strideOk andalso Word8Vector.length (#bytes a) = req
    end

  fun durationRational (a : t) : Rational.t =
    Rational.make (IntInf.fromInt (#frames a), IntInf.fromInt (#sampleRate a))

  fun durationSeconds (a : t) : real =
    Real.fromInt (#frames a) / Real.fromInt (#sampleRate a)

  fun timeToFrame (rate : int, sec : real) : int =
    if rate <= 0 then fail (InvalidSampleRate, "sampleRate must be positive")
    else if Real.isNan sec orelse sec <= 0.0 then 0
    else
      let val prod = sec * Real.fromInt rate
      in
        if not (Real.isFinite prod) then
          fail (InvalidFrameCount, "timeToFrame result overflows integer range")
        else
          Real.round prod
          handle Overflow => fail (InvalidFrameCount, "timeToFrame result overflows integer range")
      end

  fun frameToTime (rate : int, fr : int) : real =
    if rate <= 0 then fail (InvalidSampleRate, "sampleRate must be positive")
    else Real.fromInt fr / Real.fromInt rate

  fun sampleByteOffset (a : t, frame : int, ch : int) : int =
    let val bps = bytesPerSample (#format a)
    in
      case #packing a of
        Interleaved => #offset a + (frame * #channels a + ch) * bps
      | Planar => #offset a + ch * #planeStride a + frame * bps
    end

  fun silence {frames, sampleRate, format, layout, packing} : t =
    let
      val (ch, _, _, planeMin, total) = validateSpec (frames, sampleRate, format, layout)
      val arr = Word8Array.array (total, case format of U8 => 0wx80 | _ => 0wx00)
    in {
      bytes = Word8Array.vector arr,
      offset = 0,
      planeStride = case packing of Interleaved => 0 | Planar => planeMin,
      frames = frames,
      sampleRate = sampleRate,
      format = format,
      layout = layout,
      channels = ch,
      packing = packing
    } end

  fun fromBytes {frames, sampleRate, format, layout, packing, bytes} : t =
    let
      val (ch, _, _, planeMin, total) = validateSpec (frames, sampleRate, format, layout)
      val () =
        if Word8Vector.length bytes <> total then
          fail (InvalidBufferSize, "expected " ^ Int.toString total ^ " bytes, got " ^ Int.toString (Word8Vector.length bytes))
        else ()
    in {
      bytes = bytes,
      offset = 0,
      planeStride = case packing of Interleaved => 0 | Planar => planeMin,
      frames = frames,
      sampleRate = sampleRate,
      format = format,
      layout = layout,
      channels = ch,
      packing = packing
    } end

  fun fromStridedBytes {frames, offset, planeStride, sampleRate, format, layout, packing, bytes} : t =
    let
      val (ch, _, _, planeMin, total) = validateSpec (frames, sampleRate, format, layout)
      val n = Word8Vector.length bytes
      val () = if offset < 0 then fail (InvalidBufferSize, "negative byte offset") else ()
      val nInf = IntInf.fromInt n
      val offInf = IntInf.fromInt offset
      val effStride =
        case packing of
          Interleaved =>
            (if IntInf.> (IntInf.+ (offInf, IntInf.fromInt total), nInf) then
               fail (InvalidBufferSize, "backing buffer too small for interleaved audio")
             else (); 0)
        | Planar =>
            let
              val () = if planeStride < planeMin then fail (InvalidStride, "planeStride smaller than plane byte length") else ()
              val neededInf =
                if ch = 0 orelse frames = 0 then IntInf.fromInt 0
                else IntInf.+ (IntInf.* (IntInf.fromInt (ch - 1), IntInf.fromInt planeStride), IntInf.fromInt planeMin)
              val () =
                if IntInf.> (IntInf.+ (offInf, neededInf), nInf) then
                  fail (InvalidBufferSize, "backing buffer too small for planar audio")
                else ()
            in planeStride end
    in {
      bytes = bytes, offset = offset, planeStride = effStride,
      frames = frames, sampleRate = sampleRate, format = format,
      layout = layout, channels = ch, packing = packing
    } end

  fun rawBytes (a : t) = {bytes = #bytes a, offset = #offset a, planeStride = #planeStride a}

  fun toCompactBytes (a : t) : Word8Vector.vector =
    if isCompact a then #bytes a
    else
      let
        val bps = bytesPerSample (#format a)
        val ch = #channels a
        val fr = #frames a
      in
        case #packing a of
          Interleaved =>
            Word8VectorSlice.vector (Word8VectorSlice.slice (#bytes a, #offset a, SOME (fr * ch * bps)))
        | Planar =>
            let
              val planeLen = fr * bps
              val out = Word8Array.array (ch * planeLen, 0w0)
              fun cp c =
                if c >= ch then Word8Array.vector out
                else (
                  Word8ArraySlice.copyVec {
                    src = Word8VectorSlice.slice (#bytes a, #offset a + c * #planeStride a, SOME planeLen),
                    dst = out, di = c * planeLen
                  };
                  cp (c + 1)
                )
            in cp 0 end
      end

  fun frameSlice (a : t, {start, length}) : Word8VectorSlice.slice =
    case #packing a of
      Planar => fail (IncompatibleSpec, "frameSlice requires Interleaved packing")
    | Interleaved =>
        if start < 0 orelse length < 0 orelse start > #frames a orelse length > #frames a - start then
          fail (OutOfBounds, "frameSlice range out of bounds")
        else
          let val bpf = bytesPerFrame a
          in Word8VectorSlice.slice (#bytes a, #offset a + start * bpf, SOME (length * bpf)) end

  fun channelPlaneSlice (a : t, ch : int) : Word8VectorSlice.slice =
    case #packing a of
      Interleaved => fail (IncompatibleSpec, "channelPlaneSlice requires Planar packing")
    | Planar =>
        if ch < 0 orelse ch >= #channels a then
          fail (OutOfBounds, "channel index out of bounds")
        else
          let val planeLen = #frames a * bytesPerSample (#format a)
          in Word8VectorSlice.slice (#bytes a, #offset a + ch * #planeStride a, SOME planeLen) end

  fun getSampleF64 (a : t, frame : int, ch : int) : real =
    if frame < 0 orelse frame >= #frames a orelse ch < 0 orelse ch >= #channels a then
      fail (OutOfBounds, "sample coordinate out of bounds")
    else P.readSampleF64Vec (#format a, #bytes a, sampleByteOffset (a, frame, ch))

  fun getFrameF64 (a : t, frame : int) : real vector =
    if frame < 0 orelse frame >= #frames a then fail (OutOfBounds, "frame index out of bounds")
    else Vector.tabulate (#channels a, fn c => P.readSampleF64Vec (#format a, #bytes a, sampleByteOffset (a, frame, c)))

  fun getSampleS16 (a : t, frame : int, ch : int) : int =
    if frame < 0 orelse frame >= #frames a orelse ch < 0 orelse ch >= #channels a then
      fail (OutOfBounds, "sample coordinate out of bounds")
    else
      case #format a of
        S16 => Binary.getI16LE (#bytes a, sampleByteOffset (a, frame, ch))
      | _ =>
          let val x = P.clampReal (~1.0, 1.0, getSampleF64 (a, frame, ch))
          in P.clampInt (~32768, 32767, P.roundToInt (x * 32768.0)) end

  fun tabulate {frames, sampleRate, format, layout, packing} (f : int * int -> real) : t =
    let
      val (ch, bps, bpf, planeMin, total) = validateSpec (frames, sampleRate, format, layout)
      val arr = Word8Array.array (total, 0w0)
      val () =
        case packing of
          Interleaved =>
            let
              fun lpF fr =
                if fr >= frames then ()
                else
                  let
                    val base = fr * bpf
                    fun lpC c =
                      if c >= ch then ()
                      else (P.writeSampleF64Arr (format, arr, base + c * bps, f (fr, c)); lpC (c + 1))
                  in lpC 0; lpF (fr + 1) end
            in lpF 0 end
        | Planar =>
            let
              fun lpC c =
                if c >= ch then ()
                else
                  let
                    val cBase = c * planeMin
                    fun lpF fr =
                      if fr >= frames then ()
                      else (P.writeSampleF64Arr (format, arr, cBase + fr * bps, f (fr, c)); lpF (fr + 1))
                  in lpF 0; lpC (c + 1) end
            in lpC 0 end
    in {
      bytes = Word8Array.vector arr, offset = 0,
      planeStride = case packing of Interleaved => 0 | Planar => planeMin,
      frames = frames, sampleRate = sampleRate, format = format,
      layout = layout, channels = ch, packing = packing
    } end

  fun mapSamples f (a : t) : t =
    tabulate {
      frames = #frames a, sampleRate = #sampleRate a,
      format = #format a, layout = #layout a, packing = #packing a
    } (fn (fr, c) => f (fr, c, getSampleF64 (a, fr, c)))

  fun foldFrames f init (a : t) =
    let
      val n = #frames a
      fun lp (fr, acc) =
        if fr >= n then acc
        else lp (fr + 1, f (fr, getFrameF64 (a, fr), acc))
    in lp (0, init) end

  (* ---- Lossless Discrete Structural Operations ---- *)

  fun sliceFrames (a : t, {start, length}) : t =
    if start < 0 orelse length < 0 orelse start > #frames a orelse length > #frames a - start then
      fail (OutOfBounds, "sliceFrames range out of bounds")
    else
      case #packing a of
        Interleaved => {
          bytes = #bytes a,
          offset = #offset a + start * bytesPerFrame a,
          planeStride = 0,
          frames = length,
          sampleRate = #sampleRate a,
          format = #format a,
          layout = #layout a,
          channels = #channels a,
          packing = Interleaved
        }
      | Planar =>
          let val bps = bytesPerSample (#format a)
          in {
            bytes = #bytes a,
            offset = #offset a + start * bps,
            planeStride = #planeStride a,
            frames = length,
            sampleRate = #sampleRate a,
            format = #format a,
            layout = #layout a,
            channels = #channels a,
            packing = Planar
          } end

  fun cropFrames (a : t, r : frame_range) : t =
    let val s = sliceFrames (a, r)
    in fromBytes {
      frames = #frames s, sampleRate = #sampleRate s,
      format = #format s, layout = #layout s, packing = #packing s,
      bytes = toCompactBytes s
    } end

  fun repack (dstPack : packing) (a : t) : t =
    if #packing a = dstPack then a
    else
      let
        val fr = #frames a
        val ch = #channels a
        val bps = bytesPerSample (#format a)
        val bpf = ch * bps
        val planeLen = fr * bps
        val src = #bytes a
        val srcOff = #offset a
        val srcStride = #planeStride a
        val out = Word8Array.array (fr * bpf, 0w0)
        fun copyBytes (sOff, dOff, k) =
          if k >= bps then ()
          else (Word8Array.update (out, dOff + k, Word8Vector.sub (src, sOff + k)); copyBytes (sOff, dOff, k + 1))
        val () =
          case dstPack of
            Planar =>
              (* Source is Interleaved, destination is Planar *)
              let
                fun lpF i =
                  if i >= fr then ()
                  else
                    let
                      val sRow = srcOff + i * bpf
                      val dFrOff = i * bps
                      fun lpC c =
                        if c >= ch then ()
                        else (copyBytes (sRow + c * bps, c * planeLen + dFrOff, 0); lpC (c + 1))
                    in lpC 0; lpF (i + 1) end
              in lpF 0 end
          | Interleaved =>
              (* Source is Planar, destination is Interleaved *)
              let
                fun lpF i =
                  if i >= fr then ()
                  else
                    let
                      val sFrOff = srcOff + i * bps
                      val dRow = i * bpf
                      fun lpC c =
                        if c >= ch then ()
                        else (copyBytes (sFrOff + c * srcStride, dRow + c * bps, 0); lpC (c + 1))
                    in lpC 0; lpF (i + 1) end
              in lpF 0 end
      in {
        bytes = Word8Array.vector out, offset = 0,
        planeStride = case dstPack of Interleaved => 0 | Planar => planeLen,
        frames = fr, sampleRate = #sampleRate a, format = #format a,
        layout = #layout a, channels = ch, packing = dstPack
      } end

  fun concat ([] : t list) : t = fail (IncompatibleSpec, "concat requires at least one clip")
    | concat (first :: rest) =
        let
          val sr = #sampleRate first
          val fmt = #format first
          val lay = #layout first
          val pk = #packing first
          val ch = #channels first
          val () = List.app (fn c =>
            if #sampleRate c <> sr orelse #format c <> fmt orelse #channels c <> ch then
              fail (IncompatibleSpec, "concat clips must share sampleRate, sampleFormat, and channelCount")
            else ()) rest
          val all = first :: rest
          val totFramesInf = List.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.fromInt (#frames c))) (IntInf.fromInt 0) all
          val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
          val totFrames =
            if IntInf.> (totFramesInf, maxI) then
              fail (InvalidFrameCount, "concat total frame count overflows integer range")
            else IntInf.toInt totFramesInf
          val (_, bps, _, planeLen, totalBytes) = validateSpec (totFrames, sr, fmt, lay)
        in
          case pk of
            Interleaved =>
              let val vecs = List.map (fn c => toCompactBytes (repack Interleaved c)) all
              in fromBytes {frames = totFrames, sampleRate = sr, format = fmt, layout = lay, packing = Interleaved, bytes = Word8Vector.concat vecs} end
          | Planar =>
              let
                val planarAll = List.map (repack Planar) all
                val out = Word8Array.array (totalBytes, 0w0)
                fun fillCh c =
                  if c >= ch then ()
                  else
                    let
                      fun cpList ([], _) = ()
                        | cpList (pl :: cs, dstFr) =
                            let
                              val srcSl = channelPlaneSlice (pl, c)
                              val () = Word8ArraySlice.copyVec {src = srcSl, dst = out, di = c * planeLen + dstFr * bps}
                            in cpList (cs, dstFr + #frames pl) end
                    in cpList (planarAll, 0); fillCh (c + 1) end
                val () = fillCh 0
              in {
                bytes = Word8Array.vector out, offset = 0, planeStride = planeLen,
                frames = totFrames, sampleRate = sr, format = fmt, layout = lay,
                channels = ch, packing = Planar
              } end
        end

  fun reverse (a : t) : t =
    let
      val fr = #frames a
      val ch = #channels a
      val bps = bytesPerSample (#format a)
      val bpf = ch * bps
      val planeLen = fr * bps
      val src = #bytes a
      val out = Word8Array.array (fr * bpf, 0w0)
      fun cpBytes (sOff, dOff, n) =
        Word8ArraySlice.copyVec {src = Word8VectorSlice.slice (src, sOff, SOME n), dst = out, di = dOff}
      val () =
        case #packing a of
          Interleaved =>
            let fun lp i = if i >= fr then () else (cpBytes (#offset a + (fr - 1 - i) * bpf, i * bpf, bpf); lp (i + 1))
            in lp 0 end
        | Planar =>
            let
              fun lpC c =
                if c >= ch then ()
                else
                  let
                    val sBase = #offset a + c * #planeStride a
                    val dBase = c * planeLen
                    fun lp i = if i >= fr then () else (cpBytes (sBase + (fr - 1 - i) * bps, dBase + i * bps, bps); lp (i + 1))
                  in lp 0; lpC (c + 1) end
            in lpC 0 end
    in {
      bytes = Word8Array.vector out, offset = 0,
      planeStride = case #packing a of Interleaved => 0 | Planar => planeLen,
      frames = fr, sampleRate = #sampleRate a, format = #format a,
      layout = #layout a, channels = ch, packing = #packing a
    } end

  fun extractChannel (a : t, ch : int) : t =
    if ch < 0 orelse ch >= #channels a then fail (OutOfBounds, "channel index out of bounds")
    else
      let val bps = bytesPerSample (#format a)
      in
        case #packing a of
          Planar => {
            bytes = #bytes a,
            offset = #offset a + ch * #planeStride a,
            planeStride = #planeStride a,
            frames = #frames a,
            sampleRate = #sampleRate a,
            format = #format a,
            layout = Mono,
            channels = 1,
            packing = Planar
          }
        | Interleaved =>
            let
              val fr = #frames a
              val bpf = bytesPerFrame a
              val src = #bytes a
              val out = Word8Array.array (fr * bps, 0w0)
              fun lp i =
                if i >= fr then ()
                else (
                  Word8ArraySlice.copyVec {
                    src = Word8VectorSlice.slice (src, #offset a + i * bpf + ch * bps, SOME bps),
                    dst = out, di = i * bps
                  };
                  lp (i + 1)
                )
              val () = lp 0
            in {
              bytes = Word8Array.vector out, offset = 0, planeStride = 0,
              frames = fr, sampleRate = #sampleRate a, format = #format a,
              layout = Mono, channels = 1, packing = Interleaved
            } end
      end

  fun splitChannels (a : t) : t vector =
    Vector.tabulate (#channels a, fn c => extractChannel (a, c))

  fun mergeChannels {layout, channels} : t =
    case channels of
      [] => fail (InvalidChannelLayout, "mergeChannels requires at least one channel")
    | first :: rest =>
        let
          val ch = length channels
          val () =
            if layoutChannelCount layout <> ch then
              fail (InvalidChannelLayout, "layout channel count does not match supplied channel list")
            else ()
          val fr = #frames first
          val sr = #sampleRate first
          val fmt = #format first
          val pk = #packing first
          val () = List.app (fn c =>
            if #channels c <> 1 orelse #frames c <> fr orelse #sampleRate c <> sr orelse #format c <> fmt then
              fail (IncompatibleSpec, "mergeChannels inputs must be matching single-channel clips")
            else ()) channels
          val (_, bps, bpf, planeLen, totalBytes) = validateSpec (fr, sr, fmt, layout)
          val out = Word8Array.array (totalBytes, 0w0)
          val () =
            case pk of
              Planar =>
                let
                  fun lp ([], _) = ()
                    | lp (c :: cs, idx) =
                        (Word8ArraySlice.copyVec {src = Word8VectorSlice.full (toCompactBytes c), dst = out, di = idx * planeLen};
                         lp (cs, idx + 1))
                in lp (channels, 0) end
            | Interleaved =>
                let
                  val vecs = Vector.fromList (List.map toCompactBytes channels)
                  fun lpF i =
                    if i >= fr then ()
                    else
                      let
                        fun lpC c =
                          if c >= ch then ()
                          else (
                            Word8ArraySlice.copyVec {
                              src = Word8VectorSlice.slice (Vector.sub (vecs, c), i * bps, SOME bps),
                              dst = out, di = i * bpf + c * bps
                            };
                            lpC (c + 1)
                          )
                      in lpC 0; lpF (i + 1) end
                in lpF 0 end
        in {
          bytes = Word8Array.vector out, offset = 0,
          planeStride = case pk of Interleaved => 0 | Planar => planeLen,
          frames = fr, sampleRate = sr, format = fmt, layout = layout,
          channels = ch, packing = pk
        } end

  fun retagSampleRate rate (a : t) : t =
    if rate <= 0 then fail (InvalidSampleRate, "sampleRate must be positive")
    else {
      bytes = #bytes a, offset = #offset a, planeStride = #planeStride a,
      frames = #frames a, sampleRate = rate, format = #format a,
      layout = #layout a, channels = #channels a, packing = #packing a
    }

  fun retagChannelLayout lay (a : t) : t =
    if layoutChannelCount lay <> #channels a then
      fail (InvalidChannelLayout, "retagChannelLayout channel count mismatch")
    else {
      bytes = #bytes a, offset = #offset a, planeStride = #planeStride a,
      frames = #frames a, sampleRate = #sampleRate a, format = #format a,
      layout = lay, channels = #channels a, packing = #packing a
    }

  (* ---- Signal Metrics ---- *)

  fun peakAmplitude (a : t) : real =
    let
      val fr = #frames a
      val ch = #channels a
      fun lp (i, c, pk) =
        if i >= fr then pk
        else if c >= ch then lp (i + 1, 0, pk)
        else
          let val x = getSampleF64 (a, i, c)
          in
            if Real.isNan x then x
            else
              let val ax = Real.abs x
              in lp (i, c + 1, if ax > pk then ax else pk) end
          end
    in lp (0, 0, 0.0) end

  fun toDbfs amp =
    if Real.isNan amp then amp
    else if amp <= 0.0 then Real.negInf
    else 20.0 * Math.log10 amp

  fun peakDbfs a = toDbfs (peakAmplitude a)

  fun rms (a : t) : real =
    let
      val fr = #frames a
      val ch = #channels a
    in
      if fr = 0 orelse ch = 0 then 0.0
      else
        let
          val pk = peakAmplitude a
        in
          if Real.isNan pk orelse not (Real.isFinite pk) orelse pk <= 0.0 then pk
          else
            let
              val invPk = 1.0 / pk
              val nR = Real.fromInt fr * Real.fromInt ch
              fun lp (i, c, sumSq) =
                if i >= fr then pk * Math.sqrt (sumSq / nR)
                else if c >= ch then lp (i + 1, 0, sumSq)
                else
                  let val y = getSampleF64 (a, i, c) * invPk
                  in lp (i, c + 1, sumSq + y * y) end
            in lp (0, 0, 0.0) end
        end
    end

  fun rmsDbfs a = toDbfs (rms a)

  fun dcOffset (a : t, ch : int) : real =
    if ch < 0 orelse ch >= #channels a then fail (OutOfBounds, "channel index out of bounds")
    else if #frames a = 0 then 0.0
    else
      let
        val fr = #frames a
        fun lp (i, s) = if i >= fr then s / Real.fromInt fr else lp (i + 1, s + getSampleF64 (a, i, ch))
      in lp (0, 0.0) end

  fun isSilent {threshold} a =
    let val pk = peakAmplitude a
    in not (Real.isNan pk) andalso pk <= threshold end

  fun clippedCount (a : t) : int =
    let
      val fr = #frames a
      val ch = #channels a
      val fmt = #format a
      fun isClipped (i, c) =
        case fmt of
          U8 => let val b = Word8.toInt (Word8Vector.sub (#bytes a, sampleByteOffset (a, i, c))) in b = 0 orelse b = 255 end
        | S8 => let val s = Binary.getI8 (#bytes a, sampleByteOffset (a, i, c)) in s = ~128 orelse s = 127 end
        | S16 => let val s = Binary.getI16LE (#bytes a, sampleByteOffset (a, i, c)) in s = ~32768 orelse s = 32767 end
        | S24 => let val s = Binary.getI24LE (#bytes a, sampleByteOffset (a, i, c)) in s = ~8388608 orelse s = 8388607 end
        | S24In32 => let val s = Binary.getI24LE (#bytes a, sampleByteOffset (a, i, c) + 1) in s = ~8388608 orelse s = 8388607 end
        | S32 => let val w = Binary.getU32LE (#bytes a, sampleByteOffset (a, i, c)) in w = 0wx80000000 orelse w = 0wx7FFFFFFF end
        | _ => Real.abs (getSampleF64 (a, i, c)) >= 1.0
      fun lp (i, c, acc) =
        if i >= fr then acc
        else if c >= ch then lp (i + 1, 0, acc)
        else lp (i, c + 1, if isClipped (i, c) then acc + 1 else acc)
    in lp (0, 0, 0) end

  fun checkSameShape (a : t, b : t) =
    if #frames a <> #frames b orelse #channels a <> #channels b then
      fail (IncompatibleSpec, "clips must have identical frameCount and channelCount")
    else ()

  fun snrDb (refClip : t, testClip : t) : real =
    let
      val () = checkSameShape (refClip, testClip)
      val fr = #frames refClip
      val ch = #channels refClip
      fun lp (i, c, sigSq, errSq) =
        if i >= fr then
          if Real.isNan sigSq orelse Real.isNan errSq then sigSq + errSq
          else if errSq <= 0.0 then Real.posInf
          else if sigSq <= 0.0 then Real.negInf
          else 10.0 * Math.log10 (sigSq / errSq)
        else if c >= ch then lp (i + 1, 0, sigSq, errSq)
        else
          let
            val r = getSampleF64 (refClip, i, c)
            val d = r - getSampleF64 (testClip, i, c)
          in lp (i, c + 1, sigSq + r * r, errSq + d * d) end
    in lp (0, 0, 0.0, 0.0) end

  fun psnrDb (refClip : t, testClip : t) : real =
    let
      val () = checkSameShape (refClip, testClip)
      val fr = #frames refClip
      val ch = #channels refClip
    in
      if fr = 0 orelse ch = 0 then Real.posInf
      else
        let
          val nR = Real.fromInt fr * Real.fromInt ch
          fun lp (i, c, errSq) =
            if i >= fr then
              if Real.isNan errSq then errSq
              else if errSq <= 0.0 then Real.posInf
              else 10.0 * Math.log10 (nR / errSq)
            else if c >= ch then lp (i + 1, 0, errSq)
            else
              let val d = getSampleF64 (refClip, i, c) - getSampleF64 (testClip, i, c)
              in lp (i, c + 1, errSq + d * d) end
        in lp (0, 0, 0.0) end
    end

  fun maxSampleDiffF64 (a : t, b : t) : real =
    let
      val () = checkSameShape (a, b)
      val fr = #frames a
      val ch = #channels a
      fun lp (i, c, mx) =
        if i >= fr then mx
        else if c >= ch then lp (i + 1, 0, mx)
        else
          let val d = Real.abs (getSampleF64 (a, i, c) - getSampleF64 (b, i, c))
          in
            if Real.isNan d then d
            else lp (i, c + 1, if d > mx then d else mx)
          end
    in lp (0, 0, 0.0) end

  val outerGetSampleF64 = getSampleF64

  (* ---- Scoped Mutable Buffer ---- *)

  structure Buffer =
  struct
    type buffer = {
      bytes : Word8Array.array,
      planeStride : int,
      frames : int,
      sampleRate : int,
      format : sample_format,
      layout : channel_layout,
      channels : int,
      packing : packing
    }

    fun frameCount (b : buffer) = #frames b
    fun sampleRate (b : buffer) = #sampleRate b
    fun sampleFormat (b : buffer) = #format b
    fun channelLayout (b : buffer) = #layout b
    fun channelCount (b : buffer) = #channels b
    fun packing (b : buffer) = #packing b
    fun rawArray (b : buffer) = {bytes = #bytes b, offset = 0, planeStride = #planeStride b}

    fun bufOffset (b : buffer, fr : int, ch : int) : int =
      let val bps = bytesPerSample (#format b)
      in
        case #packing b of
          Interleaved => (fr * #channels b + ch) * bps
        | Planar => ch * #planeStride b + fr * bps
      end

    fun create {frames, sampleRate, format, layout, packing} : buffer =
      let
        val (ch, _, _, planeMin, total) = validateSpec (frames, sampleRate, format, layout)
        val arr = Word8Array.array (total, case format of U8 => 0wx80 | _ => 0wx00)
      in {
        bytes = arr,
        planeStride = case packing of Interleaved => 0 | Planar => planeMin,
        frames = frames, sampleRate = sampleRate, format = format,
        layout = layout, channels = ch, packing = packing
      } end

    fun fromAudio (a : t) : buffer =
      let
        val compact = toCompactBytes a
        val n = Word8Vector.length compact
        val arr = Word8Array.array (n, 0w0)
        val () = Word8Array.copyVec {src = compact, dst = arr, di = 0}
        val planeMin = #frames a * bytesPerSample (#format a)
      in {
        bytes = arr,
        planeStride = case #packing a of Interleaved => 0 | Planar => planeMin,
        frames = #frames a, sampleRate = #sampleRate a, format = #format a,
        layout = #layout a, channels = #channels a, packing = #packing a
      } end

    fun snapshot (b : buffer) : t = {
      bytes = Word8Array.vector (#bytes b), offset = 0, planeStride = #planeStride b,
      frames = #frames b, sampleRate = #sampleRate b, format = #format b,
      layout = #layout b, channels = #channels b, packing = #packing b
    }

    fun withBuffer spec (f : buffer -> unit) : t =
      let
        val b = create spec
        val () = f b
      in
        {bytes = Word8Array.vector (#bytes b), offset = 0, planeStride = #planeStride b,
         frames = #frames b, sampleRate = #sampleRate b, format = #format b,
         layout = #layout b, channels = #channels b, packing = #packing b}
      end

    fun getSampleF64 (b : buffer, fr : int, ch : int) : real =
      if fr < 0 orelse fr >= #frames b orelse ch < 0 orelse ch >= #channels b then
        fail (OutOfBounds, "buffer sample coordinate out of bounds")
      else P.readSampleF64Arr (#format b, #bytes b, bufOffset (b, fr, ch))

    fun setSampleF64 (b : buffer, fr : int, ch : int, x : real) : unit =
      if fr < 0 orelse fr >= #frames b orelse ch < 0 orelse ch >= #channels b then
        fail (OutOfBounds, "buffer sample coordinate out of bounds")
      else P.writeSampleF64Arr (#format b, #bytes b, bufOffset (b, fr, ch), x)

    fun getSampleS16 (b : buffer, fr : int, ch : int) : int =
      if fr < 0 orelse fr >= #frames b orelse ch < 0 orelse ch >= #channels b then
        fail (OutOfBounds, "buffer sample coordinate out of bounds")
      else
        case #format b of
          S16 => Binary.getI16LEArr (#bytes b, bufOffset (b, fr, ch))
        | _ => P.clampInt (~32768, 32767, P.roundToInt (P.clampReal (~1.0, 1.0, getSampleF64 (b, fr, ch)) * 32768.0))

    fun setSampleS16 (b : buffer, fr : int, ch : int, s : int) : unit =
      if fr < 0 orelse fr >= #frames b orelse ch < 0 orelse ch >= #channels b then
        fail (OutOfBounds, "buffer sample coordinate out of bounds")
      else
        case #format b of
          S16 => Binary.setU16LE (#bytes b, bufOffset (b, fr, ch), P.clampInt (~32768, 32767, s))
        | _ => setSampleF64 (b, fr, ch, Real.fromInt (P.clampInt (~32768, 32767, s)) / 32768.0)

    fun fillSilence (b : buffer) : unit =
      P.writeSilenceArr (#format b, #bytes b, 0, Word8Array.length (#bytes b))

    fun copyFrameRangeFrom (b : buffer, dstStart : int, sl : Word8VectorSlice.slice) : unit =
      case #packing b of
        Planar => fail (IncompatibleSpec, "copyFrameRangeFrom requires Interleaved buffer")
      | Interleaved =>
          let
            val bpf = #channels b * bytesPerSample (#format b)
            val byteLen = Word8VectorSlice.length sl
            val () = if byteLen mod bpf <> 0 then fail (InvalidBufferSize, "slice byte length not a multiple of bytesPerFrame") else ()
            val nFr = byteLen div bpf
            val () = if dstStart < 0 orelse dstStart > #frames b orelse nFr > #frames b - dstStart then fail (OutOfBounds, "destination frame range out of bounds") else ()
          in
            Word8ArraySlice.copyVec {src = sl, dst = #bytes b, di = dstStart * bpf}
          end

    fun mixInto {dst : buffer, dstFrame : int, gain : real, src : t} : unit =
      let
        val ch = #channels dst
        val () =
          if #sampleRate src <> #sampleRate dst orelse #channels src <> ch then
            fail (IncompatibleSpec, "mixInto sampleRate or channel count mismatch")
          else ()
        val srcFr = IntInf.fromInt (#frames src)
        val dstMax = IntInf.fromInt (#frames dst)
        val dstF = IntInf.fromInt dstFrame
        val startSrcInf = if dstFrame < 0 then IntInf.~ dstF else IntInf.fromInt 0
        val startDstInf = if dstFrame < 0 then IntInf.fromInt 0 else dstF
        val countInf = IntInf.min (IntInf.- (srcFr, startSrcInf), IntInf.- (dstMax, startDstInf))
      in
        if IntInf.<= (countInf, IntInf.fromInt 0) then ()
        else
          let
            val count = IntInf.toInt countInf
            val startSrc = IntInf.toInt startSrcInf
            val startDst = IntInf.toInt startDstInf
            fun lp i =
              if i >= count then ()
              else
                let
                  fun lpC c =
                    if c >= ch then ()
                    else
                      let
                        val cur = getSampleF64 (dst, startDst + i, c)
                        val add = outerGetSampleF64 (src, startSrc + i, c) * gain
                      in setSampleF64 (dst, startDst + i, c, cur + add); lpC (c + 1) end
                in lpC 0; lp (i + 1) end
          in lp 0 end
      end
  end
end
