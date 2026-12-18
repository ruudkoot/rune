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
    ins : BinIO.instream ref,
    buf : Word8Vector.vector ref,
    pos : int ref,
    eof : bool ref,
    closed : bool ref,
    curSample : IntInf.int ref,
    skipSamples : int ref
  }

  fun readExact (ins, n) =
    let
      fun lp (rem, acc) =
        if rem <= 0 then Word8Vector.concat (List.rev acc)
        else
          let val c = BinIO.inputN (ins, rem)
              val g = Word8Vector.length c
          in if g = 0 then Word8Vector.concat (List.rev acc) else lp (rem - g, c :: acc) end
    in lp (n, []) end

  fun skipExact (ins, n) =
    let
      fun lp rem =
        if rem <= 0 then ()
        else
          let val k = Int.min (65536, rem)
              val c = BinIO.inputN (ins, k)
          in if Word8Vector.length c = 0 then () else lp (rem - Word8Vector.length c) end
    in lp n end

  fun openReader (lim : Flac.limits) (path : string) : reader =
    let
      val ins = BinIO.openIn path
      fun bail (c, m) = (BinIO.closeIn ins handle _ => (); fail (c, m))
      val magic = readExact (ins, 4)
      val () = if Word8Vector.length magic < 4 orelse Binary.fourcc (magic, 0) <> "fLaC" then bail (Flac.InvalidSignature, "FlacStream requires Native FLAC 'fLaC'") else ()
      val hdrBuf = ByteBuf.new 512
      val () = ByteBuf.pushBytes (hdrBuf, magic)
      val metaBytes = ref 0
      fun readBlocks cnt =
        if cnt >= #maxMetadataBlocks lim then bail (Flac.LimitExceeded, "metadata block count exceeded")
        else
          let val h4 = readExact (ins, 4)
          in
            if Word8Vector.length h4 < 4 then bail (Flac.TruncatedData, "truncated FLAC metadata header")
            else
              let
                val h0 = Word8.toInt (Word8Vector.sub (h4, 0))
                val isLast = h0 >= 128
                val len = Binary.getU24BE (h4, 1)
                val () = metaBytes := !metaBytes + len
                val () = if !metaBytes > #maxMetadataBytes lim then bail (Flac.LimitExceeded, "metadata exceeds maxMetadataBytes") else ()
                val payload = readExact (ins, len)
                val () = if Word8Vector.length payload < len then bail (Flac.TruncatedData, "truncated metadata block") else ()
                val () = (ByteBuf.pushBytes (hdrBuf, h4); ByteBuf.pushBytes (hdrBuf, payload))
              in if isLast then () else readBlocks (cnt + 1) end
          end
      val () = readBlocks 0
      val hdrOnly = ByteBuf.toVector hdrBuf
      val doc0 = Flac.decodeDocumentWithLimits {
        mode = #mode lim, verifyMd5 = false, maxChannels = #maxChannels lim,
        maxSampleRate = #maxSampleRate lim, maxBlockSize = #maxBlockSize lim,
        maxTotalSamples = #maxTotalSamples lim, maxDataBytes = #maxDataBytes lim,
        maxMetadataBytes = #maxMetadataBytes lim, maxMetadataBlocks = #maxMetadataBlocks lim
      } hdrOnly
      handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
    in {
      path = path, limits = lim, header = #header doc0, metadata = #metadata doc0,
      ins = ref ins, buf = ref (Word8Vector.fromList []), pos = ref 0,
      eof = ref false, closed = ref false, curSample = ref (IntInf.fromInt 0),
      skipSamples = ref 0
    } end

  fun readerHeader (r : reader) = #header r
  fun readerMetadata (r : reader) = #metadata r
  fun currentSample (r : reader) = !(#curSample r)

  fun closeReader (r : reader) =
    if !(#closed r) then ()
    else (#closed r := true; BinIO.closeIn (!(#ins r)) handle _ => ())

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
          val chunk = BinIO.inputN (!(#ins r), want)
          val () = if Word8Vector.length chunk = 0 then #eof r := true else ()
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
        val maxEst = Int.max (65536, #maxBlockSize si * #channels si * ((#bitsPerSample si + 7) div 8) + 1024)
        val () = ensureBuffer (r, maxEst)
        val v = !(#buf r)
        val p = !(#pos r)
      in
        if p >= Word8Vector.length v then NONE
        else
          let
            val strict = (#mode (#limits r) = Flac.Strict)
            val df =
              F.decodeFrame (v, p, si, strict)
              handle F.FrameError m =>
                if String.isSubstring "CRC" m then fail (Flac.BadCrc, m) else fail (Flac.InvalidFrame, m)
            val () = #pos r := #nextOffset df
            val bs = #blockSize (#header df)
            val () = #curSample r := IntInf.+ (!(#curSample r), IntInf.fromInt bs)
            val clip0 = frameToAudio (si, #channelLayout (#header r), df)
            val sk = !(#skipSamples r)
          in
            if sk <= 0 then SOME clip0
            else if sk >= bs then (#skipSamples r := sk - bs; readFrame r)
            else (#skipSamples r := 0; SOME (Audio.cropFrames (clip0, {start = sk, length = bs - sk})))
          end
      end

  fun seekToSample (r : reader, target : IntInf.int) : unit =
    let
      val () = if !(#closed r) then fail (Flac.InvalidFrame, "FlacStream reader closed") else ()
      val tgt = if IntInf.< (target, IntInf.fromInt 0) then IntInf.fromInt 0 else target
      val seekPts = #seekTable (#metadata r)
      fun bestPt ([], best) = best
        | bestPt (pt :: rest, best) =
            if IntInf.<= (#sampleNumber pt, tgt) then bestPt (rest, SOME pt)
            else best
      val chosen = bestPt (seekPts, NONE)
      val (byteOff, startSample) =
        case chosen of
          SOME pt => (IntInf.+ (IntInf.fromInt (#audioOffset (#header r)), #streamOffset pt), #sampleNumber pt)
        | NONE => (IntInf.fromInt (#audioOffset (#header r)), IntInf.fromInt 0)
      val () = BinIO.closeIn (!(#ins r)) handle _ => ()
      val newIns = BinIO.openIn (#path r)
      val () = skipExact (newIns, IntInf.toInt byteOff)
      val () = (
        #ins r := newIns;
        #buf r := Word8Vector.fromList [];
        #pos r := 0;
        #eof r := false;
        #curSample r := startSample;
        #skipSamples r := IntInf.toInt (IntInf.- (tgt, startSample))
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
    outs : BinIO.outstream,
    closed : bool ref,
    siPos : BinIO.StreamIO.out_pos,
    sampleRate : int,
    format : Audio.sample_format,
    layout : Audio.channel_layout,
    channels : int,
    bitsPerSample : int,
    level : int,
    blockSize : int,
    frameIdx : int ref,
    samplesWritten : IntInf.int ref,
    minFrameSize : int ref,
    maxFrameSize : int ref,
    md5 : Md5.context ref,
    pending : Audio.t option ref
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

      val outs = BinIO.openOut path
      val () = BinIO.output (outs, Byte.stringToBytes "fLaC")
      val siPos = BinIO.getPosOut outs

      (* Encode placeholder metadata blocks by reusing Flac.encodeWith on 0-frame clip *)
      val emptyClip = Audio.silence {frames = 0, sampleRate = sampleRate, format = effFmt, layout = layout, packing = Audio.Interleaved}
      val hdrFull = Flac.encodeWith {
        container = Flac.NativeFlac, level = level, blockSize = SOME bs,
        bitsPerSample = SOME bps, emitSeekTable = false, verify = false, metadata = metadata
      } emptyClip
      val () = BinIO.output (outs, Word8VectorSlice.vector (Word8VectorSlice.slice (hdrFull, 4, NONE)))
    in {
      outs = outs, closed = ref false, siPos = siPos,
      sampleRate = sampleRate, format = effFmt, layout = layout,
      channels = ch, bitsPerSample = bps, level = level, blockSize = bs,
      frameIdx = ref 0, samplesWritten = ref (IntInf.fromInt 0),
      minFrameSize = ref 16777215, maxFrameSize = ref 0,
      md5 = ref Md5.empty, pending = ref NONE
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
          val () = #md5 w := Md5.updateBytes (!(#md5 w), raw)
          fun rd off =
            case sBytes of
              1 => IntInf.fromInt (Binary.getI8 (raw, off))
            | 2 => IntInf.fromInt (Binary.getI16LE (raw, off))
            | 3 => IntInf.fromInt (Binary.getI24LE (raw, off))
            | _ => Int32.toLarge (Binary.getI32LE (raw, off))
          val planes = Vector.tabulate (ch, fn c => Array.tabulate (n, fn i => rd (i * bpf + c * sBytes)))
          val frameBytes = F.encodeFrame {
            frameIndex = IntInf.fromInt (!(#frameIdx w)),
            sampleRate = #sampleRate w,
            bitsPerSample = bps,
            channels = ch,
            samples = planes,
            level = #level w
          }
          val fLen = Word8Vector.length frameBytes
          val () = (
            BinIO.output (#outs w, frameBytes);
            #frameIdx w := !(#frameIdx w) + 1;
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
      val norm =
        if Audio.sampleFormat clip0 = #format w andalso Audio.packing clip0 = Audio.Interleaved then clip0
        else AudioConvert.convertWith {
          format = #format w, packing = Audio.Interleaved,
          dither = AudioConvert.RoundNearest, scale = AudioConvert.AsymmetricFullScale, seed = NONE
        } clip0
      val combined =
        case !(#pending w) of
          NONE => norm
        | SOME prev => Audio.concat [prev, norm]
      val bs = #blockSize w
      val tot = Audio.frameCount combined
      fun lp off =
        if tot - off >= bs then
          (emitOneBlock (w, Audio.cropFrames (combined, {start = off, length = bs})); lp (off + bs))
        else if off < tot then
          #pending w := SOME (Audio.cropFrames (combined, {start = off, length = tot - off}))
        else #pending w := NONE
    in lp 0 end

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      let
        val () = (case !(#pending w) of SOME rem => emitOneBlock (w, rem) | NONE => (); #pending w := NONE)
        val () = #closed w := true
        val tot = !(#samplesWritten w)
        val minF = if tot = IntInf.fromInt 0 then 0 else !(#minFrameSize w)
        val maxF = if tot = IntInf.fromInt 0 then 0 else !(#maxFrameSize w)
        val si : M.stream_info = {
          minBlockSize = #blockSize w, maxBlockSize = #blockSize w,
          minFrameSize = minF, maxFrameSize = maxF,
          sampleRate = #sampleRate w, channels = #channels w, bitsPerSample = #bitsPerSample w,
          totalSamples = tot, md5 = Md5.finishBytes (!(#md5 w))
        }
        val siPayload = M.encodeStreamInfo si
        (* Note: STREAMINFO block header is 4 bytes; write payload at siPos + 4 by reading/preserving isLast bit?
           We always wrote at least VORBIS_COMMENT after STREAMINFO so isLast = false (0x00, 0x00, 0x00, 0x22)! *)
        val hdr4 = Word8Vector.fromList [0wx00, 0wx00, 0wx00, 0wx22]
        val () = BinIO.setPosOut (#outs w, #siPos w)
        val () = BinIO.output (#outs w, Word8Vector.concat [hdr4, siPayload])
        val () = BinIO.closeOut (#outs w)
      in () end
end
