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

  val emptyVec : Word8Vector.vector = Word8Vector.fromList []
  val zero4 : Word8Vector.vector = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]
  val negOne : IntInf.int = IntInf.fromInt ~1

  fun isCaptureAt (v : Word8Vector.vector, off : int) : bool =
    Word8Vector.sub (v, off) = 0wx4F
    andalso Word8Vector.sub (v, off + 1) = 0wx67
    andalso Word8Vector.sub (v, off + 2) = 0wx67
    andalso Word8Vector.sub (v, off + 3) = 0wx53

  fun isOgg (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 4 andalso isCaptureAt (v, 0)

  fun subVec (v, s, len) =
    if len <= 0 then emptyVec
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun computePageCrc (v : Word8Vector.vector, start : int, pageLen : int) : Word32.word =
    let
      (* Ogg CRC-32 computed over entire page with bytes 22..25 zeroed *)
      val c1 = Crc32Ogg.updateSlice (Crc32Ogg.init, Word8VectorSlice.slice (v, start, SOME 22))
      val c2 = Crc32Ogg.update (c1, zero4)
    in
      Crc32Ogg.finish
        (Crc32Ogg.updateSlice (c2, Word8VectorSlice.slice (v, start + 26, SOME (pageLen - 26))))
    end

  fun sumSegLens (v : Word8Vector.vector, segOff : int, nSegs : int) : int =
    let
      fun lp (i, acc) =
        if i >= nSegs then acc
        else lp (i + 1, acc + Word8.toInt (Word8Vector.sub (v, segOff + i)))
    in lp (0, 0) end

  fun sliceSegs (v : Word8Vector.vector, segOff : int, nSegs : int, bodyOff : int) : Word8Vector.vector list =
    let
      fun lp (i, cur, acc) =
        if i >= nSegs then List.rev acc
        else
          let val l = Word8.toInt (Word8Vector.sub (v, segOff + i))
          in lp (i + 1, cur + l, subVec (v, cur, l) :: acc) end
    in lp (0, bodyOff, []) end

  fun buildPage (v : Word8Vector.vector, off : int, nSegs : int) : page =
    let
      val flagByte = Word8Vector.sub (v, off + 5)
      val gran = Binary.getI64LE (v, off + 6)
      val ser = Binary.getU32LE (v, off + 14)
      val pseq = Binary.getU32LE (v, off + 18)
      val segs = sliceSegs (v, off + 27, nSegs, off + 27 + nSegs)
    in
      {
        continued = Word8.andb (flagByte, 0w1) <> 0w0,
        bos = Word8.andb (flagByte, 0w2) <> 0w0,
        eos = Word8.andb (flagByte, 0w4) <> 0w0,
        granulePos = gran,
        serial = ser,
        pageSeq = pseq,
        segments = segs
      }
    end

  fun foldPagesStrict (lim : limits, v : Word8Vector.vector, initAcc : 'a, f : page * 'a -> 'a) : 'a =
    let
      val n = Word8Vector.length v
      val maxP = #maxPages lim
      val checkCrc = #verifyCrc lim
      fun lp (off, cnt, acc) =
        if off >= n then acc
        else if cnt >= maxP then fail (LimitExceeded, SOME off, "Ogg page count exceeds maxPages")
        else if n - off < 27 then fail (TruncatedData, SOME off, "truncated Ogg page header")
        else if not (isCaptureAt (v, off)) then
          fail (InvalidCapture, SOME off, "expected 'OggS' capture pattern")
        else if Word8Vector.sub (v, off + 4) <> 0w0 then
          fail (InvalidCapture, SOME (off + 4), "unsupported Ogg structure version")
        else
          let
            val nSegs = Word8.toInt (Word8Vector.sub (v, off + 26))
            val () =
              if n - off - 27 < nSegs then fail (TruncatedData, SOME off, "truncated Ogg lacing table")
              else ()
            val bodyLen = sumSegLens (v, off + 27, nSegs)
            val pageLen = 27 + nSegs + bodyLen
            val () =
              if n - off < pageLen then fail (TruncatedData, SOME off, "truncated Ogg page body")
              else ()
            val () =
              if checkCrc then
                let
                  val storedCrc = Binary.getU32LE (v, off + 22)
                  val calc = computePageCrc (v, off, pageLen)
                in
                  if calc <> storedCrc then fail (BadCrc, SOME (off + 22), "Ogg page CRC-32 mismatch")
                  else ()
                end
              else ()
            val pg = buildPage (v, off, nSegs)
          in lp (off + pageLen, cnt + 1, f (pg, acc)) end
    in lp (0, 0, initAcc) end

  fun foldPagesSync (lim : limits, v : Word8Vector.vector, initAcc : 'a, f : page * 'a -> 'a) : 'a =
    let
      val n = Word8Vector.length v
      val maxP = #maxPages lim
      val checkCrc = #verifyCrc lim
      fun lp (off, cnt, acc) =
        if n - off < 27 then acc
        else if not (isCaptureAt (v, off)) orelse Word8Vector.sub (v, off + 4) <> 0w0 then
          lp (off + 1, cnt, acc)
        else
          let
            val nSegs = Word8.toInt (Word8Vector.sub (v, off + 26))
          in
            if n - off - 27 < nSegs then lp (off + 1, cnt, acc)
            else
              let
                val bodyLen = sumSegLens (v, off + 27, nSegs)
                val pageLen = 27 + nSegs + bodyLen
              in
                if n - off < pageLen then lp (off + 1, cnt, acc)
                else if checkCrc andalso computePageCrc (v, off, pageLen) <> Binary.getU32LE (v, off + 22) then
                  lp (off + 1, cnt, acc)
                else if cnt >= maxP then
                  fail (LimitExceeded, SOME off, "Ogg page count exceeds maxPages")
                else
                  let val pg = buildPage (v, off, nSegs)
                  in lp (off + pageLen, cnt + 1, f (pg, acc)) end
              end
          end
    in lp (0, 0, initAcc) end

  fun decodePages (lim : limits) (v : Word8Vector.vector) : page list =
    List.rev (foldPagesStrict (lim, v, [], op ::))

  fun syncPages (lim : limits) (v : Word8Vector.vector) : page list =
    List.rev (foldPagesSync (lim, v, [], op ::))

  fun encodePage ({continued, bos, eos, granulePos, serial, pageSeq, segments} : page) : Word8Vector.vector =
    let
      fun checkSegs ([], nS, bLen) = (nS, bLen)
        | checkSegs (s :: rest, nS, bLen) =
            let
              val () =
                if nS >= 255 then fail (LimitExceeded, NONE, "Ogg page cannot hold more than 255 segments")
                else ()
              val l = Word8Vector.length s
              val () =
                if l > 255 then fail (LimitExceeded, NONE, "Ogg segment exceeds 255 bytes")
                else ()
            in checkSegs (rest, nS + 1, bLen + l) end
      val (nSegs, bodyLen) = checkSegs (segments, 0, 0)
      val pageLen = 27 + nSegs + bodyLen
      val arr = Word8Array.array (pageLen, 0w0)
      val flags =
        Word8.fromInt
          ((if continued then 1 else 0) + (if bos then 2 else 0) + (if eos then 4 else 0))
      val () = (
        Word8Array.update (arr, 0, 0wx4F);
        Word8Array.update (arr, 1, 0wx67);
        Word8Array.update (arr, 2, 0wx67);
        Word8Array.update (arr, 3, 0wx53);
        Word8Array.update (arr, 4, 0w0);
        Word8Array.update (arr, 5, flags);
        Binary.setI64LE (arr, 6, granulePos);
        Binary.setU32LE (arr, 14, serial);
        Binary.setU32LE (arr, 18, pageSeq);
        Word8Array.update (arr, 26, Word8.fromInt nSegs)
      )
      fun writeSegs ([], _, _) = ()
        | writeSegs (s :: rest, segIdx, bodyOff) =
            let val l = Word8Vector.length s
            in
              Word8Array.update (arr, segIdx, Word8.fromInt l);
              if l > 0 then Word8Array.copyVec {src = s, dst = arr, di = bodyOff} else ();
              writeSegs (rest, segIdx + 1, bodyOff + l)
            end
      val () = writeSegs (segments, 27, 27 + nSegs)
      val crc = Crc32Ogg.finish (Crc32Ogg.updateArraySlice (Crc32Ogg.init, Word8ArraySlice.full arr))
      val () = Binary.setU32LE (arr, 22, crc)
    in Word8Array.vector arr end

  fun findLastTerm (segs : Word8Vector.vector list) : int =
    let
      fun lp (_, [], last) = last
        | lp (i, s :: rest, last) =
            lp (i + 1, rest, if Word8Vector.length s < 255 then i else last)
    in lp (0, segs, ~1) end

  fun decodePacketsWith
      (folder : limits * Word8Vector.vector * unit * (page * unit -> unit) -> unit)
      (lim : limits)
      (v : Word8Vector.vector) : packet list =
    let
      val maxB = #maxPacketBytes lim
      val outRev = ref ([] : packet list)
      type stream_buf = {
        serial : Word32.word,
        chunks : Word8Vector.vector list ref,
        bytes : int ref,
        bos : bool ref,
        skipping : bool ref,
        lastSeq : Word32.word option ref
      }
      val bucketsRef = ref (Array.array (16, [] : stream_buf list))
      val countRef = ref 0

      fun bucketIdx (ser : Word32.word, cap : int) : int =
        let
          val h = Word32.xorb (ser, Word32.>> (ser, 0w16))
          val mask = Word32.fromInt (cap - 1)
        in Word32.toInt (Word32.andb (h, mask)) end

      fun rehash () =
        let
          val oldB = !bucketsRef
          val oldCap = Array.length oldB
        in
          if oldCap >= 1048576 then ()
          else
            let
              val newCap = oldCap * 2
              val newB = Array.array (newCap, [] : stream_buf list)
              fun ins (s : stream_buf) =
                let val idx = bucketIdx (#serial s, newCap)
                in Array.update (newB, idx, s :: Array.sub (newB, idx)) end
            in
              Array.app (List.app ins) oldB;
              bucketsRef := newB
            end
        end

      fun getStream (ser : Word32.word) : stream_buf =
        let
          val b = !bucketsRef
          val idx = bucketIdx (ser, Array.length b)
        in
          case List.find (fn s => #serial s = ser) (Array.sub (b, idx)) of
            SOME s => s
          | NONE =>
              let
                val () = if !countRef * 2 >= Array.length b then rehash () else ()
                val b' = !bucketsRef
                val idx' = bucketIdx (ser, Array.length b')
                val s : stream_buf = {
                  serial = ser,
                  chunks = ref [],
                  bytes = ref 0,
                  bos = ref false,
                  skipping = ref false,
                  lastSeq = ref NONE
                }
              in
                Array.update (b', idx', s :: Array.sub (b', idx'));
                countRef := !countRef + 1;
                s
              end
        end

      fun flushPacket (st : stream_buf, gran, eos) =
        let
          val pkt : packet = {
            serial = #serial st,
            granulePos = gran,
            bos = !(#bos st),
            eos = eos,
            data = Word8Vector.concat (List.rev (!(#chunks st)))
          }
        in
          outRev := pkt :: !outRev;
          #chunks st := [];
          #bytes st := 0;
          #bos st := false
        end

      fun processPage (pg : page, ()) =
        let
          val st = getStream (#serial pg)
          val chunks = #chunks st
          val bytes = #bytes st
          val bos = #bos st
          val skipping = #skipping st
          val lastSeq = #lastSeq st
          val seqGap =
            case !lastSeq of
              NONE => false
            | SOME prev => #pageSeq pg <> Word32.+ (prev, 0w1)
          val () = lastSeq := SOME (#pageSeq pg)
          val () =
            if #continued pg then
              if !skipping then ()
              else if null (!chunks) orelse seqGap then
                (chunks := []; bytes := 0; bos := false; skipping := true)
              else ()
            else
              (chunks := []; bytes := 0; bos := false; skipping := false)
          val lastTerm = findLastTerm (#segments pg)
          fun procSegs (_, []) = ()
            | procSegs (idx, seg :: rest) =
                let val l = Word8Vector.length seg
                in
                  if !skipping then
                    (if l < 255 then skipping := false else ();
                     procSegs (idx + 1, rest))
                  else
                    let
                      val () =
                        if null (!chunks) andalso idx = 0 andalso #bos pg then bos := true
                        else ()
                      val () =
                        if l > maxB - !bytes then fail (LimitExceeded, NONE, "Ogg packet exceeds maxPacketBytes")
                        else bytes := !bytes + l
                      val () = chunks := seg :: !chunks
                    in
                      if l < 255 then
                        let
                          val pktGran = if idx = lastTerm then #granulePos pg else negOne
                          val pktEos = #eos pg andalso null rest
                        in
                          flushPacket (st, pktGran, pktEos);
                          procSegs (idx + 1, rest)
                        end
                      else procSegs (idx + 1, rest)
                    end
                end
        in procSegs (0, #segments pg) end

      val () = folder (lim, v, (), processPage)
    in List.rev (!outRev) end

  fun decodePackets (lim : limits) (v : Word8Vector.vector) : packet list =
    decodePacketsWith foldPagesStrict lim v

  fun syncPackets (lim : limits) (v : Word8Vector.vector) : packet list =
    decodePacketsWith foldPagesSync lim v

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

  fun splitAt (k : int, xs : 'a list) : 'a list * 'a list =
    let
      fun lp (0, rest, acc) = (List.rev acc, rest)
        | lp (_, [], acc) = (List.rev acc, [])
        | lp (n, x :: rest, acc) = lp (n - 1, rest, x :: acc)
    in lp (k, xs, []) end

  fun encodePackets {serial : Word32.word, packets : (IntInf.int * Word8Vector.vector) list} : Word8Vector.vector =
    let
      val nPkts = length packets
      val pagesBuf = ByteBuf.new 512
      val seqRef = ref (0w0 : Word32.word)

      fun emitPkt (idx, (gran, data)) =
        let
          val isFirstPkt = (idx = 0)
          val isLastPkt = (idx = nPkts - 1)
          val allSegs = segmentPacket data
          fun emitChunks (segs, isCont) =
            let
              val (here, rest) = splitAt (255, segs)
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

  fun isValidFieldName (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else
          let val c = Char.ord (String.sub (s, i))
          in c >= 0x20 andalso c <= 0x7D andalso c <> 0x3D andalso lp (i + 1) end
    in n > 0 andalso lp 0 end

  fun splitComment (off : int, s : string) : string * string =
    let
      val n = String.size s
      fun find i = if i >= n then ~1 else if String.sub (s, i) = #"=" then i else find (i + 1)
      val k = find 0
    in
      if k <= 0 then
        fail (InvalidComment, SOME off, "Vorbis comment missing '=' or empty field name")
      else
        let val key = String.substring (s, 0, k)
        in
          if not (isValidFieldName key) then
            fail (InvalidComment, SOME off, "invalid character in Vorbis comment field name")
          else (key, String.substring (s, k + 1, n - k - 1))
        end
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
        else if n - off < 4 then fail (TruncatedData, SOME off, "truncated Vorbis comment entry length")
        else
          let
            val elen =
              case Binary.u32ToInt (Binary.getU32LE (v, off)) of
                SOME k => if k < 0 orelse k > n - off - 4 then fail (TruncatedData, SOME off, "truncated Vorbis comment entry") else k
              | NONE => fail (InvalidComment, SOME off, "Vorbis comment entry length overflow")
            val entry = Byte.bytesToString (subVec (v, off + 4, elen))
            val () = if not (Utf8.isValid entry) then fail (InvalidComment, SOME (off + 4), "invalid UTF-8 in Vorbis comment") else ()
          in lp (i + 1, off + 4 + elen, splitComment (off + 4, entry) :: acc) end
    in {vendor = vendor, comments = lp (0, cntOff + 4, [])} end

  fun encodeVorbisComment ({vendor, comments} : vorbis_comment) : Word8Vector.vector =
    let
      val () =
        if not (Utf8.isValid vendor) then
          fail (InvalidComment, NONE, "invalid UTF-8 in Vorbis vendor string")
        else ()
      val vBytes = Byte.stringToBytes vendor
      val initCap = Int.min (65536, 8 + Word8Vector.length vBytes)
      val buf = ByteBuf.new initCap
      val () = (
        ByteBuf.pushU32LE (buf, Word32.fromInt (Word8Vector.length vBytes));
        ByteBuf.pushBytes (buf, vBytes);
        ByteBuf.pushU32LE (buf, Word32.fromInt (length comments));
        List.app (fn (k, vl) =>
          let
            val () =
              if not (isValidFieldName k) then
                fail (InvalidComment, NONE, "invalid Vorbis comment field name")
              else if not (Utf8.isValid vl) then
                fail (InvalidComment, NONE, "invalid UTF-8 in Vorbis comment value")
              else ()
            val eb = Byte.stringToBytes (k ^ "=" ^ vl)
          in
            ByteBuf.pushU32LE (buf, Word32.fromInt (Word8Vector.length eb));
            ByteBuf.pushBytes (buf, eb)
          end) comments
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
