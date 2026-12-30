(* Internal RFC 9639 section 8 metadata block codecs for lib/flac:
   STREAMINFO, PADDING, APPLICATION, SEEKTABLE, VORBIS_COMMENT, CUESHEET,
   and PICTURE (docs/plans/lib/flac.md, M2). *)
structure FlacMeta =
struct
  type stream_info = {
    minBlockSize : int,
    maxBlockSize : int,
    minFrameSize : int,
    maxFrameSize : int,
    sampleRate : int,
    channels : int,
    bitsPerSample : int,
    totalSamples : IntInf.int,
    md5 : Word8Vector.vector
  }

  type seek_point = {
    sampleNumber : IntInf.int,
    streamOffset : IntInf.int,
    frameSamples : int
  }

  type application_block = {
    id : string,
    data : Word8Vector.vector
  }

  type cuesheet_index = {
    offset : IntInf.int,
    number : int
  }

  type cuesheet_track = {
    offset : IntInf.int,
    number : int,
    isrc : string,
    isAudio : bool,
    preEmphasis : bool,
    indices : cuesheet_index list
  }

  type cuesheet = {
    mediaCatalogNumber : string,
    leadInSamples : IntInf.int,
    isCompactDisc : bool,
    tracks : cuesheet_track list
  }

  type picture = {
    pictureType : int,
    mimeType : string,
    description : string,
    width : int,
    height : int,
    colorDepth : int,
    indexedColors : int,
    data : Word8Vector.vector
  }

  type raw_block = {
    blockType : int,
    data : Word8Vector.vector
  }

  fun subVec (v, s, len) =
    if len <= 0 then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun readAsciiTrim (v, off, maxLen) =
    let
      val n = Int.min (maxLen, Int.max (0, Word8Vector.length v - off))
      fun stop i = if i >= n orelse Word8Vector.sub (v, off + i) = 0w0 then i else stop (i + 1)
    in Byte.bytesToString (subVec (v, off, stop 0)) end

  fun pushFixedAscii (b, s, width) =
    let
      val raw = Byte.stringToBytes s
      val take = Int.min (width, Word8Vector.length raw)
    in
      ByteBuf.pushSlice (b, Word8VectorSlice.slice (raw, 0, SOME take));
      if take < width then ByteBuf.pushZeros (b, width - take) else ()
    end

  (* ---- Type 0: STREAMINFO (exact 34 bytes) ---- *)

  fun parseStreamInfo (v : Word8Vector.vector) : stream_info option =
    if Word8Vector.length v <> 34 then NONE
    else
      let
        val minB = Binary.getU16BE (v, 0)
        val maxB = Binary.getU16BE (v, 2)
        val minF = Binary.getU24BE (v, 4)
        val maxF = Binary.getU24BE (v, 7)
        val r = BitReader.fromSlice (BitReader.MsbFirst, Word8VectorSlice.slice (v, 10, SOME 8))
        val sr = Word32.toInt (BitReader.readBits (r, 20))
        val ch = Word32.toInt (BitReader.readBits (r, 3)) + 1
        val bps = Word32.toInt (BitReader.readBits (r, 5)) + 1
        val tot = Word64.toLargeInt (BitReader.readBits64 (r, 36))
        val md5 = subVec (v, 18, 16)
      in
        SOME {
          minBlockSize = minB, maxBlockSize = maxB,
          minFrameSize = minF, maxFrameSize = maxF,
          sampleRate = sr, channels = ch, bitsPerSample = bps,
          totalSamples = tot, md5 = md5
        }
      end

  fun encodeStreamInfo (si : stream_info) : Word8Vector.vector =
    let
      val w = BitWriter.new (BitReader.MsbFirst, 18)
      val () = (
        BitWriter.writeBits (w, 16, Word32.fromInt (#minBlockSize si));
        BitWriter.writeBits (w, 16, Word32.fromInt (#maxBlockSize si));
        BitWriter.writeBits (w, 24, Word32.fromInt (#minFrameSize si));
        BitWriter.writeBits (w, 24, Word32.fromInt (#maxFrameSize si));
        BitWriter.writeBits (w, 20, Word32.fromInt (#sampleRate si));
        BitWriter.writeBits (w, 3, Word32.fromInt (#channels si - 1));
        BitWriter.writeBits (w, 5, Word32.fromInt (#bitsPerSample si - 1));
        BitWriter.writeBits64 (w, 36, Word64.fromLargeInt (#totalSamples si))
      )
      val head18 = BitWriter.finish w
      val md5 =
        if Word8Vector.length (#md5 si) = 16 then #md5 si
        else Word8Vector.tabulate (16, fn _ => 0w0)
    in Word8Vector.concat [head18, md5] end

  (* ---- Type 2: APPLICATION ---- *)

  fun parseApplication (v : Word8Vector.vector) : application_block option =
    if Word8Vector.length v < 4 then NONE
    else SOME {id = Binary.fourcc (v, 0), data = subVec (v, 4, Word8Vector.length v - 4)}

  fun encodeApplication ({id, data} : application_block) : Word8Vector.vector =
    let
      val b = ByteBuf.new (4 + Word8Vector.length data)
      val () = (pushFixedAscii (b, id, 4); ByteBuf.pushBytes (b, data))
    in ByteBuf.toVector b end

  (* ---- Type 3: SEEKTABLE (18 bytes per seekpoint) ---- *)

  val placeholderSample : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 64), IntInf.fromInt 1)

  fun parseSeekTable (v : Word8Vector.vector) : seek_point list =
    let
      val n = Word8Vector.length v div 18
      fun lp (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val off = i * 18
            val sn = Binary.getU64BE (v, off)
          in
            if sn = placeholderSample then lp (i + 1, acc)
            else
              let
                val so = Binary.getU64BE (v, off + 8)
                val fs = Binary.getU16BE (v, off + 16)
              in lp (i + 1, {sampleNumber = sn, streamOffset = so, frameSamples = fs} :: acc) end
          end
    in lp (0, []) end

  fun encodeSeekTable (pts : seek_point list) : Word8Vector.vector =
    let
      val b = ByteBuf.new (length pts * 18)
      val () = List.app (fn {sampleNumber, streamOffset, frameSamples} => (
        ByteBuf.pushU64BE (b, sampleNumber);
        ByteBuf.pushU64BE (b, streamOffset);
        ByteBuf.pushU16BE (b, frameSamples)
      )) pts
    in ByteBuf.toVector b end

  (* ---- Type 5: CUESHEET ---- *)

  fun parseCueSheet (v : Word8Vector.vector) : cuesheet option =
    let val n = Word8Vector.length v
    in
      if n < 396 then NONE
      else
        let
          val mcn = readAsciiTrim (v, 0, 128)
          val leadIn = Binary.getU64BE (v, 128)
          val isCd = Word8.toInt (Word8Vector.sub (v, 136)) >= 128
          val nTracks = Word8.toInt (Word8Vector.sub (v, 395))
          fun readTracks (k, off, acc) =
            if k >= nTracks then SOME (List.rev acc)
            else if off + 36 > n then NONE
            else
              let
                val trkOff = Binary.getU64BE (v, off)
                val trkNum = Word8.toInt (Word8Vector.sub (v, off + 8))
                val isrc = readAsciiTrim (v, off + 9, 12)
                val fl = Word8.toInt (Word8Vector.sub (v, off + 21))
                val isAudio = fl < 128
                val preEmph = ((fl div 64) mod 2) = 1
                val nIdx = Word8.toInt (Word8Vector.sub (v, off + 35))
                val idxStart = off + 36
              in
                if idxStart + nIdx * 12 > n then NONE
                else
                  let
                    val idxs =
                      List.tabulate (nIdx, fn j =>
                        let val io = idxStart + j * 12
                        in {offset = Binary.getU64BE (v, io), number = Word8.toInt (Word8Vector.sub (v, io + 8))} end)
                    val trk : cuesheet_track = {
                      offset = trkOff, number = trkNum, isrc = isrc,
                      isAudio = isAudio, preEmphasis = preEmph, indices = idxs
                    }
                  in readTracks (k + 1, idxStart + nIdx * 12, trk :: acc) end
              end
        in
          case readTracks (0, 396, []) of
            SOME ts => SOME {mediaCatalogNumber = mcn, leadInSamples = leadIn, isCompactDisc = isCd, tracks = ts}
          | NONE => NONE
        end
    end

  fun encodeCueSheet (cs : cuesheet) : Word8Vector.vector =
    let
      val b = ByteBuf.new 512
      val tracks =
        if length (#tracks cs) > 255 then List.take (#tracks cs, 255)
        else #tracks cs
      val () = (
        pushFixedAscii (b, #mediaCatalogNumber cs, 128);
        ByteBuf.pushU64BE (b, #leadInSamples cs);
        ByteBuf.pushIntByte (b, if #isCompactDisc cs then 0x80 else 0x00);
        ByteBuf.pushZeros (b, 258);
        ByteBuf.pushIntByte (b, length tracks);
        List.app (fn t =>
          let
            val idxs =
              if length (#indices t) > 255 then List.take (#indices t, 255)
              else #indices t
          in
            ByteBuf.pushU64BE (b, #offset t);
            ByteBuf.pushIntByte (b, #number t);
            pushFixedAscii (b, #isrc t, 12);
            ByteBuf.pushIntByte (b, (if #isAudio t then 0 else 0x80) + (if #preEmphasis t then 0x40 else 0));
            ByteBuf.pushZeros (b, 13);
            ByteBuf.pushIntByte (b, length idxs);
            List.app (fn idx => (
              ByteBuf.pushU64BE (b, #offset idx);
              ByteBuf.pushIntByte (b, #number idx);
              ByteBuf.pushZeros (b, 3)
            )) idxs
          end) tracks
      )
    in ByteBuf.toVector b end

  (* ---- Type 6: PICTURE ---- *)

  fun parsePicture (v : Word8Vector.vector) : picture option =
    let
      val n = Word8Vector.length v
      fun u32 off = Binary.u32ToInt (Binary.getU32BE (v, off))
    in
      if n < 32 then NONE
      else
        case (u32 0, u32 4) of
          (SOME pt, SOME mLen) =>
            if mLen > n - 12 then NONE
            else
              let val mime = Byte.bytesToString (subVec (v, 8, mLen))
                  val dOff = 8 + mLen
              in
                case u32 dOff of
                  NONE => NONE
                | SOME dLen =>
                    if dLen > n - dOff - 24 then NONE
                    else
                      let
                        val desc = Byte.bytesToString (subVec (v, dOff + 4, dLen))
                        val fOff = dOff + 4 + dLen
                      in
                        case (u32 fOff, u32 (fOff + 4), u32 (fOff + 8), u32 (fOff + 12), u32 (fOff + 16)) of
                          (SOME w, SOME h, SOME cd, SOME ic, SOME datLen) =>
                            if datLen > n - fOff - 20 then NONE
                            else SOME {
                              pictureType = pt, mimeType = mime, description = desc,
                              width = w, height = h, colorDepth = cd, indexedColors = ic,
                              data = subVec (v, fOff + 20, datLen)
                            }
                        | _ => NONE
                      end
              end
        | _ => NONE
    end

  fun encodePicture (p : picture) : Word8Vector.vector =
    let
      val mb = Byte.stringToBytes (#mimeType p)
      val db = Byte.stringToBytes (#description p)
      val b = ByteBuf.new (32 + Word8Vector.length mb + Word8Vector.length db + Word8Vector.length (#data p))
      val () = (
        ByteBuf.pushU32BE (b, Word32.fromInt (#pictureType p));
        ByteBuf.pushU32BE (b, Word32.fromInt (Word8Vector.length mb));
        ByteBuf.pushBytes (b, mb);
        ByteBuf.pushU32BE (b, Word32.fromInt (Word8Vector.length db));
        ByteBuf.pushBytes (b, db);
        ByteBuf.pushU32BE (b, Word32.fromInt (#width p));
        ByteBuf.pushU32BE (b, Word32.fromInt (#height p));
        ByteBuf.pushU32BE (b, Word32.fromInt (#colorDepth p));
        ByteBuf.pushU32BE (b, Word32.fromInt (#indexedColors p));
        ByteBuf.pushU32BE (b, Word32.fromInt (Word8Vector.length (#data p)));
        ByteBuf.pushBytes (b, #data p)
      )
    in ByteBuf.toVector b end

  (* ---- Metadata Block Framing Helper ---- *)

  fun pushBlock (buf : ByteBuf.t, isLast : bool, bType : int, payload : Word8Vector.vector) : unit =
    let val len = Word8Vector.length payload
    in
      ByteBuf.pushIntByte (buf, (if isLast then 0x80 else 0) + (bType mod 128));
      ByteBuf.pushU24BE (buf, len);
      ByteBuf.pushBytes (buf, payload)
    end

  (* ---- Channel Layout Mapping & WAVEFORMATEXTENSIBLE_CHANNEL_MASK ---- *)

  fun defaultChannelLayout (ch : int) : Audio.channel_layout =
    case ch of
      1 => Audio.Mono
    | 2 => Audio.Stereo
    | 3 => Audio.CustomSpeakers [Audio.FrontLeft, Audio.FrontRight, Audio.FrontCenter]
    | 4 => Audio.Quad
    | 5 => Audio.CustomSpeakers [Audio.FrontLeft, Audio.FrontRight, Audio.FrontCenter, Audio.BackLeft, Audio.BackRight]
    | 6 => Audio.Surround51
    | 7 => Audio.CustomSpeakers [Audio.FrontLeft, Audio.FrontRight, Audio.FrontCenter, Audio.LowFrequency, Audio.BackCenter, Audio.SideLeft, Audio.SideRight]
    | 8 => Audio.Surround71
    | n => Audio.Discrete n

  fun parseHexMask (s0 : string) : Word32.word option =
    let
      val s = Ascii.trim s0
      val hex =
        if String.isPrefix "0x" s orelse String.isPrefix "0X" s then String.extract (s, 2, NONE)
        else s
    in StringCvt.scanString (Word32.scan StringCvt.HEX) hex end

  fun resolveChannelLayout (ch : int, vcOpt : Ogg.vorbis_comment option) : Audio.channel_layout =
    case vcOpt of
      NONE => defaultChannelLayout ch
    | SOME vc =>
        case Ogg.findTag ("WAVEFORMATEXTENSIBLE_CHANNEL_MASK", vc) of
          NONE => defaultChannelLayout ch
        | SOME ms =>
            case parseHexMask ms of
              SOME w => Audio.layoutFromMask (ch, w)
            | NONE => defaultChannelLayout ch
end
