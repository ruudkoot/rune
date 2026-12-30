(* Microsoft RIFF WAVE, WAVEFORMATEXTENSIBLE, EBU Tech 3306 RF64, and Broadcast
   Wave (BWF) codec (docs/plans/lib/audio.md, M5-M7).

   Implements: WAV *)
structure Wav :> WAV =
struct
  structure M = WavMeta
  structure C = WavCodecs

  datatype container = RiffWave | Rf64Wave
  datatype encoding = Pcm | IeeeFloat | ALaw | MuLaw | ImaAdpcm | MsAdpcm
  datatype parse_mode = Strict | Lenient

  type bext = M.bext
  type cue_point = M.cue_point
  datatype loop_type = datatype M.loop_type
  type sampler_loop = M.sampler_loop
  type sampler = M.sampler
  type instrument = M.instrument
  type peak_entry = M.peak_entry
  type peak = M.peak

  type metadata = {
    info : Riff.info option,
    bext : bext option,
    cues : cue_point list,
    sampler : sampler option,
    instrument : instrument option,
    peak : peak option,
    ixml : string option,
    axml : string option,
    xmp : Word8Vector.vector option,
    id3 : Word8Vector.vector option,
    rawChunks : Riff.raw_chunk list
  }

  type header_info = {
    container : container,
    encoding : encoding,
    extensible : bool,
    channels : int,
    channelLayout : Audio.channel_layout,
    channelMask : Word32.word,
    sampleRate : int,
    bitsPerSample : int,
    validBitsPerSample : int,
    blockAlign : int,
    byteRate : int,
    frameCount : IntInf.int,
    dataBytes : IntInf.int
  }

  type document = {
    header : header_info,
    audio : Audio.t,
    metadata : metadata
  }

  type limits = {
    mode : parse_mode,
    maxChannels : int,
    maxSampleRate : int,
    maxFrames : int,
    maxDataBytes : int,
    maxMetadataBytes : int,
    maxChunks : int
  }

  type encode_options = {
    container : container option,
    encoding : encoding,
    extensible : bool option,
    blockAlign : int option,
    emitPeak : bool,
    metadata : metadata
  }

  datatype error_code =
      InvalidHeader
    | MissingFmt
    | MissingData
    | InvalidFmt
    | UnsupportedEncoding
    | InvalidChunk
    | TruncatedData
    | LimitExceeded

  exception WavError of {code : error_code, offset : int option, message : string}

  fun fail (code, offOpt, msg) = raise WavError {code = code, offset = offOpt, message = msg}

  val defaultLimits : limits = {
    mode = Lenient,
    maxChannels = 64,
    maxSampleRate = 768000,
    maxFrames = 134217728,
    maxDataBytes = 268435456,
    maxMetadataBytes = 16777216,
    maxChunks = 4096
  }

  val strictLimits : limits = {
    mode = Strict,
    maxChannels = 64,
    maxSampleRate = 768000,
    maxFrames = 134217728,
    maxDataBytes = 268435456,
    maxMetadataBytes = 16777216,
    maxChunks = 4096
  }

  val defaultMetadata : metadata = {
    info = NONE, bext = NONE, cues = [], sampler = NONE, instrument = NONE,
    peak = NONE, ixml = NONE, axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
  }

  val defaultEncodeOptions : encode_options = {
    container = NONE,
    encoding = Pcm,
    extensible = NONE,
    blockAlign = NONE,
    emitPeak = false,
    metadata = defaultMetadata
  }

  (* Microsoft KSDATAFORMAT_SUBTYPE base GUID tail (bytes 2..15) *)
  val msGuid14 : Word8Vector.vector = Word8Vector.fromList [
    0wx00, 0wx00, 0wx00, 0wx00, 0wx10, 0wx00,
    0wx80, 0wx00, 0wx00, 0wxAA, 0wx00, 0wx38, 0wx9B, 0wx71
  ]

  val maxU32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)
  val maxIntVal : int = Option.getOpt (Int.maxInt, 1073741823)
  val maxIntInf : IntInf.int = IntInf.fromInt maxIntVal

  fun validateLimits (lim : limits) : unit =
    if #maxChannels lim < 0 orelse #maxSampleRate lim < 0 orelse #maxFrames lim < 0
       orelse #maxDataBytes lim < 0 orelse #maxMetadataBytes lim < 0 orelse #maxChunks lim < 0 then
      fail (LimitExceeded, NONE, "WAV limits must be non-negative")
    else ()

  fun maskValidBits (raw : Word8Vector.vector, bpsBytes : int, validBits : int) : Word8Vector.vector =
    let
      val padBits = bpsBytes * 8 - validBits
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

  fun subVec (v, s, len) =
    if len <= 0 then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun tagToEncoding (tag : int) : encoding =
    case tag of
      0x0001 => Pcm
    | 0x0003 => IeeeFloat
    | 0x0006 => ALaw
    | 0x0007 => MuLaw
    | 0x0011 => ImaAdpcm
    | 0x0002 => MsAdpcm
    | _ => fail (UnsupportedEncoding, NONE, "unsupported WAV format tag 0x" ^ Int.fmt StringCvt.HEX tag)

  fun encodingToTag Pcm = 0x0001
    | encodingToTag IeeeFloat = 0x0003
    | encodingToTag ALaw = 0x0006
    | encodingToTag MuLaw = 0x0007
    | encodingToTag ImaAdpcm = 0x0011
    | encodingToTag MsAdpcm = 0x0002

  type parsed_fmt = {
    encoding : encoding,
    extensible : bool,
    channels : int,
    channelLayout : Audio.channel_layout,
    channelMask : Word32.word,
    sampleRate : int,
    bitsPerSample : int,
    validBitsPerSample : int,
    blockAlign : int,
    byteRate : int,
    samplesPerBlock : int,
    msCoeffs : (int * int) vector
  }

  fun parseFmt (lim : limits, v : Word8Vector.vector, off : int, len : int) : parsed_fmt =
    let
      val () = if len < 16 then fail (InvalidFmt, SOME off, "fmt chunk shorter than 16 bytes") else ()
      val rawTag = Binary.getU16LE (v, off)
      val channels = Binary.getU16LE (v, off + 2)
      val sampleRate =
        case Binary.u32ToInt (Binary.getU32LE (v, off + 4)) of
          SOME r => r
        | NONE => fail (LimitExceeded, SOME (off + 4), "sampleRate overflow")
      val byteRate = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, off + 8)), 0)
      val blockAlign = Binary.getU16LE (v, off + 12)
      val bitsPerSample = Binary.getU16LE (v, off + 14)

      val () =
        if channels < 1 then fail (InvalidFmt, SOME (off + 2), "channels must be >= 1")
        else if channels > #maxChannels lim then fail (LimitExceeded, SOME (off + 2), "channels exceeds maxChannels")
        else if sampleRate < 1 then fail (InvalidFmt, SOME (off + 4), "sampleRate must be >= 1")
        else if sampleRate > #maxSampleRate lim then fail (LimitExceeded, SOME (off + 4), "sampleRate exceeds maxSampleRate")
        else if blockAlign < 1 then fail (InvalidFmt, SOME (off + 12), "blockAlign must be >= 1")
        else ()

      val (enc, ext, validBits, chMask, spb, coeffs) =
        if rawTag = 0xFFFE then
          let
            val () = if len < 40 then fail (InvalidFmt, SOME off, "WAVEFORMATEXTENSIBLE fmt chunk shorter than 40 bytes") else ()
            val cbSize = Binary.getU16LE (v, off + 16)
            val () =
              if cbSize < 22 then fail (InvalidFmt, SOME (off + 16), "WAVEFORMATEXTENSIBLE cbSize < 22")
              else if #mode lim = Strict andalso cbSize > len - 18 then
                fail (InvalidFmt, SOME (off + 16), "WAVEFORMATEXTENSIBLE cbSize exceeds fmt chunk length")
              else ()
            val vBits = Binary.getU16LE (v, off + 18)
            val mask = Binary.getU32LE (v, off + 20)
            val subTag = Binary.getU16LE (v, off + 24)
            val tail = subVec (v, off + 26, 14)
            val () =
              if tail <> msGuid14 then
                fail (UnsupportedEncoding, SOME (off + 24), "unrecognized WAVEFORMATEXTENSIBLE SubFormat GUID")
              else ()
            val effValid = if vBits = 0 then bitsPerSample else vBits
            val () =
              if effValid < 1 orelse effValid > bitsPerSample then
                fail (InvalidFmt, SOME (off + 18), "wValidBitsPerSample out of container bit range")
              else ()
          in (tagToEncoding subTag, true, effValid, mask, 0, Vector.fromList []) end
        else
          let
            val enc0 = tagToEncoding rawTag
            val spb0 =
              if (enc0 = ImaAdpcm orelse enc0 = MsAdpcm) andalso len >= 20 then Binary.getU16LE (v, off + 18)
              else 0
            val coeffs0 =
              if enc0 = MsAdpcm andalso len >= 22 then
                let
                  val rawNC = Binary.getU16LE (v, off + 20)
                  val () =
                    if #mode lim = Strict andalso (rawNC < 7 orelse rawNC > 64 orelse rawNC > (len - 22) div 4) then
                      fail (InvalidFmt, SOME (off + 20), "invalid MS ADPCM coefficient count")
                    else ()
                  val nC = Int.min (64, rawNC)
                  val avail = (len - 22) div 4
                  val k = Int.min (nC, avail)
                in Vector.tabulate (k, fn i => (Binary.getI16LE (v, off + 22 + i * 4), Binary.getI16LE (v, off + 24 + i * 4))) end
              else Vector.fromList []
          in (enc0, false, bitsPerSample, 0w0, spb0, coeffs0) end

      val () =
        case enc of
          Pcm =>
            if bitsPerSample <> 8 andalso bitsPerSample <> 16 andalso bitsPerSample <> 24 andalso bitsPerSample <> 32 then
              fail (InvalidFmt, SOME (off + 14), "unsupported PCM bitsPerSample: " ^ Int.toString bitsPerSample)
            else if blockAlign <> channels * (bitsPerSample div 8) then
              fail (InvalidFmt, SOME (off + 12), "PCM blockAlign mismatch")
            else ()
        | IeeeFloat =>
            if bitsPerSample <> 32 andalso bitsPerSample <> 64 then
              fail (InvalidFmt, SOME (off + 14), "IEEE Float bitsPerSample must be 32 or 64")
            else if validBits <> bitsPerSample then
              fail (InvalidFmt, SOME (off + 18), "IEEE Float validBitsPerSample must match bitsPerSample")
            else if blockAlign <> channels * (bitsPerSample div 8) then
              fail (InvalidFmt, SOME (off + 12), "IEEE Float blockAlign mismatch")
            else ()
        | ALaw =>
            if bitsPerSample <> 8 orelse validBits <> 8 then fail (InvalidFmt, SOME (off + 14), "A-Law bitsPerSample must be 8")
            else if blockAlign <> channels then fail (InvalidFmt, SOME (off + 12), "A-Law blockAlign mismatch")
            else ()
        | MuLaw =>
            if bitsPerSample <> 8 orelse validBits <> 8 then fail (InvalidFmt, SOME (off + 14), "u-Law bitsPerSample must be 8")
            else if blockAlign <> channels then fail (InvalidFmt, SOME (off + 12), "u-Law blockAlign mismatch")
            else ()
        | ImaAdpcm =>
            if bitsPerSample <> 4 orelse validBits <> 4 orelse blockAlign < 4 * channels then
              fail (InvalidFmt, SOME (off + 12), "invalid IMA ADPCM fmt parameters")
            else
              let
                val maxSpb = 1 + ((blockAlign - 4 * channels) div (4 * channels)) * 8
              in
                if #mode lim = Strict andalso (blockAlign - 4 * channels) mod (4 * channels) <> 0 then
                  fail (InvalidFmt, SOME (off + 12), "IMA ADPCM blockAlign must be aligned to 4 * channels")
                else if spb > maxSpb then
                  fail (InvalidFmt, SOME (off + 18), "IMA ADPCM samplesPerBlock exceeds blockAlign capacity")
                else ()
              end
        | MsAdpcm =>
            if bitsPerSample <> 4 orelse validBits <> 4 orelse channels > 2 orelse blockAlign < 7 * channels then
              fail (InvalidFmt, SOME (off + 12), "invalid MS ADPCM fmt parameters")
            else
              let
                val maxSpb = 2 + ((blockAlign - 7 * channels) * 2) div channels
              in
                if spb > 0 andalso (spb < 2 orelse spb > maxSpb) then
                  fail (InvalidFmt, SOME (off + 18), "MS ADPCM samplesPerBlock out of blockAlign range")
                else ()
              end

      val lay = Audio.layoutFromMask (channels, chMask)
    in {
      encoding = enc, extensible = ext, channels = channels, channelLayout = lay,
      channelMask = chMask, sampleRate = sampleRate, bitsPerSample = bitsPerSample,
      validBitsPerSample = validBits, blockAlign = blockAlign, byteRate = byteRate,
      samplesPerBlock = spb, msCoeffs = coeffs
    } end

  fun computeFrameCount (mode : parse_mode, dataOff : int, fmt : parsed_fmt, factOpt : IntInf.int option, ds64Opt : Riff.ds64 option, dataBytes : IntInf.int) : IntInf.int =
    let
      val zero = IntInf.fromInt 0
      fun reconcile (rawFrames : IntInf.int, useFact : bool) : IntInf.int =
        let
          val declOpt =
            case factOpt of
              SOME f => SOME f
            | NONE =>
                if useFact then
                  (case ds64Opt of
                     SOME d => if IntInf.> (#sampleCount d, zero) then SOME (#sampleCount d) else NONE
                   | NONE => NONE)
                else NONE
        in
          case declOpt of
            SOME decl =>
              if mode = Strict andalso IntInf.> (decl, rawFrames) then
                fail (TruncatedData, SOME dataOff, "WAV fact/ds64 sample count exceeds decodable data frames")
              else if useFact then IntInf.min (decl, rawFrames)
              else rawFrames
          | NONE => rawFrames
        end
    in
      case #encoding fmt of
        Pcm =>
          let
            val (q, r) = IntInf.divMod (dataBytes, IntInf.fromInt (#blockAlign fmt))
            val () = if mode = Strict andalso r <> zero then fail (TruncatedData, SOME dataOff, "WAV PCM data length not aligned to blockAlign") else ()
          in reconcile (q, false) end
      | IeeeFloat =>
          let
            val (q, r) = IntInf.divMod (dataBytes, IntInf.fromInt (#blockAlign fmt))
            val () = if mode = Strict andalso r <> zero then fail (TruncatedData, SOME dataOff, "WAV IEEE Float data length not aligned to blockAlign") else ()
          in reconcile (q, false) end
      | ALaw =>
          let
            val (q, r) = IntInf.divMod (dataBytes, IntInf.fromInt (#channels fmt))
            val () = if mode = Strict andalso r <> zero then fail (TruncatedData, SOME dataOff, "WAV A-Law data length not aligned to channel count") else ()
          in reconcile (q, false) end
      | MuLaw =>
          let
            val (q, r) = IntInf.divMod (dataBytes, IntInf.fromInt (#channels fmt))
            val () = if mode = Strict andalso r <> zero then fail (TruncatedData, SOME dataOff, "WAV u-Law data length not aligned to channel count") else ()
          in reconcile (q, false) end
      | ImaAdpcm =>
          let
            val ch = #channels fmt
            val ba = #blockAlign fmt
            val maxSpb = 1 + ((ba - 4 * ch) div (4 * ch)) * 8
            val spb = if #samplesPerBlock fmt > 0 then Int.min (#samplesPerBlock fmt, maxSpb) else maxSpb
            val (blks, rem) = IntInf.divMod (dataBytes, IntInf.fromInt ba)
            val tail = if IntInf.>= (rem, IntInf.fromInt (4 * ch)) then 1 + ((IntInf.toInt rem - 4 * ch) div (4 * ch)) * 8 else 0
            val rawFrames = IntInf.+ (IntInf.* (blks, IntInf.fromInt spb), IntInf.fromInt (Int.min (spb, tail)))
          in reconcile (rawFrames, true) end
      | MsAdpcm =>
          let
            val ch = #channels fmt
            val ba = #blockAlign fmt
            val hdr = 7 * ch
            val maxSpb = ((ba - hdr) * 2) div ch + 2
            val spb = if #samplesPerBlock fmt >= 2 then Int.min (#samplesPerBlock fmt, maxSpb) else maxSpb
            val (blks, rem) = IntInf.divMod (dataBytes, IntInf.fromInt ba)
            val tail = if IntInf.>= (rem, IntInf.fromInt hdr) then 2 + ((IntInf.toInt rem - hdr) * 2) div ch else 0
            val rawFrames = IntInf.+ (IntInf.* (blks, IntInf.fromInt spb), IntInf.fromInt (Int.min (spb, tail)))
          in reconcile (rawFrames, true) end
    end

  fun toRiffLimits (lim : limits) : Riff.limits =
    let
      val maxFInf = IntInf.+ (IntInf.fromInt (#maxDataBytes lim), IntInf.+ (IntInf.fromInt (#maxMetadataBytes lim), IntInf.fromInt 65536))
      val maxFile = Int.max (65536, IntInf.toInt (IntInf.min (maxIntInf, maxFInf)))
    in {
      mode = case #mode lim of Strict => Riff.Strict | Lenient => Riff.Lenient,
      maxFileBytes = maxFile,
      maxChunkBytes = Int.max (#maxDataBytes lim, #maxMetadataBytes lim),
      maxChunks = #maxChunks lim,
      maxDepth = 16
    } end

  fun wrapRiff f =
    f ()
    handle Riff.RiffError {code, offset, message} =>
      let
        val wc =
          case code of
            Riff.InvalidHeader => InvalidHeader
          | Riff.TruncatedData => TruncatedData
          | Riff.LimitExceeded => LimitExceeded
          | _ => InvalidChunk
      in fail (wc, offset, message) end

  fun inspectWithLimits (lim : limits) (v : Word8Vector.vector) : header_info * parsed_fmt * Riff.chunk_view * Riff.chunk_view list * IntInf.int option =
    let
      val () = validateLimits lim
      val (hdr, views) = wrapRiff (fn () => Riff.scanChunks (toRiffLimits lim) v)
      val () =
        if #kind hdr = Riff.Rifx32 then
          fail (InvalidHeader, SOME 0, "big-endian RIFX WAVE container is not supported")
        else if #formType hdr <> "WAVE" then
          fail (InvalidHeader, SOME 8, "expected RIFF form 'WAVE', got '" ^ #formType hdr ^ "'")
        else ()
      val cont = case #kind hdr of Riff.Rf64 => Rf64Wave | _ => RiffWave
      val fmtView =
        case List.find (fn c => #fourcc c = "fmt ") views of
          SOME fv => fv
        | NONE => fail (MissingFmt, NONE, "WAV missing 'fmt ' chunk")
      val dataView =
        case List.find (fn c => #fourcc c = "data") views of
          SOME dv => dv
        | NONE => fail (MissingData, NONE, "WAV missing 'data' chunk")
      val factOpt =
        case List.find (fn c => #fourcc c = "fact") views of
          SOME fv =>
            if #length fv >= 4 then SOME (Word32.toLargeInt (Binary.getU32LE (v, #offset fv)))
            else if #mode lim = Strict then fail (InvalidChunk, SOME (#offset fv), "WAV 'fact' chunk shorter than 4 bytes")
            else NONE
        | NONE => NONE
      val fmt = parseFmt (lim, v, #offset fmtView, #length fmtView)
      val dataBytes64 =
        if #mode lim = Lenient then IntInf.fromInt (#length dataView)
        else #size64 dataView
      val () =
        if #mode lim = Strict andalso IntInf.> (#size64 dataView, IntInf.fromInt (#length dataView)) then
          fail (TruncatedData, SOME (#offset dataView), "WAV 'data' chunk truncated")
        else ()
      val frames = computeFrameCount (#mode lim, #offset dataView, fmt, factOpt, #ds64 hdr, dataBytes64)
      val hi : header_info = {
        container = cont,
        encoding = #encoding fmt,
        extensible = #extensible fmt,
        channels = #channels fmt,
        channelLayout = #channelLayout fmt,
        channelMask = #channelMask fmt,
        sampleRate = #sampleRate fmt,
        bitsPerSample = #bitsPerSample fmt,
        validBitsPerSample = #validBitsPerSample fmt,
        blockAlign = #blockAlign fmt,
        byteRate = #byteRate fmt,
        frameCount = frames,
        dataBytes = dataBytes64
      }
    in (hi, fmt, dataView, views, factOpt) end

  fun inspectHeader (v : Word8Vector.vector) : header_info =
    #1 (inspectWithLimits defaultLimits v)

  fun decodeSamples (lim : limits, fmt : parsed_fmt, v : Word8Vector.vector, dv : Riff.chunk_view, frames64 : IntInf.int) : Audio.t =
    let
      val () =
        if IntInf.> (frames64, IntInf.fromInt (#maxFrames lim)) then
          fail (LimitExceeded, SOME (#offset dv), "WAV frameCount exceeds maxFrames")
        else if #length dv > #maxDataBytes lim then
          fail (LimitExceeded, SOME (#offset dv), "WAV data bytes exceed maxDataBytes")
        else ()
      val frames = IntInf.toInt frames64
      val ch = #channels fmt
      val sr = #sampleRate fmt
      val lay = #channelLayout fmt
      val dOff = #offset dv
      val dLen = #length dv
    in
      case #encoding fmt of
        Pcm =>
          let
            val audioFmt =
              case (#bitsPerSample fmt, #validBitsPerSample fmt) of
                (8, _) => Audio.U8
              | (16, _) => Audio.S16
              | (24, _) => Audio.S24
              | (32, 24) => Audio.S24In32
              | (32, _) => Audio.S32
              | _ => fail (InvalidFmt, SOME dOff, "unsupported PCM bit depth")
            val needBytes = frames * #blockAlign fmt
            val raw = subVec (v, dOff, Int.min (needBytes, dLen))
            val effFrames = Word8Vector.length raw div #blockAlign fmt
            val exactRaw0 = if Word8Vector.length raw = effFrames * #blockAlign fmt then raw else subVec (raw, 0, effFrames * #blockAlign fmt)
            val exactRaw = maskValidBits (exactRaw0, #bitsPerSample fmt div 8, #validBitsPerSample fmt)
          in
            Audio.fromBytes {
              frames = effFrames, sampleRate = sr, format = audioFmt,
              layout = lay, packing = Audio.Interleaved, bytes = exactRaw
            }
          end
      | IeeeFloat =>
          let
            val audioFmt = if #bitsPerSample fmt = 64 then Audio.F64 else Audio.F32
            val needBytes = frames * #blockAlign fmt
            val raw = subVec (v, dOff, Int.min (needBytes, dLen))
            val effFrames = Word8Vector.length raw div #blockAlign fmt
            val exactRaw = if Word8Vector.length raw = effFrames * #blockAlign fmt then raw else subVec (raw, 0, effFrames * #blockAlign fmt)
          in
            Audio.fromBytes {
              frames = effFrames, sampleRate = sr, format = audioFmt,
              layout = lay, packing = Audio.Interleaved, bytes = exactRaw
            }
          end
      | ALaw =>
          let
            val effFrames = Int.min (frames, dLen div ch)
            val out = Word8Array.array (effFrames * ch * 2, 0w0)
            val totalS = effFrames * ch
            fun lp i =
              if i >= totalS then ()
              else (Binary.setU16LE (out, i * 2, C.decodeAlawByte (Word8Vector.sub (v, dOff + i))); lp (i + 1))
            val () = lp 0
          in
            Audio.fromBytes {frames = effFrames, sampleRate = sr, format = Audio.S16, layout = lay, packing = Audio.Interleaved, bytes = Word8Array.vector out}
          end
      | MuLaw =>
          let
            val effFrames = Int.min (frames, dLen div ch)
            val out = Word8Array.array (effFrames * ch * 2, 0w0)
            val totalS = effFrames * ch
            fun lp i =
              if i >= totalS then ()
              else (Binary.setU16LE (out, i * 2, C.decodeUlawByte (Word8Vector.sub (v, dOff + i))); lp (i + 1))
            val () = lp 0
          in
            Audio.fromBytes {frames = effFrames, sampleRate = sr, format = Audio.S16, layout = lay, packing = Audio.Interleaved, bytes = Word8Array.vector out}
          end
      | ImaAdpcm =>
          let
            val (pcmBytes, effFrames) = C.decodeImaAdpcm {
              channels = ch, blockAlign = #blockAlign fmt, samplesPerBlock = #samplesPerBlock fmt,
              maxFrames = SOME frames,
              data = v, dataOff = dOff, dataLen = dLen
            }
          in
            Audio.fromBytes {frames = effFrames, sampleRate = sr, format = Audio.S16, layout = lay, packing = Audio.Interleaved, bytes = pcmBytes}
          end
      | MsAdpcm =>
          let
            val (pcmBytes, effFrames) = C.decodeMsAdpcm {
              channels = ch, blockAlign = #blockAlign fmt, samplesPerBlock = #samplesPerBlock fmt,
              coeffs = #msCoeffs fmt, maxFrames = SOME frames,
              data = v, dataOff = dOff, dataLen = dLen
            }
          in
            Audio.fromBytes {frames = effFrames, sampleRate = sr, format = Audio.S16, layout = lay, packing = Audio.Interleaved, bytes = pcmBytes}
          end
    end

  fun parseMetadata (lim : limits, v : Word8Vector.vector, views : Riff.chunk_view list) : metadata =
    let
      val metaBudget = ref 0
      fun takeBytes (cv : Riff.chunk_view) : Word8Vector.vector =
        if #length cv > #maxMetadataBytes lim - !metaBudget then
          fail (LimitExceeded, SOME (#offset cv), "WAV metadata exceeds maxMetadataBytes")
        else
          (metaBudget := !metaBudget + #length cv;
           subVec (v, #offset cv, #length cv))

      val infoRef = ref (NONE : Riff.info option)
      val bextRef = ref (NONE : bext option)
      val cuesRef = ref ([] : cue_point list)
      val adtlRev = ref ([] : Word8Vector.vector list)
      val smplRef = ref (NONE : sampler option)
      val instRef = ref (NONE : instrument option)
      val peakRef = ref (NONE : peak option)
      val ixmlRef = ref (NONE : string option)
      val axmlRef = ref (NONE : string option)
      val xmpRef = ref (NONE : Word8Vector.vector option)
      val id3Ref = ref (NONE : Word8Vector.vector option)
      val rawRev = ref ([] : Riff.raw_chunk list)

      val () = List.app (fn cv =>
        case #fourcc cv of
          "fmt " => ()
        | "data" => ()
        | "fact" => ()
        | "ds64" => ()
        | "JUNK" => ()
        | "PAD " => ()
        | "FLLR" => ()
        | "bext" => bextRef := M.parseBext (takeBytes cv)
        | "cue " => cuesRef := M.parseCueChunk (takeBytes cv)
        | "smpl" => smplRef := M.parseSmpl (takeBytes cv)
        | "inst" => instRef := M.parseInst (takeBytes cv)
        | "PEAK" => peakRef := M.parsePeak (takeBytes cv)
        | "iXML" => ixmlRef := SOME (Byte.bytesToString (takeBytes cv))
        | "aXML" => axmlRef := SOME (Byte.bytesToString (takeBytes cv))
        | "_PMX" => xmpRef := SOME (takeBytes cv)
        | "id3 " => id3Ref := SOME (takeBytes cv)
        | "ID3 " => id3Ref := SOME (takeBytes cv)
        | "LIST" =>
            let val body = takeBytes cv
            in
              if Word8Vector.length body >= 4 then
                let val lt = Binary.fourcc (body, 0)
                in
                  if lt = "INFO" then infoRef := SOME (wrapRiff (fn () => Riff.parseInfo body))
                  else if lt = "adtl" then adtlRev := body :: !adtlRev
                  else rawRev := {fourcc = "LIST", data = body} :: !rawRev
                end
              else rawRev := {fourcc = "LIST", data = body} :: !rawRev
            end
        | other => rawRev := {fourcc = other, data = takeBytes cv} :: !rawRev) views

      val finalCues = List.foldl (fn (adtl, cs) => M.mergeAdtl (adtl, cs)) (!cuesRef) (List.rev (!adtlRev))
    in {
      info = !infoRef, bext = !bextRef, cues = finalCues,
      sampler = !smplRef, instrument = !instRef, peak = !peakRef,
      ixml = !ixmlRef, axml = !axmlRef, xmp = !xmpRef, id3 = !id3Ref,
      rawChunks = List.rev (!rawRev)
    } end

  fun decodeDocumentWithLimits (lim : limits) (v : Word8Vector.vector) : document =
    let
      val (hi, fmt, dv, views, _) = inspectWithLimits lim v
      val audio = decodeSamples (lim, fmt, v, dv, #frameCount hi)
      val meta = parseMetadata (lim, v, views)
    in {header = hi, audio = audio, metadata = meta} end

  fun decodeDocument v = decodeDocumentWithLimits defaultLimits v

  fun decodeWithLimits (lim : limits) (v : Word8Vector.vector) : Audio.t =
    let
      val (hi, fmt, dv, _, _) = inspectWithLimits lim v
    in decodeSamples (lim, fmt, v, dv, #frameCount hi) end

  fun decode v = decodeWithLimits defaultLimits v

  val maxWavFileCap : IntInf.int = IntInf.fromInt (300 * 1024 * 1024)

  fun maxWavBytesFor (lim : limits) : IntInf.int =
    let
      val d = IntInf.fromInt (Int.max (0, #maxDataBytes lim))
      val m = IntInf.fromInt (Int.max (0, #maxMetadataBytes lim))
    in
      IntInf.min (maxWavFileCap, IntInf.+ (d, IntInf.+ (m, IntInf.fromInt 65536)))
    end

  fun readWavBounded (cap : IntInf.int, path : string) : Word8Vector.vector =
    FileIo.readBytesBounded (cap, path)
    handle FileIo.FileTooLarge _ =>
      fail (LimitExceeded, NONE, "WAV file exceeds bounded size limit: " ^ path)

  fun decodeFileWithLimits (lim : limits) (path : string) : Audio.t =
    decodeWithLimits lim (readWavBounded (maxWavBytesFor lim, path))

  fun decodeDocumentFileWithLimits (lim : limits) (path : string) : document =
    decodeDocumentWithLimits lim (readWavBounded (maxWavBytesFor lim, path))

  fun decodeFile path = decodeFileWithLimits defaultLimits path
  fun decodeDocumentFile path = decodeDocumentFileWithLimits defaultLimits path

  (* ---- Peak Computation & Encoding ---- *)

  fun computePeak (a : Audio.t) : peak =
    let
      val fr = Audio.frameCount a
      val ch = Audio.channelCount a
      val entries =
        List.tabulate (ch, fn c =>
          let
            fun lp (i, bestV, bestI) =
              if i >= fr then {value = bestV, position = bestI}
              else
                let val x = Real.abs (Audio.getSampleF64 (a, i, c))
                in if x > bestV then lp (i + 1, x, i) else lp (i + 1, bestV, bestI) end
          in lp (0, 0.0, 0) end)
    in {version = 1, timestamp = 0w0, channels = entries} end

  fun encodeMetadataChunks (meta : metadata) : Riff.raw_chunk list =
    let
      val pre =
        (case #bext meta of SOME b => [M.encodeBext b] | NONE => [])
        @ (case #peak meta of SOME p => [M.encodePeak p] | NONE => [])
        @ (case #info meta of SOME i => (case Riff.encodeInfo i of SOME c => [c] | NONE => []) | NONE => [])
        @ M.encodeCues (#cues meta)
        @ (case #sampler meta of SOME s => [M.encodeSmpl s] | NONE => [])
        @ (case #instrument meta of SOME i => [M.encodeInst i] | NONE => [])
        @ (case #ixml meta of SOME s => [{fourcc = "iXML", data = Byte.stringToBytes s}] | NONE => [])
        @ (case #axml meta of SOME s => [{fourcc = "aXML", data = Byte.stringToBytes s}] | NONE => [])
        @ (case #xmp meta of SOME b => [{fourcc = "_PMX", data = b}] | NONE => [])
        @ (case #id3 meta of SOME b => [{fourcc = "id3 ", data = b}] | NONE => [])
        @ #rawChunks meta
    in pre end

  fun encodeWith (opts : encode_options) (a0 : Audio.t) : Word8Vector.vector =
    let
      val a = Audio.repack Audio.Interleaved a0
      val ch = Audio.channelCount a
      val sr = Audio.sampleRate a
      val fr = Audio.frameCount a
      val lay = Audio.channelLayout a
      val mask = Audio.speakerMask lay
      val enc = #encoding opts

      fun clampByteRate (sr0 : int, ba0 : int) : Word32.word =
        Word32.fromLargeInt (IntInf.min (maxU32Inf, IntInf.* (IntInf.fromInt sr0, IntInf.fromInt ba0)))
      fun clampAdpcmByteRate (sr0 : int, ba0 : int, spb0 : int) : Word32.word =
        Word32.fromLargeInt (IntInf.max (IntInf.fromInt 1, IntInf.min (maxU32Inf, IntInf.div (IntInf.* (IntInf.fromInt sr0, IntInf.fromInt ba0), IntInf.fromInt spb0))))

      val (dataBytes, bitsPerSample, validBits, blockAlign, byteRateW, extraFmt, needsFact) =
        case enc of
          Pcm =>
            let
              val pcmAudio =
                case Audio.sampleFormat a of
                  Audio.U8 => a | Audio.S16 => a | Audio.S24 => a | Audio.S24In32 => a | Audio.S32 => a
                | Audio.S8 => AudioConvert.convertFormat Audio.S16 a
                | Audio.F32 => AudioConvert.convertFormat Audio.S24 a
                | Audio.F64 => AudioConvert.convertFormat Audio.S32 a
              val bps = Audio.bytesPerSample (Audio.sampleFormat pcmAudio)
              val vBits = Audio.bitsPerSample (Audio.sampleFormat pcmAudio)
              val ba = ch * bps
              val () = if ba > 65535 then fail (InvalidFmt, NONE, "WAV PCM blockAlign exceeds 65535") else ()
            in (Audio.toCompactBytes pcmAudio, bps * 8, vBits, ba, clampByteRate (sr, ba), Word8Vector.fromList [], false) end
        | IeeeFloat =>
            let
              val fltAudio =
                case Audio.sampleFormat a of
                  Audio.F32 => a | Audio.F64 => a
                | _ => AudioConvert.convertFormat Audio.F32 a
              val bps = Audio.bytesPerSample (Audio.sampleFormat fltAudio)
              val ba = ch * bps
              val () = if ba > 65535 then fail (InvalidFmt, NONE, "WAV IEEE Float blockAlign exceeds 65535") else ()
            in (Audio.toCompactBytes fltAudio, bps * 8, bps * 8, ba, clampByteRate (sr, ba), Word8Vector.fromList [], true) end
        | ALaw =>
            let
              val () = if ch > 65535 then fail (InvalidFmt, NONE, "WAV A-Law channel count exceeds 65535") else ()
              val buf = ByteBuf.new (fr * ch)
              fun lp i =
                if i >= fr then ()
                else
                  let fun lc c = if c >= ch then () else (ByteBuf.pushByte (buf, C.encodeAlawSample (Audio.getSampleS16 (a, i, c))); lc (c + 1))
                  in lc 0; lp (i + 1) end
              val () = lp 0
            in (ByteBuf.toVector buf, 8, 8, ch, clampByteRate (sr, ch), Word8Vector.fromList [], true) end
        | MuLaw =>
            let
              val () = if ch > 65535 then fail (InvalidFmt, NONE, "WAV u-Law channel count exceeds 65535") else ()
              val buf = ByteBuf.new (fr * ch)
              fun lp i =
                if i >= fr then ()
                else
                  let fun lc c = if c >= ch then () else (ByteBuf.pushByte (buf, C.encodeUlawSample (Audio.getSampleS16 (a, i, c))); lc (c + 1))
                  in lc 0; lp (i + 1) end
              val () = lp 0
            in (ByteBuf.toVector buf, 8, 8, ch, clampByteRate (sr, ch), Word8Vector.fromList [], true) end
        | ImaAdpcm =>
            let
              val defBa = Int.max (256 * ch, 512)
              val ba = Option.getOpt (#blockAlign opts, defBa)
              val () =
                if ba < 4 * ch orelse ba > 65535 orelse (ba - 4 * ch) mod (4 * ch) <> 0 then
                  fail (InvalidFmt, NONE, "invalid IMA ADPCM blockAlign")
                else ()
              val (raw, spb) = C.encodeImaAdpcm {channels = ch, blockAlign = ba, audio = a}
              val br = clampAdpcmByteRate (sr, ba, spb)
              val ex = ByteBuf.new 2
              val () = ByteBuf.pushU16LE (ex, spb)
            in (raw, 4, 4, ba, br, ByteBuf.toVector ex, true) end
        | MsAdpcm =>
            let
              val () = if ch > 2 then fail (InvalidFmt, NONE, "MS ADPCM supports 1 or 2 channels only") else ()
              val defBa = 256 * ch
              val ba = Option.getOpt (#blockAlign opts, defBa)
              val () =
                if ba < 7 * ch orelse ba > 65535 then
                  fail (InvalidFmt, NONE, "invalid MS ADPCM blockAlign")
                else ()
              val (raw, spb) = C.encodeMsAdpcm {channels = ch, blockAlign = ba, audio = a}
              val br = clampAdpcmByteRate (sr, ba, spb)
              val ex = ByteBuf.new 32
              val () = (
                ByteBuf.pushU16LE (ex, spb);
                ByteBuf.pushU16LE (ex, 7);
                Vector.app (fn (c1, c2) => (ByteBuf.pushU16LE (ex, c1); ByteBuf.pushU16LE (ex, c2))) C.msDefaultCoeffs
              )
            in (raw, 4, 4, ba, br, ByteBuf.toVector ex, true) end

      val isCustomSpeaker = case lay of Audio.CustomSpeakers _ => true | _ => false
      val useExt =
        if enc = ImaAdpcm orelse enc = MsAdpcm then false
        else
          case #extensible opts of
            SOME b => b
          | NONE => ch > 2 orelse validBits <> bitsPerSample orelse isCustomSpeaker

      val fmtBuf = ByteBuf.new 40
      val () =
        if useExt then (
          ByteBuf.pushU16LE (fmtBuf, 0xFFFE);
          ByteBuf.pushU16LE (fmtBuf, ch);
          ByteBuf.pushU32LE (fmtBuf, Word32.fromInt sr);
          ByteBuf.pushU32LE (fmtBuf, byteRateW);
          ByteBuf.pushU16LE (fmtBuf, blockAlign);
          ByteBuf.pushU16LE (fmtBuf, bitsPerSample);
          ByteBuf.pushU16LE (fmtBuf, 22);
          ByteBuf.pushU16LE (fmtBuf, validBits);
          ByteBuf.pushU32LE (fmtBuf, mask);
          ByteBuf.pushU16LE (fmtBuf, encodingToTag enc);
          ByteBuf.pushBytes (fmtBuf, msGuid14)
        ) else (
          ByteBuf.pushU16LE (fmtBuf, encodingToTag enc);
          ByteBuf.pushU16LE (fmtBuf, ch);
          ByteBuf.pushU32LE (fmtBuf, Word32.fromInt sr);
          ByteBuf.pushU32LE (fmtBuf, byteRateW);
          ByteBuf.pushU16LE (fmtBuf, blockAlign);
          ByteBuf.pushU16LE (fmtBuf, bitsPerSample);
          if Word8Vector.length extraFmt > 0 then (
            ByteBuf.pushU16LE (fmtBuf, Word8Vector.length extraFmt);
            ByteBuf.pushBytes (fmtBuf, extraFmt)
          ) else if enc <> Pcm then
            ByteBuf.pushU16LE (fmtBuf, 0)
          else ()
        )

      val fmtChunk : Riff.raw_chunk = {fourcc = "fmt ", data = ByteBuf.toVector fmtBuf}
      val factChunks =
        if needsFact then
          let val fb = ByteBuf.new 4
              val () = ByteBuf.pushU32LE (fb, Word32.fromLargeInt (IntInf.min (maxU32Inf, IntInf.fromInt fr)))
          in [{fourcc = "fact", data = ByteBuf.toVector fb}] end
        else []

      val meta0 = #metadata opts
      val meta1 =
        if #emitPeak opts andalso not (Option.isSome (#peak meta0)) then
          {info = #info meta0, bext = #bext meta0, cues = #cues meta0, sampler = #sampler meta0,
           instrument = #instrument meta0, peak = SOME (computePeak a), ixml = #ixml meta0,
           axml = #axml meta0, xmp = #xmp meta0, id3 = #id3 meta0, rawChunks = #rawChunks meta0}
        else meta0
      val metaChunks = encodeMetadataChunks meta1
      val dataChunk : Riff.raw_chunk = {fourcc = "data", data = dataBytes}
      val allChunks = [fmtChunk] @ factChunks @ metaChunks @ [dataChunk]
      val estPayload =
        List.foldl (fn (c, acc) =>
          let val l = Word8Vector.length (#data c)
          in IntInf.+ (acc, IntInf.fromInt (8 + l + (l mod 2))) end) (IntInf.fromInt 4) allChunks

      val kind =
        case #container opts of
          SOME Rf64Wave => Riff.Rf64
        | SOME RiffWave => Riff.Riff32
        | NONE => if IntInf.> (estPayload, maxU32Inf) then Riff.Rf64 else Riff.Riff32
      val dsOpt =
        case kind of
          Riff.Rf64 =>
            SOME {riffSize = IntInf.fromInt 0, dataSize = IntInf.fromInt (Word8Vector.length dataBytes),
                  sampleCount = IntInf.fromInt fr, table = []}
        | _ => NONE
    in
      wrapRiff (fn () =>
        Riff.encode {
          kind = kind,
          formType = "WAVE",
          ds64 = dsOpt,
          chunks = allChunks
        })
    end

  fun encode (a : Audio.t) : Word8Vector.vector =
    let
      val enc = if Audio.isFloatFormat (Audio.sampleFormat a) then IeeeFloat else Pcm
    in
      encodeWith {
        container = NONE, encoding = enc, extensible = NONE, blockAlign = NONE,
        emitPeak = false, metadata = defaultMetadata
      } a
    end

  fun writeFileWith opts path a = FileIo.writeBytes (path, encodeWith opts a)
  fun writeFile path a = FileIo.writeBytes (path, encode a)
  fun writeAtomicWith opts path a = FileIo.writeBytesAtomic (path, encodeWith opts a)
  fun writeAtomic path a = FileIo.writeBytesAtomic (path, encode a)

  fun encodeFile path a = writeFile path a
  fun encodeFileWith opts path a = writeFileWith opts path a

  fun updateMetadata {bytes, metadata} : Word8Vector.vector =
    let
      val doc = wrapRiff (fn () => Riff.parse Riff.defaultLimits bytes)
      val () =
        if #kind doc = Riff.Rifx32 then fail (InvalidHeader, SOME 0, "big-endian RIFX WAVE is not supported")
        else if #formType doc <> "WAVE" then fail (InvalidHeader, SOME 8, "not a WAVE file")
        else ()
      val coreChunks =
        List.filter (fn {fourcc, ...} => fourcc = "fmt " orelse fourcc = "fact" orelse fourcc = "data") (#chunks doc)
      val preCore = List.filter (fn {fourcc, ...} => fourcc <> "data") coreChunks
      val dataOnly = List.filter (fn {fourcc, ...} => fourcc = "data") coreChunks
      val () =
        if not (List.exists (fn {fourcc, ...} => fourcc = "fmt ") preCore) then
          fail (MissingFmt, NONE, "WAV missing 'fmt ' chunk")
        else if null dataOnly then
          fail (MissingData, NONE, "WAV missing 'data' chunk")
        else ()
      val metaChunks = encodeMetadataChunks metadata
      val newDs64 =
        case #ds64 doc of
          NONE => NONE
        | SOME d =>
            SOME {riffSize = IntInf.fromInt 0, dataSize = IntInf.fromInt 0,
                  sampleCount = #sampleCount d, table = []}
    in
      wrapRiff (fn () =>
        Riff.encode {
          kind = #kind doc,
          formType = "WAVE",
          ds64 = newDs64,
          chunks = preCore @ metaChunks @ dataOnly
        })
    end

  fun updateMetadataWith (f : metadata -> metadata) (bytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val (_, _, _, views, _) = inspectWithLimits defaultLimits bytes
      val curMeta = parseMetadata (defaultLimits, bytes, views)
    in
      updateMetadata {bytes = bytes, metadata = f curMeta}
    end

  fun updateMetadataFile (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytes (path, updateMetadataWith f (readWavBounded (maxWavFileCap, path)))

  fun updateMetadataAtomic (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytesAtomic (path, updateMetadataWith f (readWavBounded (maxWavFileCap, path)))
end
