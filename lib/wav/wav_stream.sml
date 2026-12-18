(* Constant-memory block-streaming WAVE and RF64 file reader and writer
   (docs/plans/lib/audio.md, M8).

   Implements: WAV_STREAM *)
structure WavStream :> WAV_STREAM =
struct
  val maxU32 : Word32.word = 0wxFFFFFFFF
  val maxU32Inf : IntInf.int = Word32.toLargeInt maxU32
  val msGuid14 : Word8Vector.vector = Word8Vector.fromList [
    0wx00, 0wx00, 0wx00, 0wx00, 0wx10, 0wx00,
    0wx80, 0wx00, 0wx00, 0wxAA, 0wx00, 0wx38, 0wx9B, 0wx71
  ]

  type reader = {
    ins : BinIO.instream,
    closed : bool ref,
    header : Wav.header_info,
    audioFormat : Audio.sample_format,
    remaining : IntInf.int ref
  }

  fun fail (c, m) = raise Wav.WavError {code = c, offset = NONE, message = m}

  fun readExact (ins : BinIO.instream, n : int) : Word8Vector.vector =
    let
      fun lp (rem, acc) =
        if rem <= 0 then Word8Vector.concat (List.rev acc)
        else
          let val chunk = BinIO.inputN (ins, rem)
              val got = Word8Vector.length chunk
          in if got = 0 then Word8Vector.concat (List.rev acc) else lp (rem - got, chunk :: acc) end
    in lp (n, []) end

  fun skipExact (ins : BinIO.instream, n : int) : unit =
    let
      fun lp rem =
        if rem <= 0 then ()
        else
          let val k = Int.min (65536, rem)
              val chunk = BinIO.inputN (ins, k)
          in if Word8Vector.length chunk = 0 then () else lp (rem - Word8Vector.length chunk) end
    in lp n end

  fun openReader (lim : Wav.limits) (path : string) : reader =
    let
      val ins = BinIO.openIn path
      fun bail (c, m) = (BinIO.closeIn ins handle _ => (); fail (c, m))
      val hdr12 = readExact (ins, 12)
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
      val dataBytesRef = ref (NONE : IntInf.int option)

      fun scanLoop cnt =
        if cnt >= #maxChunks lim then bail (Wav.LimitExceeded, "streaming WAV exceeded maxChunks")
        else
          let val ch8 = readExact (ins, 8)
          in
            if Word8Vector.length ch8 < 8 then bail (Wav.MissingData, "WAV stream missing 'data' chunk")
            else
              let
                val tag = Binary.fourcc (ch8, 0)
                val szW = Binary.getU32LE (ch8, 4)
                val sz64 =
                  if szW = maxU32 then
                    case !ds64Ref of
                      SOME d =>
                        if tag = "data" then #dataSize d
                        else Option.getOpt (Option.map #2 (List.find (fn (t, _) => t = tag) (#table d)), Word32.toLargeInt szW)
                    | NONE => Word32.toLargeInt szW
                  else Word32.toLargeInt szW
              in
                if tag = "data" then
                  dataBytesRef := SOME sz64
                else if tag = "ds64" then
                  let
                    val maxDs64 = IntInf.fromInt (Int.max (65536, #maxMetadataBytes lim))
                    val () =
                      if IntInf.< (sz64, IntInf.fromInt 28) orelse IntInf.> (sz64, maxDs64) then
                        bail (Wav.LimitExceeded, "ds64 chunk size out of bounds")
                      else ()
                    val sz = IntInf.toInt sz64
                    val body = readExact (ins, sz)
                    val () = if Word8Vector.length body < sz then bail (Wav.TruncatedData, "truncated ds64 chunk") else ()
                    val () = if sz mod 2 = 1 then skipExact (ins, 1) else ()
                    val ds = Riff.parseDs64 body handle Riff.RiffError {message, ...} => bail (Wav.InvalidHeader, message)
                  in
                    ds64Ref := SOME ds;
                    scanLoop (cnt + 1)
                  end
                else if tag = "fmt " then
                  let
                    val () = if IntInf.> (sz64, IntInf.fromInt 65536) then bail (Wav.InvalidFmt, "fmt chunk too large") else ()
                    val sz = IntInf.toInt sz64
                    val body = readExact (ins, sz)
                    val () = if Word8Vector.length body < sz then bail (Wav.TruncatedData, "truncated fmt chunk") else ()
                    val () = if sz mod 2 = 1 then skipExact (ins, 1) else ()
                  in
                    fmtChunkRef := SOME body;
                    scanLoop (cnt + 1)
                  end
                else
                  let
                    val sz = if IntInf.> (sz64, IntInf.fromInt (#maxMetadataBytes lim)) then bail (Wav.LimitExceeded, "metadata chunk exceeds limit") else IntInf.toInt sz64
                    val () = skipExact (ins, sz + (if sz mod 2 = 1 then 1 else 0))
                  in scanLoop (cnt + 1) end
              end
          end

      val () = scanLoop 0
      val fmtV = case !fmtChunkRef of SOME fv => fv | NONE => bail (Wav.MissingFmt, "missing 'fmt ' before 'data'")
      val dBytes = case !dataBytesRef of SOME db => db | NONE => bail (Wav.MissingData, "missing 'data' chunk")
      (* Reuse Wav.inspectHeader on a minimal synthetic 0-byte data WAV to validate fmt strictly! *)
      val synth =
        Riff.encode {
          kind = if isRf64 then Riff.Rf64 else Riff.Riff32,
          formType = "WAVE",
          ds64 = NONE,
          chunks = [{fourcc = "fmt ", data = fmtV}, {fourcc = "data", data = Word8Vector.fromList []}]
        }
        handle Riff.RiffError {message, ...} => bail (Wav.InvalidHeader, message)
      val baseHdr = Wav.inspectHeader synth handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
      val () =
        if #channels baseHdr > #maxChannels lim orelse #sampleRate baseHdr > #maxSampleRate lim then
          bail (Wav.LimitExceeded, "WAV stream header exceeds limits")
        else ()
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
      val totalFrames = IntInf.div (dBytes, IntInf.fromInt (#blockAlign baseHdr))
      val fullHdr : Wav.header_info = {
        container = #container baseHdr, encoding = #encoding baseHdr, extensible = #extensible baseHdr,
        channels = #channels baseHdr, channelLayout = #channelLayout baseHdr, channelMask = #channelMask baseHdr,
        sampleRate = #sampleRate baseHdr, bitsPerSample = #bitsPerSample baseHdr, validBitsPerSample = #validBitsPerSample baseHdr,
        blockAlign = #blockAlign baseHdr, byteRate = #byteRate baseHdr,
        frameCount = totalFrames, dataBytes = dBytes
      }
    in {
      ins = ins, closed = ref false, header = fullHdr,
      audioFormat = audioFmt, remaining = ref totalFrames
    } end

  fun readerHeader (r : reader) = #header r
  fun framesRemaining (r : reader) = !(#remaining r)

  fun closeReader (r : reader) =
    if !(#closed r) then ()
    else (#closed r := true; BinIO.closeIn (#ins r) handle _ => ())

  fun readFrames (r : reader, maxFrames : int) : Audio.t =
    let
      val hdr = #header r
      val rem = !(#remaining r)
      val toRead =
        if !(#closed r) orelse maxFrames <= 0 orelse IntInf.<= (rem, IntInf.fromInt 0) then 0
        else if IntInf.< (rem, IntInf.fromInt maxFrames) then IntInf.toInt rem
        else maxFrames
    in
      if toRead = 0 then
        Audio.silence {
          frames = 0, sampleRate = #sampleRate hdr, format = #audioFormat r,
          layout = #channelLayout hdr, packing = Audio.Interleaved
        }
      else
        let
          val bpf = #blockAlign hdr
          val raw = readExact (#ins r, toRead * bpf)
          val gotFrames = Word8Vector.length raw div bpf
          val exact =
            if Word8Vector.length raw = gotFrames * bpf then raw
            else Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 0, SOME (gotFrames * bpf)))
          val () = #remaining r := IntInf.- (rem, IntInf.fromInt gotFrames)
        in
          Audio.fromBytes {
            frames = gotFrames, sampleRate = #sampleRate hdr, format = #audioFormat r,
            layout = #channelLayout hdr, packing = Audio.Interleaved, bytes = exact
          }
        end
    end

  fun foldFrames (lim : Wav.limits) {path, blockFrames} f init =
    let
      val blk = Int.max (1, blockFrames)
      val r = openReader lim path
      fun lp acc =
        let val a = readFrames (r, blk)
        in if Audio.frameCount a = 0 then acc else lp (f (a, acc)) end
      val res = lp init handle ex => (closeReader r; raise ex)
      val () = closeReader r
    in res end

  (* ---- Streaming Writer with EBU Tech 3306 JUNK -> ds64 Backpatch ---- *)

  type writer = {
    outs : BinIO.outstream,
    closed : bool ref,
    startPos : BinIO.StreamIO.out_pos,
    dataSizePos : BinIO.StreamIO.out_pos,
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
      val effFmt = case format of Audio.S8 => Audio.S16 | _ => format
      val bps = Audio.bytesPerSample effFmt
      val bpf = ch * bps
      val isFloat = Audio.isFloatFormat effFmt
      val tag = if isFloat then 0x0003 else 0x0001
      val vBits = Audio.bitsPerSample effFmt
      val mask = Audio.speakerMask layout
      val isCustom = case layout of Audio.CustomSpeakers _ => true | _ => false
      val useExt = ch > 2 orelse vBits <> bps * 8 orelse isCustom

      val outs = BinIO.openOut path
      fun bail (ex : exn) = (BinIO.closeOut outs handle _ => (); raise ex)
      val startPos = BinIO.getPosOut outs
        handle ex => bail ex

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
          ByteBuf.pushU32LE (fmtBuf, Word32.fromInt (sampleRate * bpf));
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
          ByteBuf.pushU32LE (fmtBuf, Word32.fromInt (sampleRate * bpf));
          ByteBuf.pushU16LE (fmtBuf, bpf);
          ByteBuf.pushU16LE (fmtBuf, bps * 8);
          if isFloat then ByteBuf.pushU16LE (fmtBuf, 0) else ()
        )
      val () = Riff.pushChunk Binary.LittleEndian (hdrBuf, {fourcc = "fmt ", data = ByteBuf.toVector fmtBuf})
        handle Riff.RiffError {message, ...} => (BinIO.closeOut outs handle _ => (); fail (Wav.InvalidHeader, message))

      (* Emit any provided metadata chunks (excluding fmt/data) via Wav.encodeWith on 0-frame clip *)
      val () =
        (let
           val emptyClip = Audio.silence {frames = 0, sampleRate = sampleRate, format = effFmt, layout = layout, packing = Audio.Interleaved}
           val full = Wav.encodeWith {container = SOME Wav.RiffWave, encoding = if isFloat then Wav.IeeeFloat else Wav.Pcm, extensible = SOME useExt, blockAlign = NONE, emitPeak = false, metadata = metadata} emptyClip
           val rdoc = Riff.parse Riff.defaultLimits full
           val extras = List.filter (fn {fourcc, ...} => fourcc <> "fmt " andalso fourcc <> "fact" andalso fourcc <> "data") (#chunks rdoc)
         in
           List.app (fn c => Riff.pushChunk Binary.LittleEndian (hdrBuf, c)) extras
         end)
        handle Riff.RiffError {message, ...} => (BinIO.closeOut outs handle _ => (); fail (Wav.InvalidHeader, message))
             | ex => bail ex
      val () = ByteBuf.pushString (hdrBuf, "data")
      val preVec = ByteBuf.toVector hdrBuf
      val () = BinIO.output (outs, preVec) handle ex => bail ex
      val dataSizePos = BinIO.getPosOut outs handle ex => bail ex
      val () = BinIO.output (outs, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]) handle ex => bail ex
    in {
      outs = outs, closed = ref false, startPos = startPos, dataSizePos = dataSizePos,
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
      val () = BinIO.output (#outs w, raw)
      val () = #framesWritten w := IntInf.+ (!(#framesWritten w), IntInf.fromInt (Audio.frameCount norm))
      val () = #dataBytesWritten w := IntInf.+ (!(#dataBytesWritten w), IntInf.fromInt (Word8Vector.length raw))
    in () end

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      let
        val () = #closed w := true
        val dBytes = !(#dataBytesWritten w)
        val pad = if IntInf.mod (dBytes, IntInf.fromInt 2) = IntInf.fromInt 1 then 1 else 0
        val () = if pad = 1 then BinIO.output1 (#outs w, 0w0) else ()
        val totalFileBytes = IntInf.+ (IntInf.fromInt (#headerBytesBeforeData w), IntInf.+ (dBytes, IntInf.fromInt pad))
        val riffPayload64 = IntInf.- (totalFileBytes, IntInf.fromInt 8)
        val promoteRf64 = #rf64 w orelse IntInf.> (riffPayload64, maxU32Inf) orelse IntInf.> (dBytes, maxU32Inf)
        val () =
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
              BinIO.setPosOut (#outs w, #startPos w);
              BinIO.output (#outs w, ByteBuf.toVector topBuf);
              BinIO.setPosOut (#outs w, #dataSizePos w);
              BinIO.output (#outs w, ByteBuf.toVector dSzBuf)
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
              BinIO.setPosOut (#outs w, #startPos w);
              BinIO.output (#outs w, ByteBuf.toVector topBuf);
              BinIO.setPosOut (#outs w, #dataSizePos w);
              BinIO.output (#outs w, ByteBuf.toVector dSzBuf)
            end
        val () = BinIO.closeOut (#outs w)
      in () end
end
