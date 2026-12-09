(* RFC 1952 GZIP single-member and multi-member compression and decompression.

   Implements: GZIP *)
structure Gzip : GZIP =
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

  fun decompressWithHeader maxOut v =
    let
      val () =
        case maxOut of
          SOME m =>
            if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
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
            Deflate.decompressSlice remLimit (Word8VectorSlice.slice (v, payloadStart, NONE))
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
              SOME m => SOME (m - Word8Vector.length chunk)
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

  fun decompressWithLimit maxOut v =
    #data (decompressWithHeader maxOut v)

  fun decompress v =
    decompressWithLimit (SOME Deflate.defaultMaxOutput) v
end
