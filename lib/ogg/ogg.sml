(* Shared IETF RFC 3533 Ogg page/packet container and Vorbis Comment metadata
   codec (docs/plans/lib/flac.md, M1).

   Implements: OGG *)
structure Ogg :> OGG =
struct
  type page = {
    continued : bool,
    bos : bool,
    eos : bool,
    granulePos : IntInf.int,
    serial : Word32.word,
    pageSeq : Word32.word,
    segments : Word8Vector.vector list
  }

  type packet = {
    serial : Word32.word,
    granulePos : IntInf.int,
    bos : bool,
    eos : bool,
    data : Word8Vector.vector
  }

  type vorbis_comment = {
    vendor : string,
    comments : (string * string) list
  }

  type limits = {
    verifyCrc : bool,
    maxPages : int,
    maxPacketBytes : int
  }

  datatype error_code =
      InvalidCapture
    | BadCrc
    | TruncatedData
    | InvalidComment
    | LimitExceeded

  exception OggError of {code : error_code, offset : int option, message : string}

  fun fail (c, off, m) = raise OggError {code = c, offset = off, message = m}

  val defaultLimits : limits = {
    verifyCrc = true,
    maxPages = 1048576,
    maxPacketBytes = 67108864
  }

  val emptyComment : vorbis_comment = {
    vendor = "Rune lib/ogg",
    comments = []
  }

  fun isOgg (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 4 andalso Binary.fourcc (v, 0) = "OggS"

  fun subVec (v, s, len) =
    if len <= 0 then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun computePageCrc (v : Word8Vector.vector, start : int, pageLen : int) : Word32.word =
    let
      (* Ogg CRC-32 computed over entire page with bytes 22..25 zeroed *)
      val c1 = Crc32Ogg.updateSlice (Crc32Ogg.init, Word8VectorSlice.slice (v, start, SOME 22))
      val c2 = Crc32Ogg.update (c1, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0])
    in Crc32Ogg.finish (Crc32Ogg.updateSlice (c2, Word8VectorSlice.slice (v, start + 26, SOME (pageLen - 26)))) end

  fun decodePages (lim : limits) (v : Word8Vector.vector) : page list =
    let
      val n = Word8Vector.length v
      val maxP = #maxPages lim
      fun lp (off, cnt, acc) =
        if off >= n then List.rev acc
        else if cnt >= maxP then fail (LimitExceeded, SOME off, "Ogg page count exceeds maxPages")
        else if off + 27 > n then fail (TruncatedData, SOME off, "truncated Ogg page header")
        else if Binary.fourcc (v, off) <> "OggS" then
          fail (InvalidCapture, SOME off, "expected 'OggS' capture pattern")
        else if Word8Vector.sub (v, off + 4) <> 0w0 then
          fail (InvalidCapture, SOME (off + 4), "unsupported Ogg structure version")
        else
          let
            val flags = Word8.toInt (Word8Vector.sub (v, off + 5))
            val gran = Binary.getI64LE (v, off + 6)
            val ser = Binary.getU32LE (v, off + 14)
            val pseq = Binary.getU32LE (v, off + 18)
            val storedCrc = Binary.getU32LE (v, off + 22)
            val nSegs = Word8.toInt (Word8Vector.sub (v, off + 26))
            val () = if off + 27 + nSegs > n then fail (TruncatedData, SOME off, "truncated Ogg lacing table") else ()
            val segLens = List.tabulate (nSegs, fn i => Word8.toInt (Word8Vector.sub (v, off + 27 + i)))
            val bodyLen = List.foldl (op +) 0 segLens
            val pageLen = 27 + nSegs + bodyLen
            val () = if off + pageLen > n then fail (TruncatedData, SOME off, "truncated Ogg page body") else ()
            val () =
              if #verifyCrc lim then
                let val calc = computePageCrc (v, off, pageLen)
                in if calc <> storedCrc then fail (BadCrc, SOME (off + 22), "Ogg page CRC-32 mismatch") else () end
              else ()
            fun sliceSegs ([], _, sAcc) = List.rev sAcc
              | sliceSegs (l :: ls, cur, sAcc) = sliceSegs (ls, cur + l, subVec (v, cur, l) :: sAcc)
            val segs = sliceSegs (segLens, off + 27 + nSegs, [])
            val pg : page = {
              continued = (flags mod 2 = 1),
              bos = ((flags div 2) mod 2 = 1),
              eos = ((flags div 4) mod 2 = 1),
              granulePos = gran,
              serial = ser,
              pageSeq = pseq,
              segments = segs
            }
          in lp (off + pageLen, cnt + 1, pg :: acc) end
    in lp (0, 0, []) end

  fun encodePage ({continued, bos, eos, granulePos, serial, pageSeq, segments} : page) : Word8Vector.vector =
    let
      val nSegs = length segments
      val () = if nSegs > 255 then fail (LimitExceeded, NONE, "Ogg page cannot hold more than 255 segments") else ()
      val bodyLen = List.foldl (fn (s, a) => a + Word8Vector.length s) 0 segments
      val buf = ByteBuf.new (27 + nSegs + bodyLen)
      val flags = (if continued then 1 else 0) + (if bos then 2 else 0) + (if eos then 4 else 0)
      val () = (
        ByteBuf.pushString (buf, "OggS");
        ByteBuf.pushByte (buf, 0w0);
        ByteBuf.pushIntByte (buf, flags);
        ByteBuf.pushU64LE (buf, granulePos);
        ByteBuf.pushU32LE (buf, serial);
        ByteBuf.pushU32LE (buf, pageSeq);
        ByteBuf.pushU32LE (buf, 0w0); (* CRC placeholder *)
        ByteBuf.pushIntByte (buf, nSegs);
        List.app (fn s =>
          let val l = Word8Vector.length s
          in if l > 255 then fail (LimitExceeded, NONE, "Ogg segment exceeds 255 bytes") else ByteBuf.pushIntByte (buf, l) end) segments;
        List.app (fn s => ByteBuf.pushBytes (buf, s)) segments
      )
      val raw0 = ByteBuf.toVector buf
      val crc = Crc32Ogg.compute raw0
      val () = ByteBuf.setU32LE (buf, 22, crc)
    in ByteBuf.toVector buf end

  fun decodePackets (lim : limits) (v : Word8Vector.vector) : packet list =
    let
      val pages = decodePages lim v
      val maxB = #maxPacketBytes lim
      val outRev = ref ([] : packet list)
      type stream_buf = {
        serial : Word32.word,
        chunks : Word8Vector.vector list ref,
        bytes : int ref,
        bos : bool ref
      }
      val streams = ref ([] : stream_buf list)

      fun getStream (ser : Word32.word) : stream_buf =
        case List.find (fn s => #serial s = ser) (!streams) of
          SOME s => s
        | NONE =>
            let val s : stream_buf = {serial = ser, chunks = ref [], bytes = ref 0, bos = ref false}
            in streams := s :: !streams; s end

      fun flushPacket (st : stream_buf, gran, eos) =
        let
          val pkt : packet = {
            serial = #serial st, granulePos = gran, bos = !(#bos st), eos = eos,
            data = Word8Vector.concat (List.rev (!(#chunks st)))
          }
        in
          outRev := pkt :: !outRev;
          #chunks st := [];
          #bytes st := 0;
          #bos st := false
        end

      val () = List.app (fn pg =>
        let
          val st = getStream (#serial pg)
          val chunks = #chunks st
          val bytes = #bytes st
          val bos = #bos st
          val () =
            if not (#continued pg) andalso not (null (!chunks)) then
              (chunks := []; bytes := 0; bos := false)
            else ()
          fun procSegs ([], _) = ()
            | procSegs (seg :: rest, isFirstOnPage) =
                let
                  val l = Word8Vector.length seg
                  val () = if null (!chunks) andalso isFirstOnPage andalso #bos pg then bos := true else ()
                  val () =
                    if l > maxB - !bytes then fail (LimitExceeded, NONE, "Ogg packet exceeds maxPacketBytes")
                    else bytes := !bytes + l
                  val () = chunks := seg :: !chunks
                in
                  if l < 255 then (flushPacket (st, #granulePos pg, #eos pg andalso null rest); procSegs (rest, false))
                  else procSegs (rest, false)
                end
        in procSegs (#segments pg, true) end) pages
    in List.rev (!outRev) end

  fun segmentPacket (data : Word8Vector.vector) : Word8Vector.vector list =
    let
      val n = Word8Vector.length data
      fun lp (off, acc) =
        let val rem = n - off
        in
          if rem >= 255 then lp (off + 255, subVec (data, off, 255) :: acc)
          else List.rev (subVec (data, off, rem) :: acc)
        end
    in lp (0, []) end

  fun encodePackets {serial : Word32.word, packets : (IntInf.int * Word8Vector.vector) list} : Word8Vector.vector =
    let
      val nPkts = length packets
      val pagesBuf = ByteBuf.new 512
      val seqRef = ref (0w0 : Word32.word)
      val negOne = IntInf.fromInt ~1

      fun emitPkt (idx, (gran, data)) =
        let
          val isFirstPkt = (idx = 0)
          val isLastPkt = (idx = nPkts - 1)
          val allSegs = segmentPacket data
          fun emitChunks (segs, isCont) =
            let
              val takeN = Int.min (255, length segs)
              val here = List.take (segs, takeN)
              val rest = List.drop (segs, takeN)
              val isDone = null rest
              val pg : page = {
                continued = isCont,
                bos = isFirstPkt andalso not isCont,
                eos = isLastPkt andalso isDone,
                granulePos = if isDone then gran else negOne,
                serial = serial,
                pageSeq = !seqRef,
                segments = here
              }
            in
              seqRef := Word32.+ (!seqRef, 0w1);
              ByteBuf.pushBytes (pagesBuf, encodePage pg);
              if not isDone then emitChunks (rest, true) else ()
            end
        in emitChunks (allSegs, false) end

      fun lp (_, []) = ()
        | lp (i, p :: ps) = (emitPkt (i, p); lp (i + 1, ps))
      val () = lp (0, packets)
    in ByteBuf.toVector pagesBuf end

  (* ---- Shared Vorbis Comment Codec ---- *)

  fun splitEq (s : string) : string * string =
    let
      val n = String.size s
      fun find i = if i >= n then ~1 else if String.sub (s, i) = #"=" then i else find (i + 1)
      val k = find 0
    in
      if k < 0 then (s, "")
      else (String.substring (s, 0, k), String.substring (s, k + 1, n - k - 1))
    end

  fun parseVorbisComment (v : Word8Vector.vector) : vorbis_comment =
    let
      val n = Word8Vector.length v
      val () = if n < 8 then fail (TruncatedData, SOME 0, "Vorbis comment shorter than 8 bytes") else ()
      val vLen =
        case Binary.u32ToInt (Binary.getU32LE (v, 0)) of
          SOME k => if k < 0 orelse k > n - 8 then fail (TruncatedData, SOME 0, "truncated Vorbis vendor string") else k
        | NONE => fail (InvalidComment, SOME 0, "Vorbis vendor length overflow")
      val vendor = Byte.bytesToString (subVec (v, 4, vLen))
      val () = if not (Utf8.isValid vendor) then fail (InvalidComment, SOME 4, "invalid UTF-8 in Vorbis vendor string") else ()
      val cntOff = 4 + vLen
      val cnt =
        case Binary.u32ToInt (Binary.getU32LE (v, cntOff)) of
          SOME k => if k < 0 orelse k > 65536 then fail (LimitExceeded, SOME cntOff, "Vorbis comment count exceeds 65536") else k
        | NONE => fail (InvalidComment, SOME cntOff, "Vorbis comment count overflow")
      fun lp (i, off, acc) =
        if i >= cnt then List.rev acc
        else if off > n - 4 then fail (TruncatedData, SOME off, "truncated Vorbis comment entry length")
        else
          let
            val elen =
              case Binary.u32ToInt (Binary.getU32LE (v, off)) of
                SOME k => if k < 0 orelse k > n - off - 4 then fail (TruncatedData, SOME off, "truncated Vorbis comment entry") else k
              | NONE => fail (InvalidComment, SOME off, "Vorbis comment entry length overflow")
            val entry = Byte.bytesToString (subVec (v, off + 4, elen))
            val () = if not (Utf8.isValid entry) then fail (InvalidComment, SOME (off + 4), "invalid UTF-8 in Vorbis comment") else ()
          in lp (i + 1, off + 4 + elen, splitEq entry :: acc) end
    in {vendor = vendor, comments = lp (0, cntOff + 4, [])} end

  fun encodeVorbisComment ({vendor, comments} : vorbis_comment) : Word8Vector.vector =
    let
      val vBytes = Byte.stringToBytes vendor
      val buf = ByteBuf.new (8 + Word8Vector.length vBytes + length comments * 24)
      val () = (
        ByteBuf.pushU32LE (buf, Word32.fromInt (Word8Vector.length vBytes));
        ByteBuf.pushBytes (buf, vBytes);
        ByteBuf.pushU32LE (buf, Word32.fromInt (length comments));
        List.app (fn (k, vl) =>
          let val eb = Byte.stringToBytes (k ^ "=" ^ vl)
          in ByteBuf.pushU32LE (buf, Word32.fromInt (Word8Vector.length eb)); ByteBuf.pushBytes (buf, eb) end) comments
      )
    in ByteBuf.toVector buf end

  fun sameKey (a : string, b : string) : bool =
    Ascii.toUpper a = Ascii.toUpper b

  fun findTag (name, {comments, ...} : vorbis_comment) : string option =
    Option.map #2 (List.find (fn (k, _) => sameKey (k, name)) comments)

  fun findAllTags (name, {comments, ...} : vorbis_comment) : string list =
    List.mapPartial (fn (k, v) => if sameKey (k, name) then SOME v else NONE) comments

  fun removeTag (name, {vendor, comments} : vorbis_comment) : vorbis_comment =
    {vendor = vendor, comments = List.filter (fn (k, _) => not (sameKey (k, name))) comments}

  fun setTag (name, value, vc : vorbis_comment) : vorbis_comment =
    let val {vendor, comments} = removeTag (name, vc)
    in {vendor = vendor, comments = comments @ [(Ascii.toUpper name, value)]} end
end
