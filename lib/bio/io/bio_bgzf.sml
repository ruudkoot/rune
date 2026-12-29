(* Pure-SML SAMv1 Blocked GNU Zip Format (BGZF) streaming and random-access
   codec, 64-bit virtual offsets, `.gzi` index I/O, and transparent auto reader. *)

(* Implements: BIO_BGZF *)
structure BioBgzf :> BIO_BGZF =
struct
  type voffset = Word64.word

  datatype stream_kind =
      Plain
    | Gzip
    | Bgzf

  type gzi_entry = {
    compressedOffset : IntInf.int,
    uncompressedOffset : IntInf.int
  }

  type gzi_index = {
    entries : gzi_entry vector
  }

  val maxBlockPayload : int = 65536
  val writerMaxBlock : int = 65280
  val maxCompressedBlock : int = 65536
  val bgzfWrapperBytes : int = 26

  val eofMarker : Word8Vector.vector =
    Word8Vector.fromList [
      0wx1F, 0wx8B, 0wx08, 0wx04,
      0wx00, 0wx00, 0wx00, 0wx00, 0wx00, 0wxFF,
      0wx06, 0wx00,
      0wx42, 0wx43, 0wx02, 0wx00, 0wx1B, 0wx00,
      0wx03, 0wx00,
      0wx00, 0wx00, 0wx00, 0wx00,
      0wx00, 0wx00, 0wx00, 0wx00
    ]

  (* ---- Error Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, off : IntInf.int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = off
    }

  fun wrapCompressError (off : IntInf.int option) (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | Deflate.CompressError {code, message, byteOffset} =>
        let
          val kind =
            if code = "OUTPUT-LIMIT" orelse code = "LZMA-DICT-LIMIT" then
              BioError.LimitExceeded
            else if code = "GZIP-CRC" orelse code = "GZIP-FHCRC"
                    orelse code = "CRC-MISMATCH" orelse code = "ADLER-MISMATCH" then
              BioError.Checksum
            else
              BioError.Codec
          val errOff =
            case off of
              SOME base => SOME (IntInf.+ (base, IntInf.fromInt byteOffset))
            | NONE => SOME (IntInf.fromInt byteOffset)
        in
          failBio (kind, code, message, errOff)
        end
    | ByteBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded", off)
    | ByteSink.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "SINK_CAPACITY_EXCEEDED", "sink capacity exceeded", off)
    | IO.Io {name, function, ...} =>
        failBio (BioError.Io, "IO_ERROR", "I/O failure in " ^ function ^ " on " ^ name, off)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "truncated or out-of-bounds buffer access", off)
    | ByteReader.Truncated {offset, wanted, remaining} =>
        failBio (BioError.Format, "TRUNCATED",
                 "truncated read at offset " ^ Int.toString offset ^
                 " (wanted " ^ Int.toString wanted ^ ", remaining " ^ Int.toString remaining ^ ")",
                 off)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow", off)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "vector or array size exceeded", off)
    | _ => raise exn

  (* ---- Virtual Offsets ---- *)

  val coffsetMax : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w48)

  fun makeVoffset {coffset : IntInf.int, uoffset : int} : voffset =
    if IntInf.< (coffset, IntInf.fromInt 0) orelse IntInf.>= (coffset, coffsetMax) then
      failBio (BioError.Coordinate, "INVALID_COFFSET",
               "BGZF compressed offset out of 48-bit range: " ^ IntInf.toString coffset,
               SOME coffset)
    else if uoffset < 0 orelse uoffset >= 65536 then
      failBio (BioError.Coordinate, "INVALID_UOFFSET",
               "BGZF uncompressed offset must be in 0..65535, got " ^ Int.toString uoffset,
               SOME coffset)
    else
      let
        val cw = Word64.fromLargeInt (IntInf.toLarge coffset)
        val uw = Word64.fromInt uoffset
      in
        Word64.orb (Word64.<< (cw, 0w16), uw)
      end

  fun voffsetFromWord64 (w : Word64.word) : voffset = w

  fun voffsetToWord64 (v : voffset) : Word64.word = v

  fun voffsetCoffset (v : voffset) : IntInf.int =
    IntInf.fromLarge (Word64.toLargeInt (Word64.>> (v, 0w16)))

  fun voffsetUoffset (v : voffset) : int =
    Word64.toInt (Word64.andb (v, 0wxFFFF : Word64.word))

  fun compareVoffset (a : voffset, b : voffset) : order =
    Word64.compare (a, b)

  (* ---- Header Inspection ---- *)

  fun hasBcSubfield (v : Word8Vector.vector, pos : int, limit : int) : bool =
    if pos + 4 > limit then false
    else
      let
        val si1 = Word8Vector.sub (v, pos)
        val si2 = Word8Vector.sub (v, pos + 1)
        val slen = Binary.getU16LE (v, pos + 2)
      in
        if si1 = 0wx42 andalso si2 = 0wx43 andalso slen = 2 andalso pos + 6 <= limit then
          true
        else if pos + 4 + slen > limit then
          false
        else
          hasBcSubfield (v, pos + 4 + slen, limit)
      end

  fun sniffKind (prefix : Word8Vector.vector) : stream_kind =
    let
      val n = Word8Vector.length prefix
    in
      if n < 2 then Plain
      else if Word8Vector.sub (prefix, 0) <> 0wx1F orelse Word8Vector.sub (prefix, 1) <> 0wx8B then
        Plain
      else if n < 12 then
        Gzip
      else
        let
          val cm = Word8Vector.sub (prefix, 2)
          val flg = Word8.toInt (Word8Vector.sub (prefix, 3))
          val hasExtra = ((flg div 4) mod 2) = 1
        in
          if cm = 0wx08 andalso hasExtra then
            let
              val xlen = Binary.getU16LE (prefix, 10)
              val limit = Int.min (n, 12 + xlen)
            in
              if hasBcSubfield (prefix, 12, limit) then Bgzf else Gzip
            end
          else
            Gzip
        end
    end

  (* ---- BGZF Block Compression & Decompression ---- *)

  fun buildBgzfBlock (level : Deflate.level, payload : Word8Vector.vector, deflated : Word8Vector.vector) : Word8Vector.vector =
    let
      val totalLen = bgzfWrapperBytes + Word8Vector.length deflated
      val bsize = totalLen - 1
      val crc = Crc32.compute payload
      val isize = Word32.fromInt (Word8Vector.length payload)
      val buf = ByteBuf.new totalLen
    in
      ByteBuf.pushByte (buf, 0wx1F);
      ByteBuf.pushByte (buf, 0wx8B);
      ByteBuf.pushByte (buf, 0wx08);
      ByteBuf.pushByte (buf, 0wx04);
      ByteBuf.pushU32LE (buf, 0w0 : Word32.word);
      ByteBuf.pushByte (buf, 0wx00);
      ByteBuf.pushByte (buf, 0wxFF);
      ByteBuf.pushU16LE (buf, 6);
      ByteBuf.pushByte (buf, 0wx42);
      ByteBuf.pushByte (buf, 0wx43);
      ByteBuf.pushU16LE (buf, 2);
      ByteBuf.pushU16LE (buf, bsize);
      ByteBuf.pushBytes (buf, deflated);
      ByteBuf.pushU32LE (buf, crc);
      ByteBuf.pushU32LE (buf, isize);
      ByteBuf.toVector buf
    end

  fun deflateStoredBlock (payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val len = Word8Vector.length payload
      val nlen = 65535 - len
      val buf = ByteBuf.new (5 + len)
    in
      ByteBuf.pushByte (buf, 0wx01);
      ByteBuf.pushU16LE (buf, len);
      ByteBuf.pushU16LE (buf, nlen);
      ByteBuf.pushBytes (buf, payload);
      ByteBuf.toVector buf
    end

  fun compressBlockPayload (level : Deflate.level, sub : Word8Vector.vector) : Word8Vector.vector =
    let
      val deflated = Deflate.compress level sub
        handle exn => wrapCompressError NONE exn
      val effDeflated =
        if bgzfWrapperBytes + Word8Vector.length deflated <= maxCompressedBlock then
          deflated
        else
          deflateStoredBlock sub
    in
      buildBgzfBlock (level, sub, effDeflated)
    end

  fun compressSliceToBlocks (level : Deflate.level, vec : Word8Vector.vector, start : int, len : int, acc : Word8Vector.vector list) : Word8Vector.vector list =
    if len <= 0 then acc
    else if len <= writerMaxBlock then
      let
        val sub = Word8VectorSlice.vector (Word8VectorSlice.slice (vec, start, SOME len))
      in
        compressBlockPayload (level, sub) :: acc
      end
    else
      let
        val mid = len div 2
        val acc1 = compressSliceToBlocks (level, vec, start, mid, acc)
      in
        compressSliceToBlocks (level, vec, start + mid, len - mid, acc1)
      end

  fun compress (level : Deflate.level) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length data
      fun loop (pos, acc) =
        if pos >= n then acc
        else
          let
            val take = Int.min (writerMaxBlock, n - pos)
            val acc' = compressSliceToBlocks (level, data, pos, take, acc)
          in
            loop (pos + take, acc')
          end
      val blocks = List.rev (eofMarker :: loop (0, []))
    in
      Word8Vector.concat blocks
    end

  fun parseBsizeFromExtra (vec : Word8Vector.vector, pos : int, limit : int, coff : IntInf.int) : int option =
    let
      fun scan (p : int, found : int option) : int option =
        if p = limit then found
        else if limit - p < 4 then
          failBio (BioError.Codec, "TRUNCATED_BGZF_EXTRA",
                   "truncated BGZF FEXTRA subfield header", SOME coff)
        else
          let
            val si1 = Word8Vector.sub (vec, p)
            val si2 = Word8Vector.sub (vec, p + 1)
            val slen = Binary.getU16LE (vec, p + 2)
          in
            if limit - p - 4 < slen then
              failBio (BioError.Codec, "TRUNCATED_BGZF_EXTRA",
                       "BGZF FEXTRA subfield exceeds XLEN", SOME coff)
            else if si1 = 0wx42 andalso si2 = 0wx43 then
              if slen <> 2 then
                failBio (BioError.Codec, "INVALID_BC_SUBFIELD",
                         "BGZF BC subfield must have SLEN=2, got " ^ Int.toString slen, SOME coff)
              else
                case found of
                  SOME _ =>
                    failBio (BioError.Codec, "DUPLICATE_BC_SUBFIELD",
                             "duplicate BGZF BC extra subfield", SOME coff)
                | NONE =>
                    scan (p + 6, SOME (Binary.getU16LE (vec, p + 4)))
            else
              scan (p + 4 + slen, found)
          end
    in
      scan (pos, NONE)
    end

  fun findNulInBlock (block : Word8Vector.vector, pos : int, limit : int, coff : IntInf.int, what : string) : int =
    if pos >= limit then
      failBio (BioError.Codec, "TRUNCATED_BGZF_HEADER",
               "unterminated BGZF " ^ what, SOME coff)
    else if Word8Vector.sub (block, pos) = 0w0 then
      pos + 1
    else
      findNulInBlock (block, pos + 1, limit, coff, what)

  fun inflateBlockBytes (block : Word8Vector.vector, coff : IntInf.int, remBudget : IntInf.int option)
      : {data : Word8Vector.vector, blockSize : int} =
    let
      val blockLen = Word8Vector.length block
      val () =
        if blockLen < bgzfWrapperBytes then
          failBio (BioError.Codec, "TRUNCATED_BGZF_BLOCK",
                   "BGZF block shorter than 26 bytes", SOME coff)
        else ()
      val flg = Word8.toInt (Word8Vector.sub (block, 3))
      val hasHcrc = ((flg div 2) mod 2) = 1
      val hasExtra = ((flg div 4) mod 2) = 1
      val hasName = ((flg div 8) mod 2) = 1
      val hasComment = ((flg div 16) mod 2) = 1
      val xlen = if hasExtra then Binary.getU16LE (block, 10) else 0
      val cur0 = 12 + xlen
      val () =
        if cur0 > blockLen - 8 then
          failBio (BioError.Codec, "TRUNCATED_BGZF_EXTRA",
                   "BGZF header exceeds block bounds", SOME coff)
        else ()
      val cur1 = if hasName then findNulInBlock (block, cur0, blockLen - 8, coff, "FNAME") else cur0
      val cur2 = if hasComment then findNulInBlock (block, cur1, blockLen - 8, coff, "FCOMMENT") else cur1
      val () =
        if hasHcrc then
          if cur2 + 2 > blockLen - 8 then
            failBio (BioError.Codec, "TRUNCATED_BGZF_FHCRC", "truncated BGZF FHCRC", SOME coff)
          else
            let
              val expected = Binary.getU16LE (block, cur2)
              val actual = Word32.toInt (Word32.andb (
                Crc32.finish (Crc32.updateSlice (Crc32.init, Word8VectorSlice.slice (block, 0, SOME cur2))),
                0wxFFFF : Word32.word))
            in
              if actual <> expected then
                failBio (BioError.Checksum, "BGZF_FHCRC_MISMATCH", "BGZF header CRC16 mismatch", SOME coff)
              else ()
            end
        else ()
      val payloadStart = if hasHcrc then cur2 + 2 else cur2
      val trailerPos = blockLen - 8
      val () =
        if payloadStart > trailerPos then
          failBio (BioError.Codec, "INVALID_BGZF_HEADER", "BGZF header overlaps trailer", SOME coff)
        else ()
      val expectedCrc = Binary.getU32LE (block, trailerPos)
      val expectedIsize = Binary.getU32LE (block, trailerPos + 4)
      val () =
        if Word32.> (expectedIsize, Word32.fromInt maxBlockPayload) then
          failBio (BioError.Codec, "INVALID_BGZF_ISIZE",
                   "BGZF ISIZE exceeds 65536", SOME coff)
        else ()
      val cappedByBlock =
        case remBudget of
          NONE => true
        | SOME r => IntInf.> (r, IntInf.fromInt maxBlockPayload)
      val maxOut =
        case remBudget of
          NONE => SOME (IntInf.fromInt maxBlockPayload)
        | SOME r => SOME (IntInf.min (r, IntInf.fromInt maxBlockPayload))
      val payloadSl = Word8VectorSlice.slice (block, payloadStart, SOME (trailerPos - payloadStart))
      val {data, consumed} =
        Deflate.decompressSliceWith maxOut payloadSl
        handle Deflate.CompressError {code = "OUTPUT-LIMIT", message, byteOffset} =>
                 if cappedByBlock then
                   failBio (BioError.Codec, "BGZF_BLOCK_TOO_LARGE",
                            "BGZF block uncompressed payload exceeds 65536 bytes",
                            SOME (IntInf.+ (coff, IntInf.fromInt byteOffset)))
                 else
                   failBio (BioError.LimitExceeded, "BGZF_DECOMPRESSED_LIMIT",
                            message, SOME (IntInf.+ (coff, IntInf.fromInt byteOffset)))
             | exn => wrapCompressError (SOME coff) exn
      val () =
        if payloadStart + consumed <> trailerPos then
          failBio (BioError.Codec, "BGZF_TRAILING_DATA",
                   "trailing bytes between DEFLATE stream and BGZF trailer", SOME coff)
        else ()
      val actualCrc = Crc32.compute data
      val () =
        if actualCrc <> expectedCrc then
          failBio (BioError.Checksum, "BGZF_CRC_MISMATCH", "BGZF CRC-32 mismatch", SOME coff)
        else ()
      val actualIsize = Word32.fromInt (Word8Vector.length data)
      val () =
        if actualIsize <> expectedIsize then
          failBio (BioError.Codec, "BGZF_ISIZE_MISMATCH", "BGZF ISIZE mismatch", SOME coff)
        else ()
    in
      {data = data, blockSize = blockLen}
    end

  fun readHeaderAndBlockFromSource (src : ByteSource.source, srcSize : IntInf.int, coff : IntInf.int)
      : Word8Vector.vector =
    let
      val rem = IntInf.- (srcSize, coff)
      val () =
        if IntInf.< (rem, IntInf.fromInt bgzfWrapperBytes) then
          failBio (BioError.Codec, "TRUNCATED_BGZF_BLOCK",
                   "truncated BGZF header at offset " ^ IntInf.toString coff, SOME coff)
        else ()
      val hdr18 =
        ByteSource.readExact (src, coff, 18)
        handle exn => wrapCompressError (SOME coff) exn
      val id1 = Word8Vector.sub (hdr18, 0)
      val id2 = Word8Vector.sub (hdr18, 1)
      val cm = Word8Vector.sub (hdr18, 2)
      val flg = Word8.toInt (Word8Vector.sub (hdr18, 3))
      val () =
        if id1 <> 0wx1F orelse id2 <> 0wx8B then
          failBio (BioError.Codec, "BGZF_MAGIC", "invalid BGZF/GZIP magic bytes", SOME coff)
        else if cm <> 0wx08 then
          failBio (BioError.Codec, "BGZF_METHOD", "unsupported compression method in BGZF block", SOME coff)
        else if flg div 32 <> 0 then
          failBio (BioError.Codec, "BGZF_FLAGS", "reserved GZIP flags set in BGZF block", SOME coff)
        else if ((flg div 4) mod 2) = 0 then
          failBio (BioError.Codec, "BGZF_NO_FEXTRA", "BGZF block missing FEXTRA flag", SOME coff)
        else ()
      val xlen = Binary.getU16LE (hdr18, 10)
      val bsize =
        if xlen = 6 andalso Word8Vector.sub (hdr18, 12) = 0wx42
           andalso Word8Vector.sub (hdr18, 13) = 0wx43
           andalso Binary.getU16LE (hdr18, 14) = 2 then
          Binary.getU16LE (hdr18, 16)
        else
          let
            val () =
              if IntInf.< (rem, IntInf.fromInt (12 + xlen + 8)) then
                failBio (BioError.Codec, "TRUNCATED_BGZF_EXTRA",
                         "BGZF FEXTRA extends past EOF", SOME coff)
              else ()
            val extra =
              ByteSource.readExact (src, IntInf.+ (coff, IntInf.fromInt 12), xlen)
              handle exn => wrapCompressError (SOME coff) exn
          in
            case parseBsizeFromExtra (extra, 0, xlen, coff) of
              SOME b => b
            | NONE =>
                failBio (BioError.Codec, "MISSING_BC_SUBFIELD",
                         "BGZF block missing BC extra subfield", SOME coff)
          end
      val blockSize = bsize + 1
      val minBlockSize = 12 + xlen + 10
      val () =
        if blockSize < minBlockSize orelse blockSize > maxCompressedBlock then
          failBio (BioError.Codec, "INVALID_BGZF_BSIZE",
                   "invalid BGZF block size " ^ Int.toString blockSize, SOME coff)
        else if IntInf.< (rem, IntInf.fromInt blockSize) then
          failBio (BioError.Codec, "TRUNCATED_BGZF_BLOCK",
                   "BGZF block extends past EOF", SOME coff)
        else ()
      val restLen = blockSize - 18
      val rest =
        if restLen = 0 then Word8Vector.fromList []
        else
          ByteSource.readExact (src, IntInf.+ (coff, IntInf.fromInt 18), restLen)
          handle exn => wrapCompressError (SOME coff) exn
    in
      Word8Vector.concat [hdr18, rest]
    end

  fun readBsizeOnlyFromSource (src : ByteSource.source, srcSize : IntInf.int, coff : IntInf.int)
      : {blockSize : int, isize : int} =
    let
      val rem = IntInf.- (srcSize, coff)
      val () =
        if IntInf.< (rem, IntInf.fromInt bgzfWrapperBytes) then
          failBio (BioError.Codec, "TRUNCATED_BGZF_BLOCK",
                   "truncated BGZF block at offset " ^ IntInf.toString coff, SOME coff)
        else ()
      val hdr18 =
        ByteSource.readExact (src, coff, 18)
        handle exn => wrapCompressError (SOME coff) exn
      val id1 = Word8Vector.sub (hdr18, 0)
      val id2 = Word8Vector.sub (hdr18, 1)
      val cm = Word8Vector.sub (hdr18, 2)
      val flg = Word8.toInt (Word8Vector.sub (hdr18, 3))
      val () =
        if id1 <> 0wx1F orelse id2 <> 0wx8B then
          failBio (BioError.Codec, "BGZF_MAGIC", "invalid BGZF/GZIP magic bytes", SOME coff)
        else if cm <> 0wx08 then
          failBio (BioError.Codec, "BGZF_METHOD", "unsupported compression method in BGZF block", SOME coff)
        else if flg div 32 <> 0 then
          failBio (BioError.Codec, "BGZF_FLAGS", "reserved GZIP flags set in BGZF block", SOME coff)
        else if ((flg div 4) mod 2) = 0 then
          failBio (BioError.Codec, "BGZF_NO_FEXTRA", "BGZF block missing FEXTRA flag", SOME coff)
        else ()
      val xlen = Binary.getU16LE (hdr18, 10)
      val bsize =
        if xlen = 6 andalso Word8Vector.sub (hdr18, 12) = 0wx42
           andalso Word8Vector.sub (hdr18, 13) = 0wx43
           andalso Binary.getU16LE (hdr18, 14) = 2 then
          Binary.getU16LE (hdr18, 16)
        else
          let
            val () =
              if IntInf.< (rem, IntInf.fromInt (12 + xlen + 8)) then
                failBio (BioError.Codec, "TRUNCATED_BGZF_EXTRA",
                         "BGZF FEXTRA extends past EOF", SOME coff)
              else ()
            val extra =
              ByteSource.readExact (src, IntInf.+ (coff, IntInf.fromInt 12), xlen)
              handle exn => wrapCompressError (SOME coff) exn
          in
            case parseBsizeFromExtra (extra, 0, xlen, coff) of
              SOME b => b
            | NONE =>
                failBio (BioError.Codec, "MISSING_BC_SUBFIELD",
                         "BGZF block missing BC extra subfield", SOME coff)
          end
      val blockSize = bsize + 1
      val minBlockSize = 12 + xlen + 10
      val () =
        if blockSize < minBlockSize orelse blockSize > maxCompressedBlock then
          failBio (BioError.Codec, "INVALID_BGZF_BSIZE",
                   "invalid BGZF block size " ^ Int.toString blockSize, SOME coff)
        else if IntInf.< (rem, IntInf.fromInt blockSize) then
          failBio (BioError.Codec, "TRUNCATED_BGZF_BLOCK",
                   "BGZF block extends past EOF", SOME coff)
        else ()
      val isizeVec =
        ByteSource.readExact (src, IntInf.+ (coff, IntInf.fromInt (blockSize - 4)), 4)
        handle exn => wrapCompressError (SOME coff) exn
      val isizeW = Binary.getU32LE (isizeVec, 0)
      val isize =
        case Binary.u32ToInt isizeW of
          SOME n =>
            if n > maxBlockPayload then
              failBio (BioError.Codec, "INVALID_BGZF_ISIZE",
                       "BGZF ISIZE exceeds 65536", SOME coff)
            else n
        | NONE =>
            failBio (BioError.Codec, "INVALID_BGZF_ISIZE",
                     "BGZF ISIZE exceeds 65536", SOME coff)
    in
      {blockSize = blockSize, isize = isize}
    end

  fun decompress (lim : BioLimits.limits) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = BioLimits.validate lim
      val totalLen = Word8Vector.length data
      val () =
        if totalLen = 0 then
          failBio (BioError.Codec, "EMPTY_BGZF", "empty input is not a valid BGZF stream", SOME (IntInf.fromInt 0))
        else ()
      val maxTotal = #maxBgzfDecompressedBytes lim
      fun loop (pos : int, totalOut : IntInf.int, acc : Word8Vector.vector list) =
        if pos >= totalLen then
          Word8Vector.concat (List.rev acc)
        else
          let
            val coff = IntInf.fromInt pos
            val remBytes = totalLen - pos
            val () =
              if remBytes < bgzfWrapperBytes then
                failBio (BioError.Codec, "TRUNCATED_BGZF_BLOCK",
                         "truncated BGZF header", SOME coff)
              else ()
            val id1 = Word8Vector.sub (data, pos)
            val id2 = Word8Vector.sub (data, pos + 1)
            val cm = Word8Vector.sub (data, pos + 2)
            val flg = Word8.toInt (Word8Vector.sub (data, pos + 3))
            val () =
              if id1 <> 0wx1F orelse id2 <> 0wx8B then
                failBio (BioError.Codec, "BGZF_MAGIC", "invalid BGZF/GZIP magic bytes", SOME coff)
              else if cm <> 0wx08 then
                failBio (BioError.Codec, "BGZF_METHOD", "unsupported compression method in BGZF block", SOME coff)
              else if flg div 32 <> 0 then
                failBio (BioError.Codec, "BGZF_FLAGS", "reserved GZIP flags set in BGZF block", SOME coff)
              else if ((flg div 4) mod 2) = 0 then
                failBio (BioError.Codec, "BGZF_NO_FEXTRA", "BGZF block missing FEXTRA flag", SOME coff)
              else ()
            val xlen = Binary.getU16LE (data, pos + 10)
            val () =
              if remBytes < 12 + xlen + 8 then
                failBio (BioError.Codec, "TRUNCATED_BGZF_EXTRA", "BGZF FEXTRA extends past EOF", SOME coff)
              else ()
            val bsize =
              case parseBsizeFromExtra (data, pos + 12, pos + 12 + xlen, coff) of
                SOME b => b
              | NONE =>
                  failBio (BioError.Codec, "MISSING_BC_SUBFIELD",
                           "BGZF block missing BC extra subfield", SOME coff)
            val blockSize = bsize + 1
            val minBlockSize = 12 + xlen + 10
            val () =
              if blockSize < minBlockSize orelse blockSize > maxCompressedBlock then
                failBio (BioError.Codec, "INVALID_BGZF_BSIZE",
                         "invalid BGZF block size " ^ Int.toString blockSize, SOME coff)
              else if remBytes < blockSize then
                failBio (BioError.Codec, "TRUNCATED_BGZF_BLOCK",
                         "BGZF block extends past EOF", SOME coff)
              else ()
            val remBudget =
              case maxTotal of
                NONE => NONE
              | SOME cap => SOME (IntInf.- (cap, totalOut))
            val blockVec = Word8VectorSlice.vector (Word8VectorSlice.slice (data, pos, SOME blockSize))
            val {data = chunk, ...} = inflateBlockBytes (blockVec, coff, remBudget)
            val totalOut' = IntInf.+ (totalOut, IntInf.fromInt (Word8Vector.length chunk))
            val () =
              case maxTotal of
                NONE => ()
              | SOME cap =>
                  if IntInf.> (totalOut', cap) then
                    failBio (BioError.LimitExceeded, "BGZF_DECOMPRESSED_LIMIT",
                             "BGZF decompressed bytes exceed maxBgzfDecompressedBytes", SOME coff)
                  else ()
            val acc' = if Word8Vector.length chunk = 0 then acc else chunk :: acc
          in
            loop (pos + blockSize, totalOut', acc')
          end
    in
      loop (0, IntInf.fromInt 0, [])
    end

  (* ---- Streaming & Random-Access BGZF Reader ---- *)

  type reader = {
    src : ByteSource.source,
    srcSize : IntInf.int,
    limits : BioLimits.limits,
    blockCoffset : IntInf.int ref,
    nextCoffset : IntInf.int ref,
    blockData : Word8Vector.vector ref,
    uoffset : int ref,
    loaded : bool ref,
    totalDecompressed : IntInf.int ref,
    closed : bool ref
  }

  fun checkNotClosed (r : reader) : unit =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "BGZF reader is closed", NONE)
    else ()

  fun loadBlockAt (r : reader, coff : IntInf.int) : bool =
    if IntInf.>= (coff, #srcSize r) then
      (#blockCoffset r := #srcSize r;
       #nextCoffset r := #srcSize r;
       #blockData r := Word8Vector.fromList [];
       #uoffset r := 0;
       #loaded r := true;
       false)
    else
      let
        val remBudget =
          case #maxBgzfDecompressedBytes (#limits r) of
            NONE => NONE
          | SOME cap => SOME (IntInf.- (cap, !(#totalDecompressed r)))
        val blockBytes = readHeaderAndBlockFromSource (#src r, #srcSize r, coff)
        val {data, blockSize} = inflateBlockBytes (blockBytes, coff, remBudget)
        val nextTotal = IntInf.+ (!(#totalDecompressed r), IntInf.fromInt (Word8Vector.length data))
        val () =
          case #maxBgzfDecompressedBytes (#limits r) of
            NONE => ()
          | SOME cap =>
              if IntInf.> (nextTotal, cap) then
                failBio (BioError.LimitExceeded, "BGZF_DECOMPRESSED_LIMIT",
                         "BGZF decompressed bytes exceed maxBgzfDecompressedBytes", SOME coff)
              else ()
      in
        #totalDecompressed r := nextTotal;
        #blockCoffset r := coff;
        #nextCoffset r := IntInf.+ (coff, IntInf.fromInt blockSize);
        #blockData r := data;
        #uoffset r := 0;
        #loaded r := true;
        true
      end

  fun ensureNonEmptyBlock (r : reader) : bool =
    if !(#loaded r) then
      if !(#uoffset r) < Word8Vector.length (!(#blockData r)) then true
      else if IntInf.>= (!(#nextCoffset r), #srcSize r) then false
      else
        let
          val nextC = !(#nextCoffset r)
        in
          if loadBlockAt (r, nextC) then ensureNonEmptyBlock r else false
        end
    else
      if IntInf.>= (!(#blockCoffset r), #srcSize r) then false
      else if loadBlockAt (r, !(#blockCoffset r)) then ensureNonEmptyBlock r
      else false

  fun advanceAfterConsume (r : reader, consumed : int) : unit =
    let
      val newU = !(#uoffset r) + consumed
      val blen = Word8Vector.length (!(#blockData r))
    in
      if newU >= blen then
        (#blockCoffset r := !(#nextCoffset r);
         #uoffset r := 0;
         #blockData r := Word8Vector.fromList [];
         #loaded r := false)
      else
        #uoffset r := newU
    end

  fun openReader (lim : BioLimits.limits) (src : ByteSource.source) : reader =
    let
      val () = BioLimits.validate lim
      val srcSize = ByteSource.size src
        handle exn => wrapCompressError NONE exn
      val () =
        if IntInf.<= (srcSize, IntInf.fromInt 0) then
          failBio (BioError.Codec, "EMPTY_BGZF", "BGZF source is empty", SOME (IntInf.fromInt 0))
        else ()
      val r : reader = {
        src = src,
        srcSize = srcSize,
        limits = lim,
        blockCoffset = ref (IntInf.fromInt 0),
        nextCoffset = ref (IntInf.fromInt 0),
        blockData = ref (Word8Vector.fromList []),
        uoffset = ref 0,
        loaded = ref false,
        totalDecompressed = ref (IntInf.fromInt 0),
        closed = ref false
      }
      val _ = loadBlockAt (r, IntInf.fromInt 0)
    in
      r
    end

  fun readBytes (r : reader, n : int) : Word8Vector.vector =
    let
      val () = checkNotClosed r
      val () =
        if n < 0 then
          failBio (BioError.InvalidArgument, "NEGATIVE_READ_LEN",
                   "readBytes length must be non-negative", NONE)
        else ()
    in
      if n = 0 then Word8Vector.fromList []
      else
        let
          fun loop (rem : int, acc : Word8Vector.vector list) =
            if rem <= 0 then Word8Vector.concat (List.rev acc)
            else if not (ensureNonEmptyBlock r) then
              Word8Vector.concat (List.rev acc)
            else
              let
                val bdata = !(#blockData r)
                val uoff = !(#uoffset r)
                val avail = Word8Vector.length bdata - uoff
                val take = Int.min (rem, avail)
                val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (bdata, uoff, SOME take))
              in
                advanceAfterConsume (r, take);
                loop (rem - take, chunk :: acc)
              end
        in
          loop (n, [])
        end
    end

  fun readExact (r : reader, n : int) : Word8Vector.vector =
    let
      val v = readBytes (r, n)
    in
      if Word8Vector.length v < n then
        failBio (BioError.Format, "TRUNCATED_BGZF_STREAM",
                 "unexpected EOF after " ^ Int.toString (Word8Vector.length v) ^
                 " of " ^ Int.toString n ^ " bytes",
                 SOME (!(#blockCoffset r)))
      else v
    end

  fun findByte (v : Word8Vector.vector, target : Word8.word, i : int, limit : int) : int option =
    if i >= limit then NONE
    else if Word8Vector.sub (v, i) = target then SOME i
    else findByte (v, target, i + 1, limit)

  fun pushSliceToCharBuf (cb : CharBuf.t, v : Word8Vector.vector, start : int, len : int) : unit =
    let
      val s = Byte.unpackStringVec (Word8VectorSlice.slice (v, start, SOME len))
    in
      CharBuf.pushString (cb, s)
    end

  fun newLineCharBuf (maxOpt : int option) : CharBuf.t =
    case maxOpt of
      NONE => CharBuf.new 128
    | SOME m =>
        let
          val cap =
            case Int.maxInt of
              SOME maxI => if m >= maxI then maxI else m + 1
            | NONE => m + 1
        in
          CharBuf.newBounded {initial = Int.min (128, cap), maxLen = cap}
        end

  fun readLine (r : reader) : string option =
    let
      val () = checkNotClosed r
    in
      if not (ensureNonEmptyBlock r) then NONE
      else
        let
          val maxOpt = #maxLineBytes (#limits r)
          val cb = newLineCharBuf maxOpt
          fun checkFinalLine () : string =
            let
              val len = CharBuf.length cb
            in
              case maxOpt of
                NONE => CharBuf.toString cb
              | SOME m =>
                  if len > m then
                    failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                             "line exceeds maxLineBytes (" ^ Int.toString m ^ ")",
                             SOME (!(#blockCoffset r)))
                  else CharBuf.toString cb
            end
          fun loop () : string =
            if not (ensureNonEmptyBlock r) then checkFinalLine ()
            else
              let
                val bdata = !(#blockData r)
                val blen = Word8Vector.length bdata
                val uoff = !(#uoffset r)
              in
                case findByte (bdata, 0wx0A, uoff, blen) of
                  SOME nlPos =>
                    let
                      val segLen = nlPos - uoff
                      val () =
                        if segLen > 0 then
                          pushSliceToCharBuf (cb, bdata, uoff, segLen)
                          handle CharBuf.CapacityExceeded =>
                            failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                                     "line exceeds maxLineBytes", SOME (!(#blockCoffset r)))
                        else ()
                      val () = advanceAfterConsume (r, segLen + 1)
                      val curLen = CharBuf.length cb
                      val () =
                        if curLen > 0 andalso CharBuf.sub (cb, curLen - 1) = #"\r" then
                          CharBuf.truncate (cb, curLen - 1)
                        else ()
                    in
                      checkFinalLine ()
                    end
                | NONE =>
                    let
                      val segLen = blen - uoff
                      val () =
                        if segLen > 0 then
                          pushSliceToCharBuf (cb, bdata, uoff, segLen)
                          handle CharBuf.CapacityExceeded =>
                            failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                                     "line exceeds maxLineBytes", SOME (!(#blockCoffset r)))
                        else ()
                      val () = advanceAfterConsume (r, segLen)
                    in
                      loop ()
                    end
              end
        in
          SOME (loop ())
        end
    end

  fun currentVoffset (r : reader) : voffset =
    let
      val () = checkNotClosed r
    in
      makeVoffset {coffset = !(#blockCoffset r), uoffset = !(#uoffset r)}
    end

  fun seekVoffset (r : reader, vo : voffset) : unit =
    let
      val () = checkNotClosed r
      val coff = voffsetCoffset vo
      val uoff = voffsetUoffset vo
      val () =
        if IntInf.>= (coff, #srcSize r) then
          failBio (BioError.Coordinate, "VOFFSET_PAST_EOF",
                   "BGZF seek compressed offset " ^ IntInf.toString coff ^ " >= source size",
                   SOME coff)
        else ()
      val _ = loadBlockAt (r, coff)
      val blen = Word8Vector.length (!(#blockData r))
    in
      if (blen = 0 andalso uoff > 0) orelse (blen > 0 andalso uoff >= blen) then
        failBio (BioError.Coordinate, "UOFFSET_PAST_BLOCK_END",
                 "BGZF seek intra-block offset " ^ Int.toString uoff ^
                 " >= block uncompressed length " ^ Int.toString blen,
                 SOME coff)
      else
        #uoffset r := uoff
    end

  fun hasEofMarker (r : reader) : bool =
    let
      val () = checkNotClosed r
      val sz = #srcSize r
    in
      if IntInf.< (sz, IntInf.fromInt 28) then false
      else
        let
          val tail =
            ByteSource.readExact (#src r, IntInf.- (sz, IntInf.fromInt 28), 28)
            handle exn => wrapCompressError (SOME (IntInf.- (sz, IntInf.fromInt 28))) exn
        in
          tail = eofMarker
        end
    end

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       #blockData r := Word8Vector.fromList [];
       ByteSource.close (#src r)
         handle exn => wrapCompressError NONE exn)

  (* ---- Streaming BGZF Writer ---- *)

  type writer = {
    level : Deflate.level,
    buildGzi : bool,
    sink : ByteSink.sink,
    buf : Word8Array.array,
    bufLen : int ref,
    totalUncompressed : IntInf.int ref,
    seenNonEmpty : bool ref,
    gziEntries : gzi_entry DynArray.t option,
    closed : bool ref
  }

  fun checkWriterOpen (w : writer) : unit =
    if !(#closed w) then
      failBio (BioError.Io, "WRITER_CLOSED", "BGZF writer is already finished", NONE)
    else ()

  fun emitPayloadSlice (w : writer, vec : Word8Vector.vector, start : int, len : int) : unit =
    if len <= 0 then ()
    else if len <= writerMaxBlock then
      let
        val sub = Word8VectorSlice.vector (Word8VectorSlice.slice (vec, start, SOME len))
        val block = compressBlockPayload (#level w, sub)
        val coff = ByteSink.position (#sink w)
        val () =
          case #gziEntries w of
            NONE => ()
          | SOME arr =>
              if !(#seenNonEmpty w) then
                DynArray.push (arr, {
                  compressedOffset = coff,
                  uncompressedOffset = !(#totalUncompressed w)
                })
              else
                #seenNonEmpty w := true
        val () = #totalUncompressed w := IntInf.+ (!(#totalUncompressed w), IntInf.fromInt len)
      in
        ByteSink.writeBytes (#sink w, block)
        handle exn => wrapCompressError (SOME coff) exn
      end
    else
      let
        val mid = len div 2
      in
        emitPayloadSlice (w, vec, start, mid);
        emitPayloadSlice (w, vec, start + mid, len - mid)
      end

  fun flushBlock (w : writer) : unit =
    let
      val () = checkWriterOpen w
      val n = !(#bufLen w)
    in
      if n <= 0 then ()
      else
        let
          val payload = Word8ArraySlice.vector (Word8ArraySlice.slice (#buf w, 0, SOME n))
        in
          #bufLen w := 0;
          emitPayloadSlice (w, payload, 0, n)
        end
    end

  fun openWriter {level : Deflate.level, buildGzi : bool} (sink : ByteSink.sink) : writer =
    let
      val gziOpt =
        if buildGzi then
          SOME (DynArray.new (16, {compressedOffset = IntInf.fromInt 0, uncompressedOffset = IntInf.fromInt 0}))
        else NONE
    in
      {level = level,
       buildGzi = buildGzi,
       sink = sink,
       buf = Word8Array.array (writerMaxBlock, 0w0),
       bufLen = ref 0,
       totalUncompressed = ref (IntInf.fromInt 0),
       seenNonEmpty = ref false,
       gziEntries = gziOpt,
       closed = ref false}
    end

  fun writeSlice (w : writer, sl : Word8VectorSlice.slice) : unit =
    let
      val () = checkWriterOpen w
      val (vec, start, len) = Word8VectorSlice.base sl
      fun loop (pos : int, rem : int) : unit =
        if rem <= 0 then ()
        else
          let
            val curLen = !(#bufLen w)
            val space = writerMaxBlock - curLen
            val take = Int.min (rem, space)
            val srcSl = Word8VectorSlice.slice (vec, pos, SOME take)
          in
            Word8ArraySlice.copyVec {src = srcSl, dst = #buf w, di = curLen};
            #bufLen w := curLen + take;
            if curLen + take = writerMaxBlock then flushBlock w else ();
            loop (pos + take, rem - take)
          end
    in
      loop (start, len)
    end

  fun writeBytes (w : writer, bv : Word8Vector.vector) : unit =
    writeSlice (w, Word8VectorSlice.full bv)

  fun writeString (w : writer, s : string) : unit =
    writeBytes (w, Byte.stringToBytes s)

  fun writerVoffset (w : writer) : voffset =
    let
      val () = checkWriterOpen w
    in
      makeVoffset {coffset = ByteSink.position (#sink w), uoffset = !(#bufLen w)}
    end

  fun finishWriter (w : writer) : gzi_index option =
    let
      val () = checkWriterOpen w
      val () = flushBlock w
      val () = #closed w := true
      val () =
        (ByteSink.writeBytes (#sink w, eofMarker);
         ByteSink.flush (#sink w);
         ByteSink.close (#sink w))
        handle exn => wrapCompressError NONE exn
    in
      case #gziEntries w of
        NONE => NONE
      | SOME arr => SOME {entries = DynArray.toVector arr}
    end

  (* ---- .gzi Index Codecs & Lookup ---- *)

  fun decodeGzi (bytes : Word8Vector.vector) : gzi_index =
    let
      val n = Word8Vector.length bytes
      val () =
        if n < 8 then
          failBio (BioError.Index, "TRUNCATED_GZI", "truncated .gzi header", SOME (IntInf.fromInt 0))
        else ()
      val count64 = Binary.getU64LE (bytes, 0)
      val payloadBytes = IntInf.fromInt (n - 8)
      val expectedBytes = IntInf.* (count64, IntInf.fromInt 16)
      val () =
        if count64 < IntInf.fromInt 0 orelse expectedBytes <> payloadBytes then
          failBio (BioError.Index, "GZI_SIZE_MISMATCH",
                   ".gzi entry count (" ^ IntInf.toString count64 ^
                   ") does not match byte length (" ^ Int.toString n ^ ")",
                   SOME (IntInf.fromInt 0))
        else ()
      val count =
        IntInf.toInt count64
        handle Overflow =>
          failBio (BioError.LimitExceeded, "GZI_TOO_LARGE", ".gzi entry count overflows int", NONE)
      fun readEntry i =
        let
          val off = 8 + i * 16
          val coff = Binary.getU64LE (bytes, off)
          val uoff = Binary.getU64LE (bytes, off + 8)
          val () =
            if IntInf.>= (coff, coffsetMax) then
              failBio (BioError.Index, "INVALID_GZI_COFFSET",
                       ".gzi compressed offset exceeds 48-bit BGZF range at index " ^ Int.toString i,
                       SOME (IntInf.fromInt off))
            else ()
        in
          {compressedOffset = coff, uncompressedOffset = uoff}
        end
      val entries = Vector.tabulate (count, readEntry)
      fun checkMono i =
        if i >= count then ()
        else
          let
            val cur = Vector.sub (entries, i)
            val prev = Vector.sub (entries, i - 1)
          in
            if IntInf.<= (#compressedOffset cur, #compressedOffset prev)
               orelse IntInf.<= (#uncompressedOffset cur, #uncompressedOffset prev) then
              failBio (BioError.Index, "NON_MONOTONIC_GZI",
                       ".gzi entries are not strictly increasing at index " ^ Int.toString i,
                       SOME (IntInf.fromInt (8 + i * 16)))
            else checkMono (i + 1)
          end
      val () = if count > 1 then checkMono 1 else ()
    in
      {entries = entries}
    end

  fun encodeGzi ({entries} : gzi_index) : Word8Vector.vector =
    let
      val n = Vector.length entries
      val buf = ByteBuf.new (8 + n * 16)
      fun writeOne i =
        if i >= n then ()
        else
          let val e = Vector.sub (entries, i) in
            ByteBuf.pushU64LE (buf, #compressedOffset e);
            ByteBuf.pushU64LE (buf, #uncompressedOffset e);
            writeOne (i + 1)
          end
    in
      ByteBuf.pushU64LE (buf, IntInf.fromInt n);
      writeOne 0;
      ByteBuf.toVector buf
    end

  fun buildGzi (lim : BioLimits.limits) (src : ByteSource.source) : gzi_index =
    let
      val () = BioLimits.validate lim
      val srcSize = ByteSource.size src
        handle exn => wrapCompressError NONE exn
      val () =
        if IntInf.<= (srcSize, IntInf.fromInt 0) then
          failBio (BioError.Codec, "EMPTY_BGZF", "BGZF source is empty", SOME (IntInf.fromInt 0))
        else ()
      val arr = DynArray.new (16, {compressedOffset = IntInf.fromInt 0, uncompressedOffset = IntInf.fromInt 0})
      val maxBytes = #maxBgzfDecompressedBytes lim
      val maxEntries = #maxIndexBins lim
      fun loop (coff : IntInf.int, totalU : IntInf.int, seenNonEmpty : bool) =
        if IntInf.>= (coff, srcSize) then ()
        else
          let
            val {blockSize, isize} = readBsizeOnlyFromSource (src, srcSize, coff)
            val totalU' = IntInf.+ (totalU, IntInf.fromInt isize)
            val () =
              case maxBytes of
                NONE => ()
              | SOME cap =>
                  if IntInf.> (totalU', cap) then
                    failBio (BioError.LimitExceeded, "BGZF_DECOMPRESSED_LIMIT",
                             "BGZF uncompressed bytes exceed maxBgzfDecompressedBytes", SOME coff)
                  else ()
            val seen' =
              if isize > 0 then
                (if seenNonEmpty orelse IntInf.> (coff, IntInf.fromInt 0) then
                   (case maxEntries of
                      SOME m =>
                        if DynArray.length arr >= m then
                          failBio (BioError.LimitExceeded, "GZI_BIN_LIMIT",
                                   ".gzi entry count exceeds maxIndexBins", SOME coff)
                        else ()
                    | NONE => ();
                    DynArray.push (arr, {compressedOffset = coff, uncompressedOffset = totalU}))
                 else ();
                 true)
              else seenNonEmpty
          in
            loop (IntInf.+ (coff, IntInf.fromInt blockSize), totalU', seen')
          end
      val () = loop (IntInf.fromInt 0, IntInf.fromInt 0, false)
    in
      {entries = DynArray.toVector arr}
    end

  fun uncompressedToVoffset ({entries} : gzi_index, uoff : IntInf.int) : voffset =
    if IntInf.< (uoff, IntInf.fromInt 0) then
      failBio (BioError.Coordinate, "NEGATIVE_UOFFSET",
               "uncompressed offset must be >= 0, got " ^ IntInf.toString uoff,
               SOME uoff)
    else
      let
        val n = Vector.length entries
        val idx =
          BinarySearch.upperBound
            (fn (e : gzi_entry, target : IntInf.int) => IntInf.compare (#uncompressedOffset e, target))
            (entries, uoff)
        val (baseC, baseU) =
          if idx <= 0 then (IntInf.fromInt 0, IntInf.fromInt 0)
          else
            let val e = Vector.sub (entries, idx - 1)
            in (#compressedOffset e, #uncompressedOffset e) end
        val delta = IntInf.- (uoff, baseU)
      in
        if IntInf.>= (delta, IntInf.fromInt maxBlockPayload) then
          failBio (BioError.Coordinate, "GZI_OFFSET_OUT_OF_RANGE",
                   "uncompressed offset " ^ IntInf.toString uoff ^
                   " exceeds single-block range from .gzi anchor " ^ IntInf.toString baseU,
                   SOME uoff)
        else
          makeVoffset {coffset = baseC, uoffset = IntInf.toInt delta}
      end

  (* ---- Transparent Plain / GZIP / BGZF Auto-Detecting Reader ---- *)

  datatype auto_backend =
      AutoBgzf of reader
    | AutoGzip of {
        src : ByteSource.source,
        srcSize : IntInf.int,
        srcPos : IntInf.int ref,
        inf : Gzip.inflater,
        outVec : Word8Vector.vector ref,
        outPos : int ref,
        eof : bool ref
      }
    | AutoPlain of {
        src : ByteSource.source,
        srcSize : IntInf.int,
        srcPos : IntInf.int ref,
        buf : Word8Vector.vector ref,
        bufPos : int ref
      }

  type auto_reader = {
    kind : stream_kind,
    limits : BioLimits.limits,
    backend : auto_backend,
    closed : bool ref
  }

  val streamChunkSize : int = 32768

  fun openAutoReader (lim : BioLimits.limits) (src : ByteSource.source) : auto_reader =
    let
      val () = BioLimits.validate lim
      val srcSize = ByteSource.size src
        handle exn => wrapCompressError NONE exn
      val prefixLen = IntInf.toInt (IntInf.min (IntInf.fromInt 64, srcSize))
      val prefix0 =
        if prefixLen = 0 then Word8Vector.fromList []
        else
          ByteSource.readExact (src, IntInf.fromInt 0, prefixLen)
          handle exn => wrapCompressError (SOME (IntInf.fromInt 0)) exn
      val prefix =
        if prefixLen >= 12
           andalso Word8Vector.sub (prefix0, 0) = 0wx1F
           andalso Word8Vector.sub (prefix0, 1) = 0wx8B
           andalso Word8Vector.sub (prefix0, 2) = 0wx08
           andalso ((Word8.toInt (Word8Vector.sub (prefix0, 3)) div 4) mod 2) = 1 then
          let
            val xlen = Binary.getU16LE (prefix0, 10)
            val need = IntInf.toInt (IntInf.min (srcSize, IntInf.fromInt (12 + xlen)))
          in
            if need > prefixLen then
              ByteSource.readExact (src, IntInf.fromInt 0, need)
              handle exn => wrapCompressError (SOME (IntInf.fromInt 0)) exn
            else prefix0
          end
        else prefix0
      val kind = sniffKind prefix
      val backend =
        case kind of
          Bgzf => AutoBgzf (openReader lim src)
        | Gzip =>
            let
              val inf =
                Gzip.newInflater {maxOutput = #maxBgzfDecompressedBytes lim}
                handle exn => wrapCompressError (SOME (IntInf.fromInt 0)) exn
            in
              AutoGzip {
                src = src,
                srcSize = srcSize,
                srcPos = ref (IntInf.fromInt 0),
                inf = inf,
                outVec = ref (Word8Vector.fromList []),
                outPos = ref 0,
                eof = ref false
              }
            end
        | Plain =>
            AutoPlain {
              src = src,
              srcSize = srcSize,
              srcPos = ref (IntInf.fromInt 0),
              buf = ref (Word8Vector.fromList []),
              bufPos = ref 0
            }
    in
      {kind = kind,
       limits = lim,
       backend = backend,
       closed = ref false}
    end

  fun autoKind (r : auto_reader) : stream_kind = #kind r

  fun checkAutoOpen (r : auto_reader) : unit =
    if !(#closed r) then
      failBio (BioError.Io, "READER_CLOSED", "auto_reader is closed", NONE)
    else ()

  fun refillGzip (st : {src : ByteSource.source, srcSize : IntInf.int, srcPos : IntInf.int ref,
                        inf : Gzip.inflater, outVec : Word8Vector.vector ref, outPos : int ref, eof : bool ref}) : bool =
    if !(#outPos st) < Word8Vector.length (!(#outVec st)) then true
    else if !(#eof st) then false
    else
      let
        fun pump () =
          if IntInf.>= (!(#srcPos st), #srcSize st) then
            (Gzip.finishInflate (#inf st)
               handle exn => wrapCompressError (SOME (!(#srcPos st))) exn;
             #eof st := true;
             false)
          else
            let
              val pos = !(#srcPos st)
              val rem = IntInf.- (#srcSize st, pos)
              val take = IntInf.toInt (IntInf.min (IntInf.fromInt streamChunkSize, rem))
              val inChunk =
                ByteSource.readExact (#src st, pos, take)
                handle exn => wrapCompressError (SOME pos) exn
              val () = #srcPos st := IntInf.+ (pos, IntInf.fromInt take)
              val {out, ...} =
                Gzip.inflateChunk (#inf st, Word8VectorSlice.full inChunk)
                handle exn => wrapCompressError (SOME pos) exn
            in
              if Word8Vector.length out > 0 then
                (#outVec st := out; #outPos st := 0; true)
              else
                pump ()
            end
      in
        pump ()
      end

  fun refillPlain (st : {src : ByteSource.source, srcSize : IntInf.int, srcPos : IntInf.int ref,
                         buf : Word8Vector.vector ref, bufPos : int ref}) : bool =
    if !(#bufPos st) < Word8Vector.length (!(#buf st)) then true
    else if IntInf.>= (!(#srcPos st), #srcSize st) then false
    else
      let
        val pos = !(#srcPos st)
        val rem = IntInf.- (#srcSize st, pos)
        val take = IntInf.toInt (IntInf.min (IntInf.fromInt streamChunkSize, rem))
        val chunk =
          ByteSource.readExact (#src st, pos, take)
          handle exn => wrapCompressError (SOME pos) exn
      in
        #srcPos st := IntInf.+ (pos, IntInf.fromInt take);
        #buf st := chunk;
        #bufPos st := 0;
        Word8Vector.length chunk > 0
      end

  fun autoReadBytes (r : auto_reader, n : int) : Word8Vector.vector =
    let
      val () = checkAutoOpen r
      val () =
        if n < 0 then
          failBio (BioError.InvalidArgument, "NEGATIVE_READ_LEN",
                   "autoReadBytes length must be non-negative", NONE)
        else ()
    in
      if n = 0 then Word8Vector.fromList []
      else
        case #backend r of
          AutoBgzf br => readBytes (br, n)
        | AutoGzip st =>
            let
              fun loop (rem, acc) =
                if rem <= 0 then Word8Vector.concat (List.rev acc)
                else if not (refillGzip st) then
                  Word8Vector.concat (List.rev acc)
                else
                  let
                    val v = !(#outVec st)
                    val p = !(#outPos st)
                    val avail = Word8Vector.length v - p
                    val take = Int.min (rem, avail)
                    val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p, SOME take))
                  in
                    #outPos st := p + take;
                    loop (rem - take, chunk :: acc)
                  end
            in
              loop (n, [])
            end
        | AutoPlain st =>
            let
              fun loop (rem, acc) =
                if rem <= 0 then Word8Vector.concat (List.rev acc)
                else if not (refillPlain st) then
                  Word8Vector.concat (List.rev acc)
                else
                  let
                    val v = !(#buf st)
                    val p = !(#bufPos st)
                    val avail = Word8Vector.length v - p
                    val take = Int.min (rem, avail)
                    val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p, SOME take))
                  in
                    #bufPos st := p + take;
                    loop (rem - take, chunk :: acc)
                  end
            in
              loop (n, [])
            end
    end

  fun readLineFromChunked (maxOpt : int option,
                           ensureChunk : unit -> bool,
                           getVec : unit -> Word8Vector.vector,
                           getPos : unit -> int,
                           setPos : int -> unit,
                           getOffset : unit -> IntInf.int) : string option =
    if not (ensureChunk ()) then NONE
    else
      let
        val cb = newLineCharBuf maxOpt
        fun checkFinalLine () =
          let
            val len = CharBuf.length cb
          in
            case maxOpt of
              NONE => CharBuf.toString cb
            | SOME m =>
                if len > m then
                  failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                           "line exceeds maxLineBytes (" ^ Int.toString m ^ ")",
                           SOME (getOffset ()))
                else CharBuf.toString cb
          end
        fun loop () =
          if not (ensureChunk ()) then checkFinalLine ()
          else
            let
              val v = getVec ()
              val vlen = Word8Vector.length v
              val pos = getPos ()
            in
              case findByte (v, 0wx0A, pos, vlen) of
                SOME nlPos =>
                  let
                    val segLen = nlPos - pos
                    val () =
                      if segLen > 0 then
                        pushSliceToCharBuf (cb, v, pos, segLen)
                        handle CharBuf.CapacityExceeded =>
                          failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                                   "line exceeds maxLineBytes", SOME (getOffset ()))
                      else ()
                    val () = setPos (nlPos + 1)
                    val curLen = CharBuf.length cb
                    val () =
                      if curLen > 0 andalso CharBuf.sub (cb, curLen - 1) = #"\r" then
                        CharBuf.truncate (cb, curLen - 1)
                      else ()
                  in
                    checkFinalLine ()
                  end
              | NONE =>
                  let
                    val segLen = vlen - pos
                    val () =
                      if segLen > 0 then
                        pushSliceToCharBuf (cb, v, pos, segLen)
                        handle CharBuf.CapacityExceeded =>
                          failBio (BioError.LimitExceeded, "LINE_LIMIT_EXCEEDED",
                                   "line exceeds maxLineBytes", SOME (getOffset ()))
                      else ()
                    val () = setPos vlen
                  in
                    loop ()
                  end
            end
      in
        SOME (loop ())
      end

  fun autoReadLine (r : auto_reader) : string option =
    let
      val () = checkAutoOpen r
    in
      case #backend r of
        AutoBgzf br => readLine br
      | AutoGzip st =>
          readLineFromChunked (
            #maxLineBytes (#limits r),
            fn () => refillGzip st,
            fn () => !(#outVec st),
            fn () => !(#outPos st),
            fn p => #outPos st := p,
            fn () => !(#srcPos st))
      | AutoPlain st =>
          readLineFromChunked (
            #maxLineBytes (#limits r),
            fn () => refillPlain st,
            fn () => !(#buf st),
            fn () => !(#bufPos st),
            fn p => #bufPos st := p,
            fn () => !(#srcPos st))
    end

  fun autoClose (r : auto_reader) : unit =
    if !(#closed r) then ()
    else
      (#closed r := true;
       case #backend r of
         AutoBgzf br => closeReader br
       | AutoGzip st =>
           (#outVec st := Word8Vector.fromList [];
            ByteSource.close (#src st)
              handle exn => wrapCompressError NONE exn)
       | AutoPlain st =>
           (#buf st := Word8Vector.fromList [];
            ByteSource.close (#src st)
              handle exn => wrapCompressError NONE exn))
end
