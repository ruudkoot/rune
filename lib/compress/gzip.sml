(* RFC 1952 GZIP single-member and multi-member compression and decompression.

   Implements: GZIP *)
structure Gzip :> GZIP =
struct
  type header = {
    mtime : Word32.word,
    os : Word8.word,
    filename : string option,
    comment : string option,
    extra : Word8Vector.vector option
  }

  val defaultHeader : header = {
    mtime = 0w0,
    os = 0w255,
    filename = NONE,
    comment = NONE,
    extra = NONE
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun isGzip v =
    Word8Vector.length v >= 2 andalso
    Word8Vector.sub (v, 0) = 0wx1F andalso
    Word8Vector.sub (v, 1) = 0wx8B

  fun hasNul s =
    let
      val n = String.size s
      fun go i =
        if i >= n then false
        else if String.sub (s, i) = #"\000" then true
        else go (i + 1)
    in
      go 0
    end

  fun compressWithHeader (level, hdr : header) data =
    let
      val flgExtra = if Option.isSome (#extra hdr) then 4 else 0
      val flgName = if Option.isSome (#filename hdr) then 8 else 0
      val flgComment = if Option.isSome (#comment hdr) then 16 else 0
      val flg = flgExtra + flgName + flgComment
      val xfl =
        case level of
          Deflate.Best => 0w2 : Word8.word
        | Deflate.Fast => 0w4
        | Deflate.Store => 0w4
        | Deflate.Default => 0w0

      val () =
        case #extra hdr of
          NONE => ()
        | SOME ex =>
            if Word8Vector.length ex > 65535 then
              fail ("GZIP-HEADER", "gzip extra field exceeds 65535 bytes", 0)
            else ()
      val () =
        case #filename hdr of
          NONE => ()
        | SOME s =>
            if hasNul s then fail ("GZIP-HEADER", "gzip filename contains NUL byte", 0)
            else ()
      val () =
        case #comment hdr of
          NONE => ()
        | SOME s =>
            if hasNul s then fail ("GZIP-HEADER", "gzip comment contains NUL byte", 0)
            else ()

      val body = Deflate.compress level data
      val out = ByteBuf.new (Word8Vector.length body + 32)
    in
      ByteBuf.pushByte (out, 0wx1F);
      ByteBuf.pushByte (out, 0wx8B);
      ByteBuf.pushByte (out, 0wx08);
      ByteBuf.pushIntByte (out, flg);
      ByteBuf.pushU32LE (out, #mtime hdr);
      ByteBuf.pushByte (out, xfl);
      ByteBuf.pushByte (out, #os hdr);
      (case #extra hdr of
         NONE => ()
       | SOME ex => (ByteBuf.pushU16LE (out, Word8Vector.length ex); ByteBuf.pushBytes (out, ex)));
      (case #filename hdr of
         NONE => ()
       | SOME s => (ByteBuf.pushString (out, s); ByteBuf.pushByte (out, 0w0)));
      (case #comment hdr of
         NONE => ()
       | SOME s => (ByteBuf.pushString (out, s); ByteBuf.pushByte (out, 0w0)));
      ByteBuf.pushBytes (out, body);
      ByteBuf.pushU32LE (out, Crc32.compute data);
      ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length data));
      ByteBuf.toVector out
    end

  fun compress level data =
    compressWithHeader (level, defaultHeader) data

  fun decompressWithHeaderInf (maxOut : IntInf.int option) v =
    let
      val () =
        case maxOut of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()

      val totalLen = Word8Vector.length v
      val () =
        if totalLen < 10 then
          fail ("TRUNCATED", "truncated gzip header", 0)
        else ()

      fun findNul (i, what) =
        if i >= totalLen then
          fail ("TRUNCATED", "unterminated gzip " ^ what, i)
        else if Word8Vector.sub (v, i) = 0w0 then
          i
        else
          findNul (i + 1, what)

      fun decodeMember (memberStart, remLimit) =
        let
          val () =
            if memberStart + 10 > totalLen then
              fail ("TRUNCATED", "truncated gzip member header", memberStart)
            else ()
          val id1 = Word8Vector.sub (v, memberStart)
          val id2 = Word8Vector.sub (v, memberStart + 1)
          val () =
            if id1 <> 0wx1F orelse id2 <> 0wx8B then
              fail ("GZIP-MAGIC", "invalid gzip magic bytes", memberStart)
            else ()
          val cm = Word8Vector.sub (v, memberStart + 2)
          val () =
            if cm <> 0wx08 then
              fail ("GZIP-HEADER", "unsupported gzip compression method", memberStart + 2)
            else ()
          val flg = Word8.toInt (Word8Vector.sub (v, memberStart + 3))
          val () =
            if flg div 32 <> 0 then
              fail ("GZIP-HEADER", "reserved gzip header flags set", memberStart + 3)
            else ()
          val mtime = Binary.getU32LE (v, memberStart + 4)
          val os = Word8Vector.sub (v, memberStart + 9)
          val hasHcrc = ((flg div 2) mod 2) = 1
          val hasExtra = ((flg div 4) mod 2) = 1
          val hasName = ((flg div 8) mod 2) = 1
          val hasComment = ((flg div 16) mod 2) = 1

          val cur = ref (memberStart + 10)
          val extraOpt =
            if hasExtra then
              if !cur + 2 > totalLen then
                fail ("TRUNCATED", "truncated gzip FEXTRA length", !cur)
              else
                let
                  val xlen = Binary.getU16LE (v, !cur)
                  val dataStart = !cur + 2
                in
                  if dataStart + xlen > totalLen then
                    fail ("TRUNCATED", "truncated gzip FEXTRA data", dataStart)
                  else
                    let
                      val ex = Word8VectorSlice.vector (Word8VectorSlice.slice (v, dataStart, SOME xlen))
                    in
                      cur := dataStart + xlen;
                      SOME ex
                    end
                end
            else NONE

          val nameOpt =
            if hasName then
              let
                val start = !cur
                val nul = findNul (start, "FNAME")
                val s = Byte.unpackStringVec (Word8VectorSlice.slice (v, start, SOME (nul - start)))
              in
                cur := nul + 1;
                SOME s
              end
            else NONE

          val commentOpt =
            if hasComment then
              let
                val start = !cur
                val nul = findNul (start, "FCOMMENT")
                val s = Byte.unpackStringVec (Word8VectorSlice.slice (v, start, SOME (nul - start)))
              in
                cur := nul + 1;
                SOME s
              end
            else NONE

          val () =
            if hasHcrc then
              if !cur + 2 > totalLen then
                fail ("TRUNCATED", "truncated gzip FHCRC", !cur)
              else
                let
                  val hcrcExpected = Binary.getU16LE (v, !cur)
                  val hdrCrc32 =
                    Crc32.finish (Crc32.updateSlice (
                      Crc32.init,
                      Word8VectorSlice.slice (v, memberStart, SOME (!cur - memberStart))))
                  val hcrcActual = Word32.toInt (Word32.andb (hdrCrc32, 0wxFFFF))
                in
                  if hcrcActual <> hcrcExpected then
                    fail ("GZIP-FHCRC", "gzip header CRC16 mismatch", !cur)
                  else
                    cur := !cur + 2
                end
            else ()

          val payloadStart = !cur
          val {data, consumed} =
            Deflate.decompressSliceWith remLimit (Word8VectorSlice.slice (v, payloadStart, NONE))
            handle Deflate.CompressError {code, message, byteOffset} =>
              fail (code, message, payloadStart + byteOffset)

          val trlPos = payloadStart + consumed
          val () =
            if trlPos + 8 > totalLen then
              fail ("TRUNCATED", "truncated gzip trailer", trlPos)
            else ()
          val expectedCrc = Binary.getU32LE (v, trlPos)
          val expectedIsize = Binary.getU32LE (v, trlPos + 4)
          val actualCrc = Crc32.compute data
          val () =
            if actualCrc <> expectedCrc then
              fail ("GZIP-CRC", "gzip CRC-32 mismatch", trlPos)
            else ()
          val actualIsize = Word32.fromInt (Word8Vector.length data)
          val () =
            if actualIsize <> expectedIsize then
              fail ("GZIP-ISIZE", "gzip ISIZE mismatch", trlPos + 4)
            else ()
          val hdr : header = {
            mtime = mtime,
            os = os,
            filename = nameOpt,
            comment = commentOpt,
            extra = extraOpt
          }
        in
          (hdr, data, trlPos + 8)
        end

      fun decodeAll (pos, remLimit, firstHdr, acc) =
        let
          val (hdr, chunk, nextPos) = decodeMember (pos, remLimit)
          val firstHdr' =
            case firstHdr of
              SOME h => SOME h
            | NONE => SOME hdr
          val remLimit' =
            case remLimit of
              SOME m => SOME (IntInf.- (m, IntInf.fromInt (Word8Vector.length chunk)))
            | NONE => NONE
          val acc' = chunk :: acc
        in
          if nextPos >= totalLen then
            let
              val fullData =
                case acc' of
                  [only] => only
                | _ => Word8Vector.concat (List.rev acc')
            in
              {header = Option.valOf firstHdr', data = fullData}
            end
          else
            decodeAll (nextPos, remLimit', firstHdr', acc')
        end
    in
      decodeAll (0, maxOut, NONE, [])
    end

  fun decompressWithHeader maxOut v =
    case maxOut of
      NONE => decompressWithHeaderInf NONE v
    | SOME m =>
        if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
        else decompressWithHeaderInf (SOME (IntInf.fromInt m)) v

  fun decompressWith maxOut v =
    #data (decompressWithHeaderInf maxOut v)

  fun decompressWithLimit maxOut v =
    #data (decompressWithHeader maxOut v)

  fun decompress v =
    decompressWith (SOME (IntInf.fromInt Deflate.defaultMaxOutput)) v

  (* ---- Constant-Memory Streaming GZIP ---- *)

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  datatype inf_phase =
      BetweenMembers
    | HdrFixed
    | HdrExtraLen
    | HdrExtraBody
    | HdrName
    | HdrComment
    | HdrCrc16
    | Body of DeflateStream.inflater
    | Trailer
    | Failed of {code : string, message : string, byteOffset : int}

  type inflater = {
    maxOutput : IntInf.int option,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    memberCount : int ref,
    phase : inf_phase ref,
    buf : Word8Array.array,
    bufLen : int ref,
    flg : int ref,
    extraRem : int ref,
    hdrCrc : Word32.word ref,
    memberCrc : Word32.word ref,
    memberIsize : Word32.word ref
  }

  fun newInflater {maxOutput} : inflater =
    let
      val () =
        case maxOutput of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()
    in
      {maxOutput = maxOutput,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       memberCount = ref 0,
       phase = ref HdrFixed,
       buf = Word8Array.array (10, 0w0),
       bufLen = ref 0,
       flg = ref 0,
       extraRem = ref 0,
       hdrCrc = ref Crc32.init,
       memberCrc = ref Crc32.init,
       memberIsize = ref 0w0}
    end

  val readU16LEArr = Binary.getU16LEArr
  val readU32LEArr = Binary.getU32LEArr

  fun clampOff (t : IntInf.int) : int =
    if IntInf.< (t, 0) then 0
    else
      case Int.maxInt of
        SOME m => if IntInf.> (t, IntInf.fromInt m) then m else IntInf.toInt t
      | NONE => IntInf.toInt t

  fun infOffset (inf : inflater) : int =
    clampOff (!(#totalIn inf))

  fun startBody (inf : inflater) : unit =
    let
      val remLim =
        case #maxOutput inf of
          NONE => NONE
        | SOME m => SOME (IntInf.- (m, !(#totalOut inf)))
      val d = DeflateStream.newInflater {maxOutput = remLim, deflate64 = false}
    in
      #memberCrc inf := Crc32.init;
      #memberIsize inf := 0w0;
      #phase inf := Body d
    end

  fun advanceHeaderStage (inf : inflater, fromStage : int) : unit =
    let
      val f = !(#flg inf)
      val hasHcrc = ((f div 2) mod 2) = 1
      val hasExtra = ((f div 4) mod 2) = 1
      val hasName = ((f div 8) mod 2) = 1
      val hasComment = ((f div 16) mod 2) = 1
    in
      if fromStage < 1 andalso hasExtra then
        (#bufLen inf := 0; #phase inf := HdrExtraLen)
      else if fromStage < 2 andalso hasName then
        #phase inf := HdrName
      else if fromStage < 3 andalso hasComment then
        #phase inf := HdrComment
      else if fromStage < 4 andalso hasHcrc then
        (#bufLen inf := 0; #phase inf := HdrCrc16)
      else
        startBody inf
    end

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit)
      : {consumed : int, finished : bool} =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
      val stop = start + len

      fun failInf (code, msg, off) =
        (#phase inf := Failed {code = code, message = msg, byteOffset = off};
         fail (code, msg, off))

      val fromEmitErr = ref false

      fun emitWrap outSl =
        let
          val outLen = Word8VectorSlice.length outSl
        in
          if outLen > 0 then
            let
              val nextOut = IntInf.+ (!(#totalOut inf), IntInf.fromInt outLen)
              val () =
                case #maxOutput inf of
                  SOME m =>
                    if IntInf.> (nextOut, m) then
                      (fromEmitErr := true;
                       failInf ("OUTPUT-LIMIT", "gzip output exceeds maxOutput limit", infOffset inf))
                    else ()
                | NONE => ()
            in
              #totalOut inf := nextOut;
              #memberCrc inf := Crc32.updateSlice (!(#memberCrc inf), outSl);
              #memberIsize inf := Word32.+ (!(#memberIsize inf), Word32.fromInt outLen);
              emit outSl
            end
          else ()
        end

      fun step i =
        case !(#phase inf) of
          Failed {code, message, byteOffset} => fail (code, message, byteOffset)
        | _ =>
          if i >= stop then i
          else
            case !(#phase inf) of
              Failed {code, message, byteOffset} => fail (code, message, byteOffset)
            | BetweenMembers =>
              (#bufLen inf := 0;
               #hdrCrc inf := Crc32.init;
               #phase inf := HdrFixed;
               step i)
          | HdrFixed =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #hdrCrc inf := Crc32.updateByte (!(#hdrCrc inf), b)
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = 10 then
                  let
                    val buf = #buf inf
                    val id1 = Word8Array.sub (buf, 0)
                    val id2 = Word8Array.sub (buf, 1)
                    val cm = Word8Array.sub (buf, 2)
                    val flg = Word8.toInt (Word8Array.sub (buf, 3))
                    val () =
                      if id1 <> 0wx1F orelse id2 <> 0wx8B then
                        failInf ("GZIP-MAGIC", "invalid gzip magic bytes", Int.max (0, infOffset inf - 10))
                      else if cm <> 0wx08 then
                        failInf ("GZIP-HEADER", "unsupported gzip compression method", Int.max (0, infOffset inf - 8))
                      else if flg div 32 <> 0 then
                        failInf ("GZIP-HEADER", "reserved gzip header flags set", Int.max (0, infOffset inf - 7))
                      else ()
                  in
                    #flg inf := flg;
                    advanceHeaderStage (inf, 0);
                    step (i + 1)
                  end
                else
                  step (i + 1)
              end
          | HdrExtraLen =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #hdrCrc inf := Crc32.updateByte (!(#hdrCrc inf), b)
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = 2 then
                  let val xlen = readU16LEArr (#buf inf, 0)
                  in
                    if xlen = 0 then advanceHeaderStage (inf, 1)
                    else (#extraRem inf := xlen; #phase inf := HdrExtraBody);
                    step (i + 1)
                  end
                else step (i + 1)
              end
          | HdrExtraBody =>
              let
                val rem = !(#extraRem inf)
                val take = Int.min (rem, stop - i)
                val sub = Word8VectorSlice.slice (vec, i, SOME take)
              in
                #hdrCrc inf := Crc32.updateSlice (!(#hdrCrc inf), sub);
                #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt take);
                #extraRem inf := rem - take;
                if rem - take = 0 then advanceHeaderStage (inf, 1) else ();
                step (i + take)
              end
          | HdrName =>
              let
                val b = Word8Vector.sub (vec, i)
              in
                #hdrCrc inf := Crc32.updateByte (!(#hdrCrc inf), b);
                #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1);
                if b = 0w0 then advanceHeaderStage (inf, 2) else ();
                step (i + 1)
              end
          | HdrComment =>
              let
                val b = Word8Vector.sub (vec, i)
              in
                #hdrCrc inf := Crc32.updateByte (!(#hdrCrc inf), b);
                #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1);
                if b = 0w0 then advanceHeaderStage (inf, 3) else ();
                step (i + 1)
              end
          | HdrCrc16 =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = 2 then
                  let
                    val expected = readU16LEArr (#buf inf, 0)
                    val actual = Word32.toInt (Word32.andb (Crc32.finish (!(#hdrCrc inf)), 0wxFFFF))
                  in
                    if actual <> expected then
                      failInf ("GZIP-FHCRC", "gzip header CRC16 mismatch", Int.max (0, infOffset inf - 2))
                    else
                      (advanceHeaderStage (inf, 4); step (i + 1))
                  end
                else step (i + 1)
              end
          | Body defInf =>
              let
                val () = fromEmitErr := false
                val remSl = Word8VectorSlice.slice (vec, i, SOME (stop - i))
                val {consumed, finished} =
                  DeflateStream.inflateInto (defInf, remSl, emitWrap)
                  handle Deflate.CompressError {code, message, byteOffset} =>
                    if !fromEmitErr then
                      failInf (code, message, byteOffset)
                    else
                      failInf (code, message, clampOff (IntInf.+ (!(#totalIn inf), IntInf.fromInt byteOffset)))
              in
                #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt consumed);
                if finished then
                  (#bufLen inf := 0;
                   #phase inf := Trailer;
                   step (i + consumed))
                else if consumed = 0 then i
                else step (i + consumed)
              end
          | Trailer =>
              let
                val b = Word8Vector.sub (vec, i)
                val bl = !(#bufLen inf)
                val () = Word8Array.update (#buf inf, bl, b)
                val () = #bufLen inf := bl + 1
                val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt 1)
              in
                if bl + 1 = 8 then
                  let
                    val expectedCrc = readU32LEArr (#buf inf, 0)
                    val expectedIsize = readU32LEArr (#buf inf, 4)
                    val actualCrc = Crc32.finish (!(#memberCrc inf))
                    val actualIsize = !(#memberIsize inf)
                  in
                    if actualCrc <> expectedCrc then
                      failInf ("GZIP-CRC", "gzip CRC-32 mismatch", Int.max (0, infOffset inf - 8))
                    else if actualIsize <> expectedIsize then
                      failInf ("GZIP-ISIZE", "gzip ISIZE mismatch", Int.max (0, infOffset inf - 4))
                    else
                      (#memberCount inf := !(#memberCount inf) + 1;
                       #phase inf := BetweenMembers;
                       step (i + 1))
                  end
                else step (i + 1)
              end

      val endPos = step start
      val done =
        case !(#phase inf) of
          BetweenMembers => true
        | _ => false
    in
      {consumed = endPos - start, finished = done}
    end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice)
      : {out : Word8Vector.vector, consumed : int, finished : bool} =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit outSl =
        if Word8VectorSlice.length outSl > 0 then
          chunks := Word8VectorSlice.vector outSl :: !chunks
        else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) : unit =
    case !(#phase inf) of
      BetweenMembers => ()
    | Failed {code, message, byteOffset} => fail (code, message, byteOffset)
    | _ => fail ("TRUNCATED", "truncated gzip stream", infOffset inf)

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished =
       case !(#phase inf) of
         BetweenMembers => true
       | _ => false}

  type deflater = {
    def : DeflateStream.deflater,
    pendingHeader : Word8Vector.vector option ref,
    crc : Word32.word ref,
    isize : Word32.word ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun buildHeaderBytes (level : Deflate.level, hdr : header) : Word8Vector.vector =
    let
      val flgExtra = if Option.isSome (#extra hdr) then 4 else 0
      val flgName = if Option.isSome (#filename hdr) then 8 else 0
      val flgComment = if Option.isSome (#comment hdr) then 16 else 0
      val flg = flgExtra + flgName + flgComment
      val xfl =
        case level of
          Deflate.Best => 0w2 : Word8.word
        | Deflate.Fast => 0w4
        | Deflate.Store => 0w4
        | Deflate.Default => 0w0
      val () =
        case #extra hdr of
          NONE => ()
        | SOME ex =>
            if Word8Vector.length ex > 65535 then
              fail ("GZIP-HEADER", "gzip extra field exceeds 65535 bytes", 0)
            else ()
      val () =
        case #filename hdr of
          NONE => ()
        | SOME s =>
            if hasNul s then fail ("GZIP-HEADER", "gzip filename contains NUL byte", 0)
            else ()
      val () =
        case #comment hdr of
          NONE => ()
        | SOME s =>
            if hasNul s then fail ("GZIP-HEADER", "gzip comment contains NUL byte", 0)
            else ()
      val out = ByteBuf.new 32
    in
      ByteBuf.pushByte (out, 0wx1F);
      ByteBuf.pushByte (out, 0wx8B);
      ByteBuf.pushByte (out, 0wx08);
      ByteBuf.pushIntByte (out, flg);
      ByteBuf.pushU32LE (out, #mtime hdr);
      ByteBuf.pushByte (out, xfl);
      ByteBuf.pushByte (out, #os hdr);
      (case #extra hdr of
         NONE => ()
       | SOME ex => (ByteBuf.pushU16LE (out, Word8Vector.length ex); ByteBuf.pushBytes (out, ex)));
      (case #filename hdr of
         NONE => ()
       | SOME s => (ByteBuf.pushString (out, s); ByteBuf.pushByte (out, 0w0)));
      (case #comment hdr of
         NONE => ()
       | SOME s => (ByteBuf.pushString (out, s); ByteBuf.pushByte (out, 0w0)));
      ByteBuf.toVector out
    end

  fun newDeflaterWithHeader (level : Deflate.level, hdr : header) : deflater =
    let
      val hdrBytes = buildHeaderBytes (level, hdr)
    in
      {def = DeflateStream.newDeflater level,
       pendingHeader = ref (SOME hdrBytes),
       crc = ref Crc32.init,
       isize = ref 0w0,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       finished = ref false}
    end

  fun newDeflater level = newDeflaterWithHeader (level, defaultHeader)

  fun takePendingHeader (d : deflater) : Word8Vector.vector option =
    let val p = !(#pendingHeader d)
    in #pendingHeader d := NONE; p end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "gzip deflater already finished", 0)
    else
      let
        val n = Word8VectorSlice.length sl
        val () =
          if n > 0 then
            (#crc d := Crc32.updateSlice (!(#crc d), sl);
             #isize d := Word32.+ (!(#isize d), Word32.fromInt n);
             #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt n))
          else ()
        val body = DeflateStream.deflateChunk (#def d, sl)
        val out =
          case takePendingHeader d of
            NONE => body
          | SOME h =>
              if Word8Vector.length body = 0 then h
              else Word8Vector.concat [h, body]
      in
        #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out));
        out
      end

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("DEFLATE-FINISHED", "gzip deflater already finished", 0)
    else
      let
        val () = #finished d := true
        val tail = DeflateStream.finishDeflate (#def d)
        val trl = ByteBuf.new 8
        val () = ByteBuf.pushU32LE (trl, Crc32.finish (!(#crc d)))
        val () = ByteBuf.pushU32LE (trl, !(#isize d))
        val trlVec = ByteBuf.toVector trl
        val parts =
          (case takePendingHeader d of NONE => [] | SOME h => [h]) @
          (if Word8Vector.length tail = 0 then [] else [tail]) @
          [trlVec]
        val out = Word8Vector.concat parts
      in
        #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out));
        out
      end

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d),
     totalOut = !(#totalOut d),
     finished = !(#finished d)}
end
