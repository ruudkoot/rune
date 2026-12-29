(* Constant-memory frame-by-frame streaming Native FLAC reader (with SEEKTABLE
   sample-accurate seeking) and streaming writer with in-place STREAMINFO + MD5
   backpatching (docs/plans/lib/flac.md, M6).

   Implements: FLAC_STREAM *)
structure FlacStream :> FLAC_STREAM =
struct
  structure M = FlacMeta
  structure F = FlacFrame

  fun fail (c, m) = raise Flac.FlacError {code = c, offset = NONE, message = m}

  (* ---- Streaming Reader ---- *)

  type reader = {
    path : string,
    limits : Flac.limits,
    header : Flac.header_info,
    metadata : Flac.metadata,
    src : ByteSource.source,
    fileSize : IntInf.int,
    audioOffset64 : IntInf.int,
    filePos : IntInf.int ref,
    buf : Word8Vector.vector ref,
    pos : int ref,
    eof : bool ref,
    closed : bool ref,
    curSample : IntInf.int ref,
    skipSamples : IntInf.int ref
  }

  fun readExact (src : ByteSource.source, filePos : IntInf.int ref, n : int) : Word8Vector.vector =
    if n <= 0 then Word8Vector.fromList []
    else
      let
        val v = ByteSource.readAt (src, !filePos, n)
        val () = filePos := IntInf.+ (!filePos, IntInf.fromInt (Word8Vector.length v))
      in v end

  fun openReader (lim : Flac.limits) (path : string) : reader =
    let
      val () =
        if #maxChannels lim < 0 orelse #maxSampleRate lim < 0 orelse #maxBlockSize lim < 0
           orelse #maxMetadataBytes lim < 0 orelse #maxMetadataBlocks lim < 0 then
          fail (Flac.LimitExceeded, "FLAC stream limits must be non-negative")
        else ()
      val strict = (#mode lim = Flac.Strict)
      val src = ByteSource.fromFile path
      val fileSize = ByteSource.size src
      val filePos = ref (IntInf.fromInt 0)
      fun bail (c, m) = (ByteSource.close src handle _ => (); fail (c, m))

      (* Optional ID3v2 skip in Lenient mode *)
      val () =
        if not strict then
          let val probe = ByteSource.readAt (src, IntInf.fromInt 0, 10)
          in
            if Word8Vector.length probe >= 10
               andalso Word8Vector.sub (probe, 0) = 0wx49
               andalso Word8Vector.sub (probe, 1) = 0wx44
               andalso Word8Vector.sub (probe, 2) = 0wx33 then
              let
                fun b i = Word8.toInt (Word8Vector.sub (probe, i))
                val syncsafe = b 6 < 128 andalso b 7 < 128 andalso b 8 < 128 andalso b 9 < 128
              in
                if syncsafe then
                  let
                    val sz = (b 6 * 2097152) + (b 7 * 16384) + (b 8 * 128) + b 9
                    val footer = if Word8.andb (Word8Vector.sub (probe, 5), 0wx10) <> 0w0 then 10 else 0
                  in filePos := IntInf.min (fileSize, IntInf.fromInt (10 + sz + footer)) end
                else ()
              end
            else ()
          end
        else ()

      val magic = readExact (src, filePos, 4)
      val () = if Word8Vector.length magic < 4 orelse Binary.fourcc (magic, 0) <> "fLaC" then bail (Flac.InvalidSignature, "FlacStream requires Native FLAC 'fLaC'") else ()
      val metaBytes = ref 0
      val vcRef = ref (NONE : Ogg.vorbis_comment option)
      val seekRev = ref ([] : Flac.seek_point list list)
      val picsRev = ref ([] : Flac.picture list)
      val cueRef = ref (NONE : Flac.cuesheet option)
      val appsRev = ref ([] : Flac.application_block list)
      val padRef = ref 0
      val rawRev = ref ([] : Flac.raw_block list)

      fun validateSi (si : M.stream_info) =
        if #channels si < 1 then bail (Flac.InvalidMetadata, "FLAC channels must be >= 1")
        else if #channels si > #maxChannels lim then bail (Flac.LimitExceeded, "FLAC channels exceeds maxChannels")
        else if #sampleRate si < 1 then bail (Flac.InvalidMetadata, "FLAC sampleRate must be >= 1")
        else if #sampleRate si > #maxSampleRate lim then bail (Flac.LimitExceeded, "FLAC sampleRate exceeds maxSampleRate")
        else if #bitsPerSample si < 4 orelse #bitsPerSample si > 32 then bail (Flac.UnsupportedFormat, "FLAC bitsPerSample outside 4..32")
        else if #minBlockSize si < 16 then bail (Flac.InvalidMetadata, "FLAC minBlockSize must be >= 16")
        else if #maxBlockSize si < #minBlockSize si then bail (Flac.InvalidMetadata, "FLAC maxBlockSize smaller than minBlockSize")
        else if #maxBlockSize si > #maxBlockSize lim then bail (Flac.LimitExceeded, "FLAC maxBlockSize exceeds limit")
        else if strict andalso #maxFrameSize si > 0 andalso #minFrameSize si > #maxFrameSize si then
          bail (Flac.InvalidMetadata, "FLAC minFrameSize exceeds maxFrameSize")
        else ()

      fun readBlocks (cnt, siOpt) =
        if cnt >= #maxMetadataBlocks lim then bail (Flac.LimitExceeded, "metadata block count exceeded")
        else
          let val h4 = readExact (src, filePos, 4)
          in
            if Word8Vector.length h4 < 4 then bail (Flac.TruncatedData, "truncated FLAC metadata header")
            else
              let
                val h0 = Word8.toInt (Word8Vector.sub (h4, 0))
                val isLast = h0 >= 128
                val bType = h0 mod 128
                val () = if bType = 127 then bail (Flac.InvalidMetadata, "forbidden metadata block type 127") else ()
                val () = if strict andalso cnt > 0 andalso bType = 0 then bail (Flac.InvalidMetadata, "duplicate STREAMINFO metadata block") else ()
                val len = Binary.getU24BE (h4, 1)
                val () =
                  if len > #maxMetadataBytes lim - !metaBytes then
                    bail (Flac.LimitExceeded, "metadata exceeds maxMetadataBytes")
                  else metaBytes := !metaBytes + len
                val payload = readExact (src, filePos, len)
                val () = if Word8Vector.length payload < len then bail (Flac.TruncatedData, "truncated metadata block") else ()
                val siOpt' =
                  if cnt = 0 then
                    if bType <> 0 then bail (Flac.InvalidMetadata, "first FLAC metadata block must be STREAMINFO")
                    else
                      case M.parseStreamInfo payload of
                        SOME si => (validateSi si; SOME si)
                      | NONE => bail (Flac.InvalidMetadata, "invalid STREAMINFO block")
                  else siOpt
                val () =
                  case bType of
                    0 => ()
                  | 1 => padRef := !padRef + len
                  | 2 => (case M.parseApplication payload of SOME a => appsRev := a :: !appsRev | NONE => ())
                  | 3 =>
                      (if strict andalso len mod 18 <> 0 then
                         bail (Flac.InvalidMetadata, "FLAC SEEKTABLE payload length not a multiple of 18")
                       else ();
                       seekRev := M.parseSeekTable payload :: !seekRev)
                  | 4 =>
                      vcRef := SOME (
                        Ogg.parseVorbisComment payload
                        handle Ogg.OggError {code = Ogg.TruncatedData, message, ...} => bail (Flac.TruncatedData, message)
                             | Ogg.OggError {code = Ogg.LimitExceeded, message, ...} => bail (Flac.LimitExceeded, message)
                             | Ogg.OggError {message, ...} => bail (Flac.InvalidMetadata, message))
                  | 5 => cueRef := M.parseCueSheet payload
                  | 6 => (case M.parsePicture payload of SOME p => picsRev := p :: !picsRev | NONE => ())
                  | _ => rawRev := {blockType = bType, data = payload} :: !rawRev
              in
                if isLast then
                  case siOpt' of
                    SOME si => si
                  | NONE => bail (Flac.InvalidMetadata, "missing STREAMINFO block")
                else readBlocks (cnt + 1, siOpt')
              end
          end

      val si = readBlocks (0, NONE)
      val meta : Flac.metadata = {
        vorbisComment = !vcRef,
        seekTable = List.concat (List.rev (!seekRev)),
        pictures = List.rev (!picsRev),
        cuesheet = !cueRef,
        applications = List.rev (!appsRev),
        paddingBytes = !padRef,
        rawBlocks = List.rev (!rawRev)
      }
      val lay = M.resolveChannelLayout (#channels si, #vorbisComment meta)
      val audioOff64 = !filePos
      val hi : Flac.header_info = {
        container = Flac.NativeFlac,
        streamInfo = si,
        channelLayout = lay,
        audioOffset = IntInf.toInt audioOff64
      }
    in {
      path = path, limits = lim, header = hi, metadata = meta,
      src = src, fileSize = fileSize, audioOffset64 = audioOff64,
      filePos = filePos, buf = ref (Word8Vector.fromList []), pos = ref 0,
      eof = ref false, closed = ref false, curSample = ref (IntInf.fromInt 0),
      skipSamples = ref (IntInf.fromInt 0)
    } end

  fun readerHeader (r : reader) = #header r
  fun readerMetadata (r : reader) = #metadata r
  fun currentSample (r : reader) = IntInf.+ (!(#curSample r), !(#skipSamples r))

  fun closeReader (r : reader) =
    if !(#closed r) then ()
    else (#closed r := true; ByteSource.close (#src r) handle _ => ())

  fun ensureBuffer (r : reader, minBytes : int) : unit =
    let
      val rem = Word8Vector.length (!(#buf r)) - !(#pos r)
    in
      if rem >= minBytes orelse !(#eof r) then ()
      else
        let
          val tail =
            if rem > 0 then Word8VectorSlice.vector (Word8VectorSlice.slice (!(#buf r), !(#pos r), SOME rem))
            else Word8Vector.fromList []
          val want = Int.max (65536, minBytes - rem)
          val chunk = ByteSource.readAt (#src r, !(#filePos r), want)
          val got = Word8Vector.length chunk
          val () = if got = 0 then #eof r := true else #filePos r := IntInf.+ (!(#filePos r), IntInf.fromInt got)
        in
          #buf r := Word8Vector.concat [tail, chunk];
          #pos r := 0
        end
    end

  fun frameToAudio (si : Flac.stream_info, lay : Audio.channel_layout, df : F.decoded_frame) : Audio.t =
    let
      val bps = #bitsPerSample si
      val ch = #channels si
      val (audioFmt, sBytes, shiftUp) =
        if bps <= 8 then (Audio.S8, 1, 8 - bps)
        else if bps <= 16 then (Audio.S16, 2, 16 - bps)
        else if bps <= 24 then (Audio.S24, 3, 24 - bps)
        else (Audio.S32, 4, 32 - bps)
      val bs = #blockSize (#header df)
      val bpf = ch * sBytes
      val out = Word8Array.array (bs * bpf, 0w0)
      val mul = IntInf.pow (IntInf.fromInt 2, shiftUp)
      val pow8 = IntInf.fromInt 256 val pow16 = IntInf.fromInt 65536
      val pow24 = IntInf.fromInt 16777216 val pow32 = IntInf.pow (IntInf.fromInt 2, 32)
      fun put (off, v) =
        case sBytes of
          1 => Word8Array.update (out, off, Word8.fromInt (IntInf.toInt (IntInf.mod (v, pow8))))
        | 2 => Binary.setU16LE (out, off, IntInf.toInt (IntInf.mod (v, pow16)))
        | 3 => Binary.setU24LE (out, off, IntInf.toInt (IntInf.mod (v, pow24)))
        | _ => Binary.setU32LE (out, off, Word32.fromLargeInt (IntInf.mod (v, pow32)))
      val samps = #samples df
      fun lpF i =
        if i >= bs then ()
        else
          let fun lpC c = if c >= ch then () else (put (i * bpf + c * sBytes, IntInf.* (Array.sub (Vector.sub (samps, c), i), mul)); lpC (c + 1))
          in lpC 0; lpF (i + 1) end
      val () = lpF 0
    in
      Audio.fromBytes {
        frames = bs, sampleRate = #sampleRate si, format = audioFmt,
        layout = lay, packing = Audio.Interleaved, bytes = Word8Array.vector out
      }
    end

  fun readFrame (r : reader) : Audio.t option =
    if !(#closed r) then NONE
    else
      let
        val si = #streamInfo (#header r)
        val lim = #limits r
        val maxEst =
          Int.max (65536,
            Int.max (#maxFrameSize si + 16,
              #maxBlockSize si * #channels si * ((#bitsPerSample si + 7) div 8) + 1024))
        val () = ensureBuffer (r, maxEst)
        val v = !(#buf r)
        val p = !(#pos r)
      in
        if p >= Word8Vector.length v then NONE
        else
          let
            val strict = (#mode lim = Flac.Strict)
            val flim : F.decode_limits = {
              maxBlockSize = #maxBlockSize lim,
              maxChannels = #maxChannels lim,
              maxSampleRate = #maxSampleRate lim,
              expectedChannels = #channels si,
              expectedBps = #bitsPerSample si,
              strict = strict
            }
            val df =
              F.decodeFrameWithLimits (flim, v, p, si)
              handle F.FrameLimit m => fail (Flac.LimitExceeded, m)
                   | F.FrameError m =>
                       if String.isSubstring "CRC" m then fail (Flac.BadCrc, m)
                       else if String.isSubstring "unexpected end" m then fail (Flac.TruncatedData, m)
                       else fail (Flac.InvalidFrame, m)
            val () = #pos r := #nextOffset df
            val bs = #blockSize (#header df)
            val bsInf = IntInf.fromInt bs
            val () = #curSample r := IntInf.+ (!(#curSample r), bsInf)
            val clip0 = frameToAudio (si, #channelLayout (#header r), df)
            val sk = !(#skipSamples r)
            val zero = IntInf.fromInt 0
          in
            if IntInf.<= (sk, zero) then SOME clip0
            else if IntInf.>= (sk, bsInf) then (#skipSamples r := IntInf.- (sk, bsInf); readFrame r)
            else
              let val ski = IntInf.toInt sk
              in #skipSamples r := zero; SOME (Audio.cropFrames (clip0, {start = ski, length = bs - ski})) end
          end
      end

  fun seekToSample (r : reader, target : IntInf.int) : unit =
    let
      val () = if !(#closed r) then fail (Flac.InvalidFrame, "FlacStream reader closed") else ()
      val zero = IntInf.fromInt 0
      val tgt = if IntInf.< (target, zero) then zero else target
      val seekPts = #seekTable (#metadata r)
      val baseOff = #audioOffset64 r
      val fSize = #fileSize r
      fun isValidPt (pt : Flac.seek_point) =
        IntInf.>= (#sampleNumber pt, zero)
        andalso IntInf.<= (#sampleNumber pt, tgt)
        andalso IntInf.>= (#streamOffset pt, zero)
        andalso IntInf.< (IntInf.+ (baseOff, #streamOffset pt), fSize)
      fun bestPt ([], best) = best
        | bestPt (pt :: rest, best) =
            if isValidPt pt then
              case best of
                NONE => bestPt (rest, SOME pt)
              | SOME b =>
                  if IntInf.> (#sampleNumber pt, #sampleNumber b) then bestPt (rest, SOME pt)
                  else bestPt (rest, best)
            else bestPt (rest, best)
      val chosen = bestPt (seekPts, NONE)
      val (byteOff, startSample) =
        case chosen of
          SOME pt => (IntInf.+ (baseOff, #streamOffset pt), #sampleNumber pt)
        | NONE => (baseOff, zero)
      val () = (
        #filePos r := byteOff;
        #buf r := Word8Vector.fromList [];
        #pos r := 0;
        #eof r := false;
        #curSample r := startSample;
        #skipSamples r := IntInf.- (tgt, startSample)
      )
    in () end

  fun foldFrames (lim : Flac.limits) (path : string) f init =
    let
      val r = openReader lim path
      fun lp acc =
        case readFrame r of
          NONE => acc
        | SOME a => lp (f (a, acc))
      val res = lp init handle ex => (closeReader r; raise ex)
      val () = closeReader r
    in res end

  (* ---- Streaming Writer with In-Place STREAMINFO + MD5 Backpatching ---- *)

  type writer = {
    sink : ByteSink.sink,
    closed : bool ref,
    sampleRate : int,
    format : Audio.sample_format,
    layout : Audio.channel_layout,
    channels : int,
    bitsPerSample : int,
    level : int,
    blockSize : int,
    frameIdx : IntInf.int ref,
    samplesWritten : IntInf.int ref,
    minFrameSize : int ref,
    maxFrameSize : int ref,
    md5 : Md5.context ref,
    pendingRev : Audio.t list ref,
    pendingCount : int ref
  }

  fun openWriter {path, sampleRate, format, layout, level, blockSize, metadata} : writer =
    let
      val ch = Audio.layoutChannelCount layout
      val () =
        if ch < 1 orelse ch > 8 then fail (Flac.UnsupportedFormat, "FLAC supports 1..8 channels")
        else if sampleRate < 1 orelse sampleRate > 655350 then fail (Flac.UnsupportedFormat, "FLAC sampleRate out of range")
        else ()
      val (effFmt, bps) =
        case format of
          Audio.U8 => (Audio.S8, 8) | Audio.S8 => (Audio.S8, 8)
        | Audio.S16 => (Audio.S16, 16) | Audio.S24 => (Audio.S24, 24)
        | Audio.S24In32 => (Audio.S24, 24) | Audio.S32 => (Audio.S32, 32)
        | Audio.F32 => (Audio.S24, 24) | Audio.F64 => (Audio.S24, 24)
      val cfg = F.levelConfig level
      val bs = case blockSize of SOME b => Int.max (16, Int.min (65535, b)) | NONE => #blockSize cfg

      (* Encode placeholder metadata blocks BEFORE opening output sink so bad metadata cannot leak an FD *)
      val emptyClip = Audio.silence {frames = 0, sampleRate = sampleRate, format = effFmt, layout = layout, packing = Audio.Interleaved}
      val hdrFull = Flac.encodeWith {
        container = Flac.NativeFlac, level = level, blockSize = SOME bs,
        bitsPerSample = SOME bps, emitSeekTable = false, verify = false, metadata = metadata
      } emptyClip
      val sink = ByteSink.toFile path
      val () =
        ByteSink.writeBytes (sink, hdrFull)
        handle e => (ByteSink.close sink handle _ => (); raise e)
    in {
      sink = sink, closed = ref false,
      sampleRate = sampleRate, format = effFmt, layout = layout,
      channels = ch, bitsPerSample = bps, level = level, blockSize = bs,
      frameIdx = ref (IntInf.fromInt 0), samplesWritten = ref (IntInf.fromInt 0),
      minFrameSize = ref 16777216, maxFrameSize = ref 0,
      md5 = ref Md5.empty, pendingRev = ref [], pendingCount = ref 0
    } end

  fun samplesWritten (w : writer) = !(#samplesWritten w)

  fun emitOneBlock (w : writer, blk : Audio.t) : unit =
    let
      val n = Audio.frameCount blk
    in
      if n <= 0 then ()
      else
        let
          val ch = #channels w
          val bps = #bitsPerSample w
          val sBytes = Audio.bytesPerSample (#format w)
          val bpf = ch * sBytes
          val raw = Audio.toCompactBytes blk
          val () = #md5 w := Md5.update (!(#md5 w), raw)
          fun rd off =
            case sBytes of
              1 => IntInf.fromInt (Binary.getI8 (raw, off))
            | 2 => IntInf.fromInt (Binary.getI16LE (raw, off))
            | 3 => IntInf.fromInt (Binary.getI24LE (raw, off))
            | _ => Int32.toLarge (Binary.getI32LE (raw, off))
          val planes = Vector.tabulate (ch, fn c => Array.tabulate (n, fn i => rd (i * bpf + c * sBytes)))
          val frameBytes = F.encodeFrame {
            frameIndex = !(#frameIdx w),
            sampleRate = #sampleRate w,
            bitsPerSample = bps,
            channels = ch,
            samples = planes,
            level = #level w
          }
          val fLen = Word8Vector.length frameBytes
          val () = (
            ByteSink.writeBytes (#sink w, frameBytes);
            #frameIdx w := IntInf.+ (!(#frameIdx w), IntInf.fromInt 1);
            #samplesWritten w := IntInf.+ (!(#samplesWritten w), IntInf.fromInt n);
            if fLen < !(#minFrameSize w) then #minFrameSize w := fLen else ();
            if fLen > !(#maxFrameSize w) then #maxFrameSize w := fLen else ()
          )
        in () end
    end

  fun writeFrames (w : writer, clip0 : Audio.t) : unit =
    let
      val () = if !(#closed w) then fail (Flac.InvalidFrame, "FlacStream writer already closed") else ()
      val () =
        if Audio.sampleRate clip0 <> #sampleRate w orelse Audio.channelCount clip0 <> #channels w then
          fail (Flac.UnsupportedFormat, "writeFrames sampleRate or channelCount mismatch")
        else ()
    in
      if Audio.frameCount clip0 = 0 then ()
      else
        let
          val norm =
            if Audio.sampleFormat clip0 = #format w andalso Audio.packing clip0 = Audio.Interleaved then clip0
            else AudioConvert.convertWith {
              format = #format w, packing = Audio.Interleaved,
              dither = AudioConvert.RoundNearest, scale = AudioConvert.AsymmetricFullScale, seed = NONE
            } clip0
          val bs = #blockSize w
          val () = #pendingRev w := norm :: !(#pendingRev w)
          val () = #pendingCount w := !(#pendingCount w) + Audio.frameCount norm
        in
          if !(#pendingCount w) < bs then ()
          else
            let
              val combined = Audio.concat (List.rev (!(#pendingRev w)))
              val tot = Audio.frameCount combined
              fun lp off =
                if tot - off >= bs then
                  (emitOneBlock (w, Audio.cropFrames (combined, {start = off, length = bs})); lp (off + bs))
                else if off < tot then
                  let val rem = Audio.cropFrames (combined, {start = off, length = tot - off})
                  in #pendingRev w := [rem]; #pendingCount w := Audio.frameCount rem end
                else (#pendingRev w := []; #pendingCount w := 0)
            in lp 0 end
        end
    end

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      let
        val () = #closed w := true
        fun finish () =
          let
            val () =
              if !(#pendingCount w) > 0 then
                let val rem = Audio.concat (List.rev (!(#pendingRev w)))
                in #pendingRev w := []; #pendingCount w := 0; emitOneBlock (w, rem) end
              else ()
            val tot = !(#samplesWritten w)
            val minF = if tot = IntInf.fromInt 0 orelse !(#minFrameSize w) > 16777215 then 0 else !(#minFrameSize w)
            val maxF = if tot = IntInf.fromInt 0 orelse !(#maxFrameSize w) > 16777215 then 0 else !(#maxFrameSize w)
            val si : M.stream_info = {
              minBlockSize = #blockSize w, maxBlockSize = #blockSize w,
              minFrameSize = minF, maxFrameSize = maxF,
              sampleRate = #sampleRate w, channels = #channels w, bitsPerSample = #bitsPerSample w,
              totalSamples = tot, md5 = Md5.finish (!(#md5 w))
            }
            val siPayload = M.encodeStreamInfo si
            val hdr4 = Word8Vector.fromList [0wx00, 0wx00, 0wx00, 0wx22]
          in
            ByteSink.patchAt (#sink w, IntInf.fromInt 4, Word8VectorSlice.full (Word8Vector.concat [hdr4, siPayload]))
          end
        val () = finish () handle ex => (ByteSink.close (#sink w) handle _ => (); raise ex)
        val () = ByteSink.close (#sink w)
      in () end
end
