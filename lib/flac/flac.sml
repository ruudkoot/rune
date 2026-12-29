(* IETF RFC 9639 Native FLAC & Ogg FLAC codec (docs/plans/lib/flac.md, M2-M5).

   Implements: FLAC *)
structure Flac :> FLAC =
struct
  structure M = FlacMeta
  structure F = FlacFrame

  datatype container = NativeFlac | OggFlac
  datatype parse_mode = Strict | Lenient

  type stream_info = M.stream_info
  type seek_point = M.seek_point
  type application_block = M.application_block
  type cuesheet_index = M.cuesheet_index
  type cuesheet_track = M.cuesheet_track
  type cuesheet = M.cuesheet
  type picture = M.picture
  type raw_block = M.raw_block

  type metadata = {
    vorbisComment : Ogg.vorbis_comment option,
    seekTable : seek_point list,
    pictures : picture list,
    cuesheet : cuesheet option,
    applications : application_block list,
    paddingBytes : int,
    rawBlocks : raw_block list
  }

  type header_info = {
    container : container,
    streamInfo : stream_info,
    channelLayout : Audio.channel_layout,
    audioOffset : int
  }

  type document = {
    header : header_info,
    audio : Audio.t,
    metadata : metadata
  }

  type limits = {
    mode : parse_mode,
    verifyMd5 : bool,
    maxChannels : int,
    maxSampleRate : int,
    maxBlockSize : int,
    maxTotalSamples : int,
    maxDataBytes : int,
    maxMetadataBytes : int,
    maxMetadataBlocks : int
  }

  type encode_options = {
    container : container,
    level : int,
    blockSize : int option,
    bitsPerSample : int option,
    emitSeekTable : bool,
    verify : bool,
    metadata : metadata
  }

  datatype error_code =
      InvalidSignature
    | InvalidMetadata
    | InvalidFrame
    | BadCrc
    | BadMd5
    | UnsupportedFormat
    | TruncatedData
    | LimitExceeded

  exception FlacError of {code : error_code, offset : int option, message : string}

  fun fail (c, off, m) = raise FlacError {code = c, offset = off, message = m}

  val defaultLimits : limits = {
    mode = Lenient,
    verifyMd5 = true,
    maxChannels = 8,
    maxSampleRate = 655350,
    maxBlockSize = 65535,
    maxTotalSamples = 134217728,
    maxDataBytes = 268435456,
    maxMetadataBytes = 16777216,
    maxMetadataBlocks = 1024
  }

  val strictLimits : limits = {
    mode = Strict,
    verifyMd5 = true,
    maxChannels = 8,
    maxSampleRate = 655350,
    maxBlockSize = 65535,
    maxTotalSamples = 134217728,
    maxDataBytes = 268435456,
    maxMetadataBytes = 16777216,
    maxMetadataBlocks = 1024
  }

  val defaultMetadata : metadata = {
    vorbisComment = NONE, seekTable = [], pictures = [], cuesheet = NONE,
    applications = [], paddingBytes = 0, rawBlocks = []
  }

  val defaultEncodeOptions : encode_options = {
    container = NativeFlac,
    level = 5,
    blockSize = NONE,
    bitsPerSample = NONE,
    emitSeekTable = false,
    verify = false,
    metadata = defaultMetadata
  }

  fun subVec (v, s, len) =
    if len <= 0 then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun isAllZeroMd5 (md5 : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length md5
      fun lp i = if i >= n then true else if Word8Vector.sub (md5, i) <> 0w0 then false else lp (i + 1)
    in n <> 16 orelse lp 0 end

  fun audioFormatForBps (bps : int) : Audio.sample_format * int * int =
    (* Returns (audio_format, bytesPerSample, leftShiftToContainer) *)
    if bps <= 8 then (Audio.S8, 1, 8 - bps)
    else if bps <= 16 then (Audio.S16, 2, 16 - bps)
    else if bps <= 24 then (Audio.S24, 3, 24 - bps)
    else (Audio.S32, 4, 32 - bps)

  fun validateLimits (lim : limits) : unit =
    if #maxChannels lim < 0 orelse #maxSampleRate lim < 0 orelse #maxBlockSize lim < 0
       orelse #maxTotalSamples lim < 0 orelse #maxDataBytes lim < 0
       orelse #maxMetadataBytes lim < 0 orelse #maxMetadataBlocks lim < 0 then
      fail (LimitExceeded, NONE, "FLAC limits must be non-negative")
    else ()

  fun wrapOgg f =
    f ()
    handle Ogg.OggError {code = Ogg.BadCrc, offset, message} => fail (BadCrc, offset, message)
         | Ogg.OggError {code = Ogg.TruncatedData, offset, message} => fail (TruncatedData, offset, message)
         | Ogg.OggError {code = Ogg.LimitExceeded, offset, message} => fail (LimitExceeded, offset, message)
         | Ogg.OggError {offset, message, ...} => fail (InvalidMetadata, offset, message)

  (* ---- Metadata Block List Decoding ---- *)

  fun collectMetadata (strict : bool, blocks : (int * Word8Vector.vector) list) : metadata =
    let
      val vcRef = ref (NONE : Ogg.vorbis_comment option)
      val seekRev = ref ([] : seek_point list list)
      val picsRev = ref ([] : picture list)
      val cueRef = ref (NONE : cuesheet option)
      val appsRev = ref ([] : application_block list)
      val padRef = ref 0
      val rawRev = ref ([] : raw_block list)
      val () = List.app (fn (bType, payload) =>
        case bType of
          0 => ()
        | 1 => padRef := !padRef + Word8Vector.length payload
        | 2 => (case M.parseApplication payload of SOME a => appsRev := a :: !appsRev | NONE => ())
        | 3 =>
            (if strict andalso Word8Vector.length payload mod 18 <> 0 then
               fail (InvalidMetadata, NONE, "FLAC SEEKTABLE payload length not a multiple of 18")
             else ();
             seekRev := M.parseSeekTable payload :: !seekRev)
        | 4 => vcRef := SOME (wrapOgg (fn () => Ogg.parseVorbisComment payload))
        | 5 => cueRef := M.parseCueSheet payload
        | 6 => (case M.parsePicture payload of SOME p => picsRev := p :: !picsRev | NONE => ())
        | _ => rawRev := {blockType = bType, data = payload} :: !rawRev) blocks
    in {
      vorbisComment = !vcRef,
      seekTable = List.concat (List.rev (!seekRev)),
      pictures = List.rev (!picsRev),
      cuesheet = !cueRef,
      applications = List.rev (!appsRev),
      paddingBytes = !padRef,
      rawBlocks = List.rev (!rawRev)
    } end

  fun skipId3v2IfLenient (lim : limits, v : Word8Vector.vector) : int =
    let val n = Word8Vector.length v
    in
      if #mode lim = Lenient andalso n >= 10
         andalso Binary.fourcc (v, 0) <> "fLaC"
         andalso Byte.bytesToString (subVec (v, 0, 3)) = "ID3" then
        let
          fun b i = Word8.toInt (Word8Vector.sub (v, i))
          val syncsafe = b 6 < 128 andalso b 7 < 128 andalso b 8 < 128 andalso b 9 < 128
        in
          if not syncsafe then 0
          else
            let
              val sz = (b 6 * 2097152) + (b 7 * 16384) + (b 8 * 128) + b 9
              val hasFooter = Word8.andb (Word8Vector.sub (v, 5), 0wx10) <> 0w0
              val total = 10 + sz + (if hasFooter then 10 else 0)
            in Int.min (n, total) end
        end
      else 0
    end

  fun validateStreamInfo (lim : limits, si : stream_info) : unit =
    if #channels si < 1 then
      fail (InvalidMetadata, NONE, "FLAC channels must be >= 1")
    else if #channels si > #maxChannels lim then
      fail (LimitExceeded, NONE, "FLAC channels exceeds maxChannels")
    else if #sampleRate si < 1 then
      fail (InvalidMetadata, NONE, "FLAC sampleRate must be >= 1")
    else if #sampleRate si > #maxSampleRate lim then
      fail (LimitExceeded, NONE, "FLAC sampleRate exceeds maxSampleRate")
    else if #bitsPerSample si < 4 orelse #bitsPerSample si > 32 then
      fail (UnsupportedFormat, NONE, "FLAC bitsPerSample outside 4..32")
    else if #minBlockSize si < 16 then
      fail (InvalidMetadata, NONE, "FLAC minBlockSize must be >= 16")
    else if #maxBlockSize si < #minBlockSize si then
      fail (InvalidMetadata, NONE, "FLAC maxBlockSize smaller than minBlockSize")
    else if #maxBlockSize si > #maxBlockSize lim then
      fail (LimitExceeded, NONE, "FLAC maxBlockSize exceeds maxBlockSize limit")
    else if #mode lim = Strict andalso #maxFrameSize si > 0 andalso #minFrameSize si > #maxFrameSize si then
      fail (InvalidMetadata, NONE, "FLAC minFrameSize exceeds maxFrameSize")
    else if IntInf.> (#totalSamples si, IntInf.fromInt (#maxTotalSamples lim)) then
      fail (LimitExceeded, NONE, "FLAC totalSamples exceeds maxTotalSamples")
    else
      let
        val (_, sBytes, _) = audioFormatForBps (#bitsPerSample si)
        val bpf = #channels si * sBytes
      in
        if IntInf.> (IntInf.* (#totalSamples si, IntInf.fromInt bpf), IntInf.fromInt (#maxDataBytes lim)) then
          fail (LimitExceeded, NONE, "FLAC totalSamples bytes exceed maxDataBytes")
        else ()
      end

  fun parseNativeHeader (lim : limits, v : Word8Vector.vector) : header_info * metadata =
    let
      val () = validateLimits lim
      val strict = (#mode lim = Strict)
      val n = Word8Vector.length v
      val start = skipId3v2IfLenient (lim, v)
      val () =
        if start + 4 > n orelse Binary.fourcc (v, start) <> "fLaC" then
          fail (InvalidSignature, SOME start, "missing 'fLaC' stream marker")
        else ()
      val metaBytes = ref 0
      fun lp (off, cnt, siOpt, acc) =
        if cnt >= #maxMetadataBlocks lim then fail (LimitExceeded, SOME off, "metadata block count exceeded")
        else if off + 4 > n then fail (TruncatedData, SOME off, "truncated FLAC metadata block header")
        else
          let
            val h0 = Word8.toInt (Word8Vector.sub (v, off))
            val isLast = h0 >= 128
            val bType = h0 mod 128
            val () = if bType = 127 then fail (InvalidMetadata, SOME off, "forbidden metadata block type 127") else ()
            val () = if strict andalso cnt > 0 andalso bType = 0 then fail (InvalidMetadata, SOME off, "duplicate STREAMINFO metadata block") else ()
            val len = Binary.getU24BE (v, off + 1)
            val () =
              if len > #maxMetadataBytes lim - !metaBytes then
                fail (LimitExceeded, SOME off, "FLAC metadata exceeds maxMetadataBytes")
              else metaBytes := !metaBytes + len
            val () = if len > n - off - 4 then fail (TruncatedData, SOME off, "truncated FLAC metadata block payload") else ()
            val payload = subVec (v, off + 4, len)
            val siOpt' =
              if cnt = 0 then
                if bType <> 0 then fail (InvalidMetadata, SOME off, "first FLAC metadata block must be STREAMINFO")
                else case M.parseStreamInfo payload of
                  SOME si => (validateStreamInfo (lim, si); SOME si)
                | NONE => fail (InvalidMetadata, SOME off, "invalid STREAMINFO block")
              else siOpt
            val acc' = if bType = 0 then acc else (bType, payload) :: acc
            val nextOff = off + 4 + len
          in
            if isLast then
              case siOpt' of
                SOME si =>
                  let
                    val meta = collectMetadata (strict, List.rev acc')
                    val lay = M.resolveChannelLayout (#channels si, #vorbisComment meta)
                  in ({container = NativeFlac, streamInfo = si, channelLayout = lay, audioOffset = nextOff}, meta) end
              | NONE => fail (InvalidMetadata, SOME off, "missing STREAMINFO block")
            else lp (nextOff, cnt + 1, siOpt', acc')
          end
    in lp (start + 4, 0, NONE, []) end

  fun parseOggHeaderAndPackets (lim : limits, v : Word8Vector.vector) : header_info * metadata * Word8Vector.vector list =
    let
      val () = validateLimits lim
      val strict = (#mode lim = Strict)
      val oggLim : Ogg.limits = {
        verifyCrc = strict,
        maxPages = 1048576,
        maxPacketBytes = Int.max (#maxDataBytes lim, #maxMetadataBytes lim)
      }
      val pkts =
        Ogg.decodePackets oggLim v
        handle Ogg.OggError {code = Ogg.BadCrc, offset, message} => fail (BadCrc, offset, message)
             | Ogg.OggError {code = Ogg.LimitExceeded, offset, message} => fail (LimitExceeded, offset, message)
             | Ogg.OggError {offset, message, ...} => fail (InvalidSignature, offset, message)
    in
      case pkts of
        [] => fail (InvalidSignature, SOME 0, "empty Ogg stream")
      | p0 :: rest =>
          let
            val d0 = #data p0
            val () =
              if Word8Vector.length d0 < 51
                 orelse Word8Vector.sub (d0, 0) <> 0wx7F
                 orelse Binary.fourcc (d0, 1) <> "FLAC"
                 orelse Word8Vector.sub (d0, 5) <> 0wx01
                 orelse Binary.fourcc (d0, 9) <> "fLaC" then
                fail (InvalidSignature, SOME 0, "invalid RFC 9639 Ogg FLAC mapping header")
              else ()
            val numHdr = Binary.getU16BE (d0, 7)
            val siHdr0 = Word8.toInt (Word8Vector.sub (d0, 13))
            val siIsLast = siHdr0 >= 128
            val siLen = Binary.getU24BE (d0, 14)
            val () = if (siHdr0 mod 128) <> 0 orelse siLen <> 34 then fail (InvalidMetadata, SOME 13, "invalid Ogg FLAC STREAMINFO") else ()
            val () = if 34 > #maxMetadataBytes lim then fail (LimitExceeded, SOME 13, "Ogg FLAC STREAMINFO exceeds maxMetadataBytes") else ()
            val () = if #maxMetadataBlocks lim < 1 then fail (LimitExceeded, SOME 13, "Ogg FLAC metadata block count exceeded") else ()
            val si =
              case M.parseStreamInfo (subVec (d0, 17, 34)) of
                SOME s => (validateStreamInfo (lim, s); s)
              | NONE => fail (InvalidMetadata, SOME 17, "malformed Ogg FLAC STREAMINFO")

            val metaBytes = ref 34
            fun splitMeta (ps, seenLast, rem, cnt, acc) =
              if seenLast orelse (numHdr > 0 andalso rem <= 0) then (List.rev acc, ps)
              else
                case ps of
                  [] => (List.rev acc, [])
                | p :: more =>
                    let val d = #data p
                    in
                      if Word8Vector.length d >= 4 then
                        let
                          val h0 = Word8.toInt (Word8Vector.sub (d, 0))
                          val bType = h0 mod 128
                          val len = Binary.getU24BE (d, 1)
                        in
                          if bType = 127 then
                            if numHdr > 0 then fail (InvalidMetadata, NONE, "forbidden metadata block type 127 in Ogg FLAC")
                            else (List.rev acc, ps)
                          else if len <= Word8Vector.length d - 4 then
                            let
                              val () =
                                if cnt >= #maxMetadataBlocks lim then
                                  fail (LimitExceeded, NONE, "Ogg FLAC metadata block count exceeded")
                                else if strict andalso bType = 0 then
                                  fail (InvalidMetadata, NONE, "duplicate STREAMINFO metadata block in Ogg FLAC")
                                else if len > #maxMetadataBytes lim - !metaBytes then
                                  fail (LimitExceeded, NONE, "Ogg FLAC metadata exceeds maxMetadataBytes")
                                else metaBytes := !metaBytes + len
                            in splitMeta (more, h0 >= 128, rem - 1, cnt + 1, (bType, subVec (d, 4, len)) :: acc) end
                          else if numHdr > 0 andalso strict then
                            fail (TruncatedData, NONE, "truncated Ogg FLAC metadata packet")
                          else (List.rev acc, ps)
                        end
                      else (List.rev acc, ps)
                    end
            val (metaBlocks, framePkts) = splitMeta (rest, siIsLast, numHdr, 1, [])
            val meta = collectMetadata (strict, metaBlocks)
            val lay = M.resolveChannelLayout (#channels si, #vorbisComment meta)
            val hi : header_info = {container = OggFlac, streamInfo = si, channelLayout = lay, audioOffset = 0}
          in (hi, meta, List.map #data framePkts) end
    end

  fun inspectHeader (v : Word8Vector.vector) : header_info =
    if Ogg.isOgg v then #1 (parseOggHeaderAndPackets (defaultLimits, v))
    else #1 (parseNativeHeader (defaultLimits, v))

  (* ---- PCM Packing & RFC 9639 MD5 Hashing ---- *)

  val pow32Inf = IntInf.pow (IntInf.fromInt 2, 32)
  val pow24Inf = IntInf.fromInt 16777216
  val pow16Inf = IntInf.fromInt 65536
  val pow8Inf  = IntInf.fromInt 256

  fun packSignedLE (arr : Word8Array.array, off : int, sBytes : int, v : IntInf.int) : unit =
    case sBytes of
      1 =>
        let val u = IntInf.toInt (IntInf.mod (v, pow8Inf))
        in Word8Array.update (arr, off, Word8.fromInt u) end
    | 2 =>
        let val u = IntInf.toInt (IntInf.mod (v, pow16Inf))
        in Binary.setU16LE (arr, off, u) end
    | 3 =>
        let val u = IntInf.toInt (IntInf.mod (v, pow24Inf))
        in Binary.setU24LE (arr, off, u) end
    | _ =>
        let val u = IntInf.mod (v, pow32Inf)
        in Binary.setU32LE (arr, off, Word32.fromLargeInt u) end

  fun packFramesToAudioAndMd5 (maxDataBytes : int, si : stream_info, lay : Audio.channel_layout, frames : F.decoded_frame list, verifyMd5 : bool, strict : bool) : Audio.t =
    let
      val bps = #bitsPerSample si
      val ch = #channels si
      val (audioFmt, sBytes, shiftUp) = audioFormatForBps bps
      val totalFr = List.foldl (fn (fr, a) => a + #blockSize (#header fr)) 0 frames
      val bpf = ch * sBytes
      val () =
        if bpf > 0 andalso (IntInf.> (IntInf.* (IntInf.fromInt totalFr, IntInf.fromInt bpf), IntInf.fromInt maxDataBytes)
                            orelse totalFr > Word8Array.maxLen div bpf) then
          fail (LimitExceeded, NONE, "decoded PCM bytes exceeded maxDataBytes")
        else ()
      val out =
        Word8Array.array (totalFr * bpf, 0w0)
        handle Size => fail (LimitExceeded, NONE, "decoded PCM buffer exceeds memory limit")
      val md5Ctx = ref Md5.empty
      val shiftMul = IntInf.pow (IntInf.fromInt 2, shiftUp)

      fun writeFrame (fr : F.decoded_frame, dstStartFr : int) =
        let
          val bs = #blockSize (#header fr)
          val samps = #samples fr
          val md5Buf = if verifyMd5 andalso shiftUp > 0 then SOME (Word8Array.array (bs * bpf, 0w0)) else NONE
          fun lpF i =
            if i >= bs then ()
            else
              let
                val outFrOff = (dstStartFr + i) * bpf
                fun lpC c =
                  if c >= ch then ()
                  else
                    let
                      val sv = Array.sub (Vector.sub (samps, c), i)
                      val audioV = if shiftUp = 0 then sv else IntInf.* (sv, shiftMul)
                      val () = packSignedLE (out, outFrOff + c * sBytes, sBytes, audioV)
                      val () =
                        case md5Buf of
                          SOME ma => packSignedLE (ma, i * bpf + c * sBytes, sBytes, sv)
                        | NONE => ()
                    in lpC (c + 1) end
              in lpC 0; lpF (i + 1) end
          val () = lpF 0
          val () =
            if verifyMd5 then
              case md5Buf of
                SOME ma => md5Ctx := Md5.update (!md5Ctx, Word8Array.vector ma)
              | NONE => md5Ctx := Md5.update (!md5Ctx, Word8ArraySlice.vector (Word8ArraySlice.slice (out, dstStartFr * bpf, SOME (bs * bpf))))
            else ()
        in dstStartFr + bs end

      val _ = List.foldl writeFrame 0 frames
      val () =
        if verifyMd5 andalso not (isAllZeroMd5 (#md5 si)) then
          let val got = Md5.finish (!md5Ctx)
          in
            if got <> #md5 si then
              if strict orelse verifyMd5 then fail (BadMd5, NONE, "decoded PCM MD5 does not match STREAMINFO.md5") else ()
            else ()
          end
        else ()
    in
      Audio.fromBytes {
        frames = totalFr, sampleRate = #sampleRate si, format = audioFmt,
        layout = lay, packing = Audio.Interleaved, bytes = Word8Array.vector out
      }
    end

  fun decodeDocumentWithLimits (lim : limits) (v : Word8Vector.vector) : document =
    let
      val strict = (#mode lim = Strict)
      fun wrapFrame (offOpt, f) =
        f ()
        handle F.FrameLimit msg => fail (LimitExceeded, offOpt, msg)
             | F.FrameError msg =>
                 if String.isSubstring "CRC" msg then fail (BadCrc, offOpt, msg)
                 else if String.isSubstring "unexpected end" msg then fail (TruncatedData, offOpt, msg)
                 else fail (InvalidFrame, offOpt, msg)
             | Size => fail (LimitExceeded, offOpt, "FLAC frame allocation exceeded memory limit")
      fun mkFrameLim (si : stream_info) : F.decode_limits = {
        maxBlockSize = #maxBlockSize lim,
        maxChannels = #maxChannels lim,
        maxSampleRate = #maxSampleRate lim,
        expectedChannels = #channels si,
        expectedBps = #bitsPerSample si,
        strict = strict
      }
      fun checkDecodedFrame (lim : limits, bpfInf : IntInf.int, maxBytesInf : IntInf.int, df : F.decoded_frame, tot : int, offOpt : int option) : int =
        let
          val hdr = #header df
          val () =
            if #blockSize hdr > #maxBlockSize lim then
              fail (LimitExceeded, offOpt, "FLAC frame blockSize exceeds maxBlockSize")
            else if #channels hdr > #maxChannels lim then
              fail (LimitExceeded, offOpt, "FLAC frame channels exceed maxChannels")
            else if #sampleRate hdr > #maxSampleRate lim then
              fail (LimitExceeded, offOpt, "FLAC frame sampleRate exceeds maxSampleRate")
            else ()
          val tot' = tot + #blockSize hdr
          val () = if tot' > #maxTotalSamples lim then fail (LimitExceeded, offOpt, "decoded samples exceeded maxTotalSamples") else ()
          val () =
            if IntInf.> (IntInf.* (IntInf.fromInt tot', bpfInf), maxBytesInf) then
              fail (LimitExceeded, offOpt, "decoded PCM bytes exceeded maxDataBytes")
            else ()
        in tot' end
      fun checkTotalSamples (si : stream_info, tot : int) : unit =
        let val exp = #totalSamples si
        in
          if strict andalso IntInf.> (exp, IntInf.fromInt 0) then
            if IntInf.< (IntInf.fromInt tot, exp) then
              fail (TruncatedData, NONE, "FLAC stream ended before STREAMINFO.totalSamples")
            else if IntInf.> (IntInf.fromInt tot, exp) then
              fail (InvalidFrame, NONE, "FLAC decoded samples exceed STREAMINFO.totalSamples")
            else ()
          else ()
        end
    in
      if Ogg.isOgg v then
        let
          val (hi, meta, frameVecs) = parseOggHeaderAndPackets (lim, v)
          val si = #streamInfo hi
          val flim = mkFrameLim si
          val (_, sBytes, _) = audioFormatForBps (#bitsPerSample si)
          val bpfInf = IntInf.fromInt (#channels si * sBytes)
          val maxBytesInf = IntInf.fromInt (Int.max (0, #maxDataBytes lim))
          val totSamples = ref 0
          val frames =
            List.map (fn fv =>
              let
                val df = wrapFrame (NONE, fn () => F.decodeFrameWithLimits (flim, fv, 0, si))
                val tot' = checkDecodedFrame (lim, bpfInf, maxBytesInf, df, !totSamples, NONE)
                val () = totSamples := tot'
              in df end) frameVecs
          val () = checkTotalSamples (si, !totSamples)
          val audio = packFramesToAudioAndMd5 (#maxDataBytes lim, si, #channelLayout hi, frames, #verifyMd5 lim, strict)
        in {header = hi, audio = audio, metadata = meta} end
      else
        let
          val (hi, meta) = parseNativeHeader (lim, v)
          val si = #streamInfo hi
          val flim = mkFrameLim si
          val (_, sBytes, _) = audioFormatForBps (#bitsPerSample si)
          val bpfInf = IntInf.fromInt (#channels si * sBytes)
          val maxBytesInf = IntInf.fromInt (Int.max (0, #maxDataBytes lim))
          val n = Word8Vector.length v
          val expectedTot = #totalSamples si
          fun lp (off, tot, acc) =
            if off >= n then (List.rev acc, tot)
            else if IntInf.> (expectedTot, IntInf.fromInt 0) andalso IntInf.>= (IntInf.fromInt tot, expectedTot) then
              (List.rev acc, tot)
            else
              let
                val dfOpt =
                  SOME (wrapFrame (SOME off, fn () => F.decodeFrameWithLimits (flim, v, off, si)))
                  handle FlacError {code = TruncatedData, ...} =>
                    if not strict andalso not (null acc) then NONE
                    else fail (TruncatedData, SOME off, "unexpected end of FLAC frame")
              in
                case dfOpt of
                  NONE => (List.rev acc, tot)
                | SOME df =>
                    let val tot' = checkDecodedFrame (lim, bpfInf, maxBytesInf, df, tot, SOME off)
                    in lp (#nextOffset df, tot', df :: acc) end
              end
          val (frames, tot) = lp (#audioOffset hi, 0, [])
          val () = checkTotalSamples (si, tot)
          val audio = packFramesToAudioAndMd5 (#maxDataBytes lim, si, #channelLayout hi, frames, #verifyMd5 lim, strict)
        in {header = hi, audio = audio, metadata = meta} end
    end

  fun decodeDocument v = decodeDocumentWithLimits defaultLimits v
  fun decodeWithLimits lim v = #audio (decodeDocumentWithLimits lim v)
  fun decode v = #audio (decodeDocumentWithLimits defaultLimits v)

  val maxFlacFileCap : IntInf.int = IntInf.fromInt (300 * 1024 * 1024)

  fun maxFlacBytesFor (lim : limits) : IntInf.int =
    let
      val d = IntInf.fromInt (Int.max (0, #maxDataBytes lim))
      val m = IntInf.fromInt (Int.max (0, #maxMetadataBytes lim))
    in
      IntInf.min (maxFlacFileCap, IntInf.+ (d, IntInf.+ (m, IntInf.fromInt 65536)))
    end

  fun readFlacBounded (cap : IntInf.int, path : string) : Word8Vector.vector =
    FileIo.readBytesBounded (cap, path)
    handle FileIo.FileTooLarge _ =>
      fail (LimitExceeded, NONE, "FLAC file exceeds bounded size limit: " ^ path)

  fun decodeFileWithLimits (lim : limits) (path : string) : Audio.t =
    decodeWithLimits lim (readFlacBounded (maxFlacBytesFor lim, path))

  fun decodeDocumentFileWithLimits (lim : limits) (path : string) : document =
    decodeDocumentWithLimits lim (readFlacBounded (maxFlacBytesFor lim, path))

  fun decodeFile path = decodeFileWithLimits defaultLimits path
  fun decodeDocumentFile path = decodeDocumentFileWithLimits defaultLimits path

  (* ---- Unpacking Audio.t to Signed IntInf Samples & RFC 9639 MD5 ---- *)

  fun resolveTargetAudioAndBps (a0 : Audio.t, bpsOpt : int option) : Audio.t * int =
    let
      val bps =
        case bpsOpt of
          SOME k =>
            if k < 4 orelse k > 32 then fail (UnsupportedFormat, NONE, "FLAC bitsPerSample must be 4..32")
            else k
        | NONE =>
            case Audio.sampleFormat a0 of
              Audio.U8 => 8 | Audio.S8 => 8 | Audio.S16 => 16
            | Audio.S24 => 24 | Audio.S24In32 => 24 | Audio.S32 => 32
            | Audio.F32 => 24 | Audio.F64 => 24
      val (dstFmt, _, _) = audioFormatForBps bps
      val norm =
        if Audio.sampleFormat a0 = dstFmt andalso Audio.packing a0 = Audio.Interleaved then a0
        else AudioConvert.convertWith {
          format = dstFmt, packing = Audio.Interleaved,
          dither = AudioConvert.RoundNearest, scale = AudioConvert.AsymmetricFullScale, seed = NONE
        } a0
    in (norm, bps) end

  fun extractBlockSamples (a : Audio.t, bps : int, startFr : int, count : int) : IntInf.int array vector * Word8Vector.vector =
    let
      val ch = Audio.channelCount a
      val (_, sBytes, shiftDown) = audioFormatForBps bps
      val raw = Audio.toCompactBytes a
      val bpf = ch * sBytes
      val shiftDiv = IntInf.pow (IntInf.fromInt 2, shiftDown)
      fun readSigned (off : int) : IntInf.int =
        let
          val v =
            case sBytes of
              1 => IntInf.fromInt (Binary.getI8 (raw, off))
            | 2 => IntInf.fromInt (Binary.getI16LE (raw, off))
            | 3 => IntInf.fromInt (Binary.getI24LE (raw, off))
            | _ => Int32.toLarge (Binary.getI32LE (raw, off))
        in if shiftDown = 0 then v else IntInf.div (v, shiftDiv) end

      val planes =
        Vector.tabulate (ch, fn c =>
          Array.tabulate (count, fn i => readSigned ((startFr + i) * bpf + c * sBytes)))

      val md5Chunk =
        if shiftDown = 0 then
          Word8VectorSlice.vector (Word8VectorSlice.slice (raw, startFr * bpf, SOME (count * bpf)))
        else
          let
            val arr = Word8Array.array (count * bpf, 0w0)
            fun lpF i =
              if i >= count then ()
              else
                let fun lpC c = if c >= ch then () else (packSignedLE (arr, i * bpf + c * sBytes, sBytes, Array.sub (Vector.sub (planes, c), i)); lpC (c + 1))
                in lpC 0; lpF (i + 1) end
            val () = lpF 0
          in Word8Array.vector arr end
    in (planes, md5Chunk) end

  fun computePcmMd5 {bitsPerSample} (a0 : Audio.t) : Word8Vector.vector =
    let
      val (norm, bps) = resolveTargetAudioAndBps (a0, SOME bitsPerSample)
      val (_, md5Bytes) = extractBlockSamples (norm, bps, 0, Audio.frameCount norm)
    in Md5.digest md5Bytes end

  (* ---- Metadata Block List Serialization ---- *)

  fun buildMetadataBlocks (meta : metadata, lay : Audio.channel_layout, ch : int, seekPts : seek_point list) : (int * Word8Vector.vector) list =
    let
      val mask = Audio.speakerMask lay
      val needsMaskTag = (lay <> M.defaultChannelLayout ch) andalso mask <> 0w0
      val vcBase =
        case #vorbisComment meta of
          SOME vc => vc
        | NONE => {vendor = "Rune lib/flac", comments = []}
      val vcFinal =
        if needsMaskTag andalso not (Option.isSome (Ogg.findTag ("WAVEFORMATEXTENSIBLE_CHANNEL_MASK", vcBase))) then
          Ogg.setTag ("WAVEFORMATEXTENSIBLE_CHANNEL_MASK", "0x" ^ Word32.toString mask, vcBase)
        else vcBase
      val vcBlocks =
        if Option.isSome (#vorbisComment meta) orelse needsMaskTag then
          [(4, wrapOgg (fn () => Ogg.encodeVorbisComment vcFinal))]
        else [(4, wrapOgg (fn () => Ogg.encodeVorbisComment {vendor = "Rune lib/flac", comments = []}))]
      val effSeek = if not (null seekPts) then seekPts else #seekTable meta
      val seekBlocks = if null effSeek then [] else [(3, M.encodeSeekTable effSeek)]
      val appBlocks = List.map (fn a => (2, M.encodeApplication a)) (#applications meta)
      val cueBlocks = case #cuesheet meta of SOME c => [(5, M.encodeCueSheet c)] | NONE => []
      val picBlocks = List.map (fn p => (6, M.encodePicture p)) (#pictures meta)
      val rawBs = List.map (fn r => (#blockType r, #data r)) (#rawBlocks meta)
      val padBlocks =
        if #paddingBytes meta > 0 then [(1, Word8Vector.tabulate (#paddingBytes meta, fn _ => 0w0))]
        else []
      val all = seekBlocks @ vcBlocks @ appBlocks @ cueBlocks @ picBlocks @ rawBs @ padBlocks
      val () = List.app (fn (bt, pl) =>
        if bt < 0 orelse bt >= 127 then
          fail (InvalidMetadata, NONE, "FLAC metadata block type out of range 0..126")
        else if Word8Vector.length pl > 16777215 then
          fail (LimitExceeded, NONE, "FLAC metadata block exceeds 24-bit max length 16777215")
        else ()) all
    in all end

  fun encodeWith (opts : encode_options) (a0 : Audio.t) : Word8Vector.vector =
    let
      val ch = Audio.channelCount a0
      val sr = Audio.sampleRate a0
      val () =
        if ch < 1 orelse ch > 8 then fail (UnsupportedFormat, NONE, "FLAC supports 1..8 channels")
        else if sr < 1 orelse sr > 655350 then fail (UnsupportedFormat, NONE, "FLAC sampleRate must be 1..655350 Hz")
        else ()
      val (norm, bps) = resolveTargetAudioAndBps (a0, #bitsPerSample opts)
      val totFrames = Audio.frameCount norm
      val cfg = F.levelConfig (#level opts)
      val nomBs =
        case #blockSize opts of
          SOME bs => Int.max (16, Int.min (65535, bs))
        | NONE => #blockSize cfg

      (* Encode every frame and accumulate MD5 + min/max frame size + seekpoints *)
      val md5Ref = ref Md5.empty
      val minFrSz = ref 16777215
      val maxFrSz = ref 0
      val framesRev = ref ([] : (IntInf.int * Word8Vector.vector) list) (* (cumSamples, frameBytes) *)
      val seekRev = ref ([] : seek_point list)
      val streamOff = ref (IntInf.fromInt 0)

      fun encLoop (frIdx, startFr) =
        if startFr >= totFrames then ()
        else
          let
            val cnt = Int.min (nomBs, totFrames - startFr)
            val (planes, md5Bytes) = extractBlockSamples (norm, bps, startFr, cnt)
            val () = md5Ref := Md5.update (!md5Ref, md5Bytes)
            val frameVec = F.encodeFrame {
              frameIndex = IntInf.fromInt frIdx,
              sampleRate = sr,
              bitsPerSample = bps,
              channels = ch,
              samples = planes,
              level = #level opts
            }
            val fLen = Word8Vector.length frameVec
            val () = if fLen < !minFrSz then minFrSz := fLen else ()
            val () = if fLen > !maxFrSz then maxFrSz := fLen else ()
            val () =
              if #emitSeekTable opts then
                seekRev := {sampleNumber = IntInf.fromInt startFr, streamOffset = !streamOff, frameSamples = cnt} :: !seekRev
              else ()
            val () = streamOff := IntInf.+ (!streamOff, IntInf.fromInt fLen)
            val () = framesRev := (IntInf.fromInt (startFr + cnt), frameVec) :: !framesRev
          in encLoop (frIdx + 1, startFr + cnt) end

      val () = encLoop (0, 0)
      val md5Bytes = Md5.finish (!md5Ref)
      val effMinF = if totFrames = 0 orelse !minFrSz > 16777215 then 0 else !minFrSz
      val effMaxF = if totFrames = 0 orelse !maxFrSz > 16777215 then 0 else !maxFrSz
      val si : stream_info = {
        minBlockSize = nomBs, maxBlockSize = nomBs,
        minFrameSize = effMinF, maxFrameSize = effMaxF,
        sampleRate = sr, channels = ch, bitsPerSample = bps,
        totalSamples = IntInf.fromInt totFrames, md5 = md5Bytes
      }
      val siPayload = M.encodeStreamInfo si
      val metaBlocks = buildMetadataBlocks (#metadata opts, Audio.channelLayout a0, ch, List.rev (!seekRev))
      val encodedFrames = List.rev (!framesRev)

      val outBytes =
        case #container opts of
          NativeFlac =>
            let
              val buf = ByteBuf.new 512
              val () = ByteBuf.pushString (buf, "fLaC")
              val () = M.pushBlock (buf, null metaBlocks, 0, siPayload)
              fun pushMeta [] = ()
                | pushMeta [(bt, pl)] = M.pushBlock (buf, true, bt, pl)
                | pushMeta ((bt, pl) :: rest) = (M.pushBlock (buf, false, bt, pl); pushMeta rest)
              val () = pushMeta metaBlocks
              val () = List.app (fn (_, fv) => ByteBuf.pushBytes (buf, fv)) encodedFrames
            in ByteBuf.toVector buf end
        | OggFlac =>
            let
              val numExtra = length metaBlocks
              val p0Buf = ByteBuf.new 51
              val () = (
                ByteBuf.pushByte (p0Buf, 0wx7F);
                ByteBuf.pushString (p0Buf, "FLAC");
                ByteBuf.pushByte (p0Buf, 0wx01);
                ByteBuf.pushByte (p0Buf, 0wx00);
                ByteBuf.pushU16BE (p0Buf, numExtra);
                ByteBuf.pushString (p0Buf, "fLaC");
                M.pushBlock (p0Buf, numExtra = 0, 0, siPayload)
              )
              fun mkMetaPkts [] = []
                | mkMetaPkts [(bt, pl)] =
                    let val b = ByteBuf.new (4 + Word8Vector.length pl)
                        val () = M.pushBlock (b, true, bt, pl)
                    in [(IntInf.fromInt 0, ByteBuf.toVector b)] end
                | mkMetaPkts ((bt, pl) :: rest) =
                    let val b = ByteBuf.new (4 + Word8Vector.length pl)
                        val () = M.pushBlock (b, false, bt, pl)
                    in (IntInf.fromInt 0, ByteBuf.toVector b) :: mkMetaPkts rest end
              val allPkts = (IntInf.fromInt 0, ByteBuf.toVector p0Buf) :: mkMetaPkts metaBlocks @ encodedFrames
            in wrapOgg (fn () => Ogg.encodePackets {serial = 0wx464C4143, packets = allPkts}) end

      val () =
        if #verify opts then
          let
            val rt = decodeWithLimits strictLimits outBytes
            val (_, _, shiftDown) = audioFormatForBps bps
            val ok =
              if shiftDown = 0 then Audio.toCompactBytes rt = Audio.toCompactBytes norm
              else computePcmMd5 {bitsPerSample = bps} rt = md5Bytes
          in
            if not ok then
              fail (BadMd5, NONE, "FLAC encoder self-verification mismatch")
            else ()
          end
        else ()
    in outBytes end

  fun encode a = encodeWith defaultEncodeOptions a
  fun writeFileWith opts path a = FileIo.writeBytes (path, encodeWith opts a)
  fun writeFile path a = writeFileWith defaultEncodeOptions path a
  fun writeAtomicWith opts path a = FileIo.writeBytesAtomic (path, encodeWith opts a)
  fun writeAtomic path a = writeAtomicWith defaultEncodeOptions path a

  fun encodeFile path a = writeFile path a
  fun encodeFileWith opts path a = writeFileWith opts path a

  fun updateMetadata {bytes, metadata} : Word8Vector.vector =
    let
      val (hi, _) = parseNativeHeader (defaultLimits, bytes)
      val si = #streamInfo hi
      val siPayload = M.encodeStreamInfo si
      val metaBlocks = buildMetadataBlocks (metadata, #channelLayout hi, #channels si, #seekTable metadata)
      val audioTail = Word8VectorSlice.slice (bytes, #audioOffset hi, NONE)
      val buf = ByteBuf.new (Word8VectorSlice.length audioTail + 256)
      val () = ByteBuf.pushString (buf, "fLaC")
      val () = M.pushBlock (buf, null metaBlocks, 0, siPayload)
      fun pushMeta [] = ()
        | pushMeta [(bt, pl)] = M.pushBlock (buf, true, bt, pl)
        | pushMeta ((bt, pl) :: rest) = (M.pushBlock (buf, false, bt, pl); pushMeta rest)
      val () = pushMeta metaBlocks
      val () = ByteBuf.pushSlice (buf, audioTail)
    in ByteBuf.toVector buf end

  fun updateMetadataWith (f : metadata -> metadata) (bytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val (_, meta0) = parseNativeHeader (defaultLimits, bytes)
    in
      updateMetadata {bytes = bytes, metadata = f meta0}
    end

  fun updateMetadataFile (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytes (path, updateMetadataWith f (readFlacBounded (maxFlacFileCap, path)))

  fun updateMetadataAtomic (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytesAtomic (path, updateMetadataWith f (readFlacBounded (maxFlacFileCap, path)))
end
