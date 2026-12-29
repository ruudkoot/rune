(* Constant-memory block-streaming WAVE and RF64 file reader and writer
   (docs/plans/lib/audio.md, M8).

   Implements: WAV_STREAM *)
structure WavStream :> WAV_STREAM =
struct
  val maxU32 : Word32.word = 0wxFFFFFFFF
  val maxU32Inf : IntInf.int = Word32.toLargeInt maxU32
  val maxIntVal : int = Option.getOpt (Int.maxInt, 1073741823)
  val msGuid14 : Word8Vector.vector = Word8Vector.fromList [
    0wx00, 0wx00, 0wx00, 0wx00, 0wx10, 0wx00,
    0wx80, 0wx00, 0wx00, 0wxAA, 0wx00, 0wx38, 0wx9B, 0wx71
  ]

  fun maskValidBits (raw : Word8Vector.vector, bpsBytes : int, validBits : int) : Word8Vector.vector =
    let val padBits = bpsBytes * 8 - validBits
    in
      if padBits <= 0 orelse Word8Vector.length raw = 0 then raw
      else
        let
          val padBytes = padBits div 8
          val remBits = padBits mod 8
          val maskByte = Word8.<< (0wxFF, Word.fromInt remBits)
          val n = Word8Vector.length raw
        in
          Word8Vector.tabulate (n, fn i =>
            let val pos = i mod bpsBytes
            in
              if pos < padBytes then 0w0
              else if pos = padBytes andalso remBits > 0 then Word8.andb (Word8Vector.sub (raw, i), maskByte)
              else Word8Vector.sub (raw, i)
            end)
        end
    end

  type reader = {
    src : ByteSource.source,
    pos : IntInf.int ref,
    closed : bool ref,
    header : Wav.header_info,
    audioFormat : Audio.sample_format,
    remaining : IntInf.int ref
  }

  fun fail (c, m) = raise Wav.WavError {code = c, offset = NONE, message = m}

  fun readExact (src : ByteSource.source, pos : IntInf.int ref, n : int) : Word8Vector.vector =
    if n <= 0 then Word8Vector.fromList []
    else
      let
        val v = ByteSource.readAt (src, !pos, n)
        val () = pos := IntInf.+ (!pos, IntInf.fromInt (Word8Vector.length v))
      in v end

  fun skipInf (pos : IntInf.int ref, n : IntInf.int) : unit =
    if IntInf.> (n, IntInf.fromInt 0) then pos := IntInf.+ (!pos, n) else ()

  fun openReader (lim : Wav.limits) (path : string) : reader =
    let
      val () =
        if #maxChannels lim < 0 orelse #maxSampleRate lim < 0 orelse #maxChunks lim < 0 orelse #maxMetadataBytes lim < 0 then
          fail (Wav.LimitExceeded, "WAV stream limits must be non-negative")
        else ()
      val src = ByteSource.fromFile path
      val fileSize = ByteSource.size src
      val pos = ref (IntInf.fromInt 0)
      fun bail (c, m) = (ByteSource.close src handle _ => (); fail (c, m))
      val hdr12 = readExact (src, pos, 12)
      val () = if Word8Vector.length hdr12 < 12 then bail (Wav.TruncatedData, "truncated WAV header") else ()
      val magic = Binary.fourcc (hdr12, 0)
      val form = Binary.fourcc (hdr12, 8)
      val () =
        if (magic <> "RIFF" andalso magic <> "RF64" andalso magic <> "BW64") orelse form <> "WAVE" then
          bail (Wav.InvalidHeader, "not a RIFF/RF64 WAVE file")
        else ()
      val isRf64 = (magic = "RF64" orelse magic = "BW64")
      val ds64Ref = ref (NONE : Riff.ds64 option)
      val fmtChunkRef = ref (NONE : Word8Vector.vector option)
      val dataPosRef = ref (NONE : IntInf.int option)
      val dataBytesRef = ref (NONE : IntInf.int option)
      val zeroInf = IntInf.fromInt 0
      val oneInf = IntInf.fromInt 1
      val twoInf = IntInf.fromInt 2

      fun scanLoop cnt =
        if cnt >= #maxChunks lim then bail (Wav.LimitExceeded, "streaming WAV exceeded maxChunks")
        else if IntInf.>= (!pos, fileSize) then ()
        else
          let val ch8 = readExact (src, pos, 8)
          in
            if Word8Vector.length ch8 < 8 then
              if Option.isSome (!dataPosRef) andalso Option.isSome (!fmtChunkRef) then ()
              else if #mode lim = Wav.Strict then bail (Wav.TruncatedData, "truncated WAV chunk header")
              else ()
            else
              let
                val tag = Binary.fourcc (ch8, 0)
                val () =
                  if isRf64 andalso cnt = 0 andalso tag <> "ds64" then
                    bail (Wav.InvalidHeader, "RF64 first chunk must be ds64")
                  else ()
                val szW = Binary.getU32LE (ch8, 4)
                val sz64 =
                  if szW = maxU32 then
                    case !ds64Ref of
                      SOME d =>
                        if tag = "data" then #dataSize d
                        else Option.getOpt (Option.map #2 (List.find (fn (t, _) => t = tag) (#table d)), Word32.toLargeInt szW)
                    | NONE => Word32.toLargeInt szW
                  else Word32.toLargeInt szW
                val pad64 = if IntInf.mod (sz64, twoInf) = oneInf then oneInf else zeroInf
              in
                if tag = "data" then
                  (if not (Option.isSome (!dataPosRef)) then
                     (dataPosRef := SOME (!pos); dataBytesRef := SOME sz64)
                   else ();
                   if Option.isSome (!fmtChunkRef) then ()
                   else
                     let val step = IntInf.+ (sz64, pad64)
                     in
                       if IntInf.> (step, IntInf.- (fileSize, !pos)) then ()
                       else (skipInf (pos, step); scanLoop (cnt + 1))
                     end)
                else if tag = "ds64" then
                  let
                    val maxDs64 = IntInf.fromInt (Int.max (65536, #maxMetadataBytes lim))
                    val () =
                      if IntInf.< (sz64, IntInf.fromInt 28) orelse IntInf.> (sz64, maxDs64) then
                        bail (Wav.LimitExceeded, "ds64 chunk size out of bounds")
                      else ()
                    val sz = IntInf.toInt sz64
                    val body = readExact (src, pos, sz)
                    val () = if Word8Vector.length body < sz then bail (Wav.TruncatedData, "truncated ds64 chunk") else ()
                    val () = skipInf (pos, pad64)
                    val ds = Riff.parseDs64 body handle Riff.RiffError {message, ...} => bail (Wav.InvalidHeader, message)
                  in
                    ds64Ref := SOME ds;
                    scanLoop (cnt + 1)
                  end
                else if tag = "fmt " then
                  let
                    val () = if IntInf.> (sz64, IntInf.fromInt 65536) then bail (Wav.InvalidFmt, "fmt chunk too large") else ()
                    val sz = IntInf.toInt sz64
                    val body = readExact (src, pos, sz)
                    val () = if Word8Vector.length body < sz then bail (Wav.TruncatedData, "truncated fmt chunk") else ()
                    val () = skipInf (pos, pad64)
                  in
                    fmtChunkRef := SOME body;
                    if Option.isSome (!dataPosRef) then ()
                    else scanLoop (cnt + 1)
                  end
                else
                  let
                    val () =
                      if IntInf.> (sz64, IntInf.fromInt (#maxMetadataBytes lim)) then
                        bail (Wav.LimitExceeded, "metadata chunk exceeds limit")
                      else ()
                    val () =
                      if #mode lim = Wav.Strict andalso IntInf.> (IntInf.+ (sz64, pad64), IntInf.- (fileSize, !pos)) then
                        bail (Wav.TruncatedData, "truncated metadata chunk in WAV stream")
                      else ()
                    val () = skipInf (pos, IntInf.+ (sz64, pad64))
                  in scanLoop (cnt + 1) end
              end
          end

      val () = scanLoop 0
      val fmtV = case !fmtChunkRef of SOME fv => fv | NONE => bail (Wav.MissingFmt, "missing 'fmt ' chunk")
      val dPos = case !dataPosRef of SOME dp => dp | NONE => bail (Wav.MissingData, "missing 'data' chunk")
      val dBytes = case !dataBytesRef of SOME db => db | NONE => bail (Wav.MissingData, "missing 'data' chunk")
      val () = pos := dPos

      (* Reuse Wav.decodeDocumentWithLimits on a synthetic 0-byte data WAV using the caller's exact limits! *)
      val synth =
        Riff.encode {
          kind = if isRf64 then Riff.Rf64 else Riff.Riff32,
          formType = "WAVE",
          ds64 = NONE,
          chunks = [{fourcc = "fmt ", data = fmtV}, {fourcc = "data", data = Word8Vector.fromList []}]
        }
        handle Riff.RiffError {message, ...} => bail (Wav.InvalidHeader, message)
      val synthLim : Wav.limits = {
        mode = #mode lim,
        maxChannels = #maxChannels lim,
        maxSampleRate = #maxSampleRate lim,
        maxFrames = 0,
        maxDataBytes = 0,
        maxMetadataBytes = 65536,
        maxChunks = 8
      }
      val baseHdr = #header (Wav.decodeDocumentWithLimits synthLim synth)
        handle ex => (ByteSource.close src handle _ => (); raise ex)
      val audioFmt =
        case (#encoding baseHdr, #bitsPerSample baseHdr, #validBitsPerSample baseHdr) of
          (Wav.Pcm, 8, _) => Audio.U8
        | (Wav.Pcm, 16, _) => Audio.S16
        | (Wav.Pcm, 24, _) => Audio.S24
        | (Wav.Pcm, 32, 24) => Audio.S24In32
        | (Wav.Pcm, 32, _) => Audio.S32
        | (Wav.IeeeFloat, 32, _) => Audio.F32
        | (Wav.IeeeFloat, 64, _) => Audio.F64
        | _ => bail (Wav.UnsupportedEncoding, "WavStream reader supports linear PCM and IEEE Float only")
      val availDataBytes = IntInf.max (zeroInf, IntInf.- (fileSize, dPos))
      val () =
        if #mode lim = Wav.Strict then
          if IntInf.> (dBytes, availDataBytes) then
            bail (Wav.TruncatedData, "WAV stream 'data' chunk truncated")
          else if IntInf.mod (dBytes, IntInf.fromInt (#blockAlign baseHdr)) <> zeroInf then
            bail (Wav.TruncatedData, "WAV stream 'data' chunk not aligned to blockAlign")
          else ()
        else ()
      val effDataBytes = if #mode lim = Wav.Strict then dBytes else IntInf.min (dBytes, availDataBytes)
      val totalFrames = IntInf.div (effDataBytes, IntInf.fromInt (#blockAlign baseHdr))
      val fullHdr : Wav.header_info = {
        container = #container baseHdr, encoding = #encoding baseHdr, extensible = #extensible baseHdr,
        channels = #channels baseHdr, channelLayout = #channelLayout baseHdr, channelMask = #channelMask baseHdr,
        sampleRate = #sampleRate baseHdr, bitsPerSample = #bitsPerSample baseHdr, validBitsPerSample = #validBitsPerSample baseHdr,
        blockAlign = #blockAlign baseHdr, byteRate = #byteRate baseHdr,
        frameCount = totalFrames, dataBytes = effDataBytes
      }
    in {
      src = src, pos = pos, closed = ref false, header = fullHdr,
      audioFormat = audioFmt, remaining = ref totalFrames
    } end

  fun readerHeader (r : reader) = #header r
  fun framesRemaining (r : reader) = !(#remaining r)

  fun closeReader (r : reader) =
    if !(#closed r) then ()
    else (#closed r := true; ByteSource.close (#src r) handle _ => ())

  fun readFrames (r : reader, maxFrames : int) : Audio.t option =
    let
      val hdr = #header r
      val rem = !(#remaining r)
      val bpf = #blockAlign hdr
      val maxSafe = Int.max (1, maxIntVal div bpf)
      val want = Int.min (maxFrames, maxSafe)
      val toRead =
        if !(#closed r) orelse want <= 0 orelse IntInf.<= (rem, IntInf.fromInt 0) then 0
        else if IntInf.< (rem, IntInf.fromInt want) then IntInf.toInt rem
        else want
    in
      if toRead = 0 then NONE
      else
        let
          val raw = readExact (#src r, #pos r, toRead * bpf)
          val gotFrames = Word8Vector.length raw div bpf
          val exact0 =
            if Word8Vector.length raw = gotFrames * bpf then raw
            else Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 0, SOME (gotFrames * bpf)))
          val exact =
            if #encoding hdr = Wav.Pcm then maskValidBits (exact0, #bitsPerSample hdr div 8, #validBitsPerSample hdr)
            else exact0
        in
          if gotFrames = 0 then (#remaining r := IntInf.fromInt 0; NONE)
          else
            (#remaining r := IntInf.- (rem, IntInf.fromInt gotFrames);
             SOME (Audio.fromBytes {
               frames = gotFrames, sampleRate = #sampleRate hdr, format = #audioFormat r,
               layout = #channelLayout hdr, packing = Audio.Interleaved, bytes = exact
             }))
        end
    end

  fun foldFrames (lim : Wav.limits) {path, blockFrames} f init =
    let
      val blk = Int.max (1, blockFrames)
      val r = openReader lim path
      fun lp acc =
        case readFrames (r, blk) of
          NONE => acc
        | SOME a => lp (f (a, acc))
      val res = lp init handle ex => (closeReader r; raise ex)
      val () = closeReader r
    in res end

  (* ---- Streaming Writer with EBU Tech 3306 JUNK -> ds64 Backpatch ---- *)

  type writer = {
    sink : ByteSink.sink,
    closed : bool ref,
    dataSizeOff : IntInf.int,
    sampleRate : int,
    format : Audio.sample_format,
    layout : Audio.channel_layout,
    channels : int,
    bytesPerFrame : int,
    rf64 : bool,
    headerBytesBeforeData : int,
    framesWritten : IntInf.int ref,
    dataBytesWritten : IntInf.int ref
  }

  fun openWriter {path, sampleRate, format, layout, rf64, metadata} : writer =
    let
      val () = if sampleRate <= 0 then fail (Wav.InvalidFmt, "sampleRate must be positive") else ()
      val ch = Audio.layoutChannelCount layout
      val () = if ch < 1 orelse ch > 65535 then fail (Wav.InvalidFmt, "channel count must be in 1..65535") else ()
      val effFmt = case format of Audio.S8 => Audio.S16 | _ => format
      val bps = Audio.bytesPerSample effFmt
      val bpf = ch * bps
      val () = if bpf > 65535 then fail (Wav.InvalidFmt, "WAV stream blockAlign exceeds 65535") else ()
      val byteRateW = Word32.fromLargeInt (IntInf.min (maxU32Inf, IntInf.* (IntInf.fromInt sampleRate, IntInf.fromInt bpf)))
      val isFloat = Audio.isFloatFormat effFmt
      val tag = if isFloat then 0x0003 else 0x0001
      val vBits = Audio.bitsPerSample effFmt
      val mask = Audio.speakerMask layout
      val isCustom = case layout of Audio.CustomSpeakers _ => true | _ => false
      val useExt = ch > 2 orelse vBits <> bps * 8 orelse isCustom

      val sink = ByteSink.toFile path
      fun bail (ex : exn) = (ByteSink.close sink handle _ => (); raise ex)

      (* 12-byte RIFF/WAVE header + 36-byte JUNK placeholder (28-byte payload -> exact ds64 size!) *)
      val hdrBuf = ByteBuf.new 128
      val () = (
        ByteBuf.pushString (hdrBuf, if rf64 then "RF64" else "RIFF");
        ByteBuf.pushU32LE (hdrBuf, maxU32);
        ByteBuf.pushString (hdrBuf, "WAVE");
        ByteBuf.pushString (hdrBuf, if rf64 then "ds64" else "JUNK");
        ByteBuf.pushU32LE (hdrBuf, 0w28);
        ByteBuf.pushZeros (hdrBuf, 28)
      )
      (* fmt chunk *)
      val fmtBuf = ByteBuf.new 40
      val () =
        if useExt then (
          ByteBuf.pushU16LE (fmtBuf, 0xFFFE);
          ByteBuf.pushU16LE (fmtBuf, ch);
          ByteBuf.pushU32LE (fmtBuf, Word32.fromInt sampleRate);
          ByteBuf.pushU32LE (fmtBuf, byteRateW);
          ByteBuf.pushU16LE (fmtBuf, bpf);
          ByteBuf.pushU16LE (fmtBuf, bps * 8);
          ByteBuf.pushU16LE (fmtBuf, 22);
          ByteBuf.pushU16LE (fmtBuf, vBits);
          ByteBuf.pushU32LE (fmtBuf, mask);
          ByteBuf.pushU16LE (fmtBuf, tag);
          ByteBuf.pushBytes (fmtBuf, msGuid14)
        ) else (
          ByteBuf.pushU16LE (fmtBuf, tag);
          ByteBuf.pushU16LE (fmtBuf, ch);
          ByteBuf.pushU32LE (fmtBuf, Word32.fromInt sampleRate);
          ByteBuf.pushU32LE (fmtBuf, byteRateW);
          ByteBuf.pushU16LE (fmtBuf, bpf);
          ByteBuf.pushU16LE (fmtBuf, bps * 8);
          if isFloat then ByteBuf.pushU16LE (fmtBuf, 0) else ()
        )
      val () = Riff.pushChunk Binary.LittleEndian (hdrBuf, {fourcc = "fmt ", data = ByteBuf.toVector fmtBuf})
        handle Riff.RiffError {message, ...} => (ByteSink.close sink handle _ => (); fail (Wav.InvalidHeader, message))

      (* Emit any provided metadata chunks (excluding fmt/data/ds64) via Wav.encodeWith on 0-frame clip *)
      val () =
        (let
           val emptyClip = Audio.silence {frames = 0, sampleRate = sampleRate, format = effFmt, layout = layout, packing = Audio.Interleaved}
           val full = Wav.encodeWith {container = SOME Wav.RiffWave, encoding = if isFloat then Wav.IeeeFloat else Wav.Pcm, extensible = SOME useExt, blockAlign = NONE, emitPeak = false, metadata = metadata} emptyClip
           val rdoc = Riff.parse Riff.defaultLimits full
           val extras = List.filter (fn {fourcc, ...} => fourcc <> "fmt " andalso fourcc <> "fact" andalso fourcc <> "data" andalso fourcc <> "ds64") (#chunks rdoc)
         in
           List.app (fn c => Riff.pushChunk Binary.LittleEndian (hdrBuf, c)) extras
         end)
        handle Riff.RiffError {message, ...} => (ByteSink.close sink handle _ => (); fail (Wav.InvalidHeader, message))
             | ex => bail ex
      val () = ByteBuf.pushString (hdrBuf, "data")
      val preVec = ByteBuf.toVector hdrBuf
      val dataSizeOff = IntInf.fromInt (Word8Vector.length preVec)
      val () = ByteSink.writeBytes (sink, preVec) handle ex => bail ex
      val () = ByteSink.writeBytes (sink, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]) handle ex => bail ex
    in {
      sink = sink, closed = ref false, dataSizeOff = dataSizeOff,
      sampleRate = sampleRate, format = effFmt, layout = layout, channels = ch,
      bytesPerFrame = bpf, rf64 = rf64,
      headerBytesBeforeData = Word8Vector.length preVec + 4,
      framesWritten = ref (IntInf.fromInt 0),
      dataBytesWritten = ref (IntInf.fromInt 0)
    } end

  fun framesWritten (w : writer) = !(#framesWritten w)

  fun writeFrames (w : writer, clip : Audio.t) : unit =
    let
      val () = if !(#closed w) then fail (Wav.InvalidChunk, "WavStream writer already closed") else ()
      val () =
        if Audio.sampleRate clip <> #sampleRate w orelse Audio.channelCount clip <> #channels w then
          fail (Wav.InvalidFmt, "writeFrames clip sampleRate or channelCount mismatch")
        else ()
      val norm =
        if Audio.sampleFormat clip = #format w andalso Audio.packing clip = Audio.Interleaved then clip
        else AudioConvert.convertWith {
          format = #format w, packing = Audio.Interleaved,
          dither = AudioConvert.RoundNearest, scale = AudioConvert.AsymmetricFullScale, seed = NONE
        } clip
      val raw = Audio.toCompactBytes norm
      val () = ByteSink.writeBytes (#sink w, raw)
      val () = #framesWritten w := IntInf.+ (!(#framesWritten w), IntInf.fromInt (Audio.frameCount norm))
      val () = #dataBytesWritten w := IntInf.+ (!(#dataBytesWritten w), IntInf.fromInt (Word8Vector.length raw))
    in () end

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      let
        val () = #closed w := true
        fun finish () =
          let
            val dBytes = !(#dataBytesWritten w)
            val pad = if IntInf.mod (dBytes, IntInf.fromInt 2) = IntInf.fromInt 1 then 1 else 0
            val () = if pad = 1 then ByteSink.writeBytes (#sink w, Word8Vector.fromList [0w0]) else ()
            val totalFileBytes = IntInf.+ (IntInf.fromInt (#headerBytesBeforeData w), IntInf.+ (dBytes, IntInf.fromInt pad))
            val riffPayload64 = IntInf.- (totalFileBytes, IntInf.fromInt 8)
            val promoteRf64 = #rf64 w orelse IntInf.> (riffPayload64, maxU32Inf) orelse IntInf.> (dBytes, maxU32Inf)
          in
            if promoteRf64 then
              let
                val topBuf = ByteBuf.new 48
                val () = (
                  ByteBuf.pushString (topBuf, "RF64");
                  ByteBuf.pushU32LE (topBuf, maxU32);
                  ByteBuf.pushString (topBuf, "WAVE");
                  ByteBuf.pushString (topBuf, "ds64");
                  ByteBuf.pushU32LE (topBuf, 0w28);
                  ByteBuf.pushU64LE (topBuf, riffPayload64);
                  ByteBuf.pushU64LE (topBuf, dBytes);
                  ByteBuf.pushU64LE (topBuf, !(#framesWritten w));
                  ByteBuf.pushU32LE (topBuf, 0w0)
                )
                val dSzBuf = ByteBuf.new 4
                val () = ByteBuf.pushU32LE (dSzBuf, maxU32)
              in
                ByteSink.patchAt (#sink w, IntInf.fromInt 0, Word8VectorSlice.full (ByteBuf.toVector topBuf));
                ByteSink.patchAt (#sink w, #dataSizeOff w, Word8VectorSlice.full (ByteBuf.toVector dSzBuf))
              end
            else
              let
                val topBuf = ByteBuf.new 8
                val () = (
                  ByteBuf.pushString (topBuf, "RIFF");
                  ByteBuf.pushU32LE (topBuf, Word32.fromLargeInt riffPayload64)
                )
                val dSzBuf = ByteBuf.new 4
                val () = ByteBuf.pushU32LE (dSzBuf, Word32.fromLargeInt dBytes)
              in
                ByteSink.patchAt (#sink w, IntInf.fromInt 0, Word8VectorSlice.full (ByteBuf.toVector topBuf));
                ByteSink.patchAt (#sink w, #dataSizeOff w, Word8VectorSlice.full (ByteBuf.toVector dSzBuf))
              end
          end
        val () = finish () handle ex => (ByteSink.close (#sink w) handle _ => (); raise ex)
        val () = ByteSink.close (#sink w)
      in () end
end
