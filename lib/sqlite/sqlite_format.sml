(* file: lib/sqlite/sqlite_format.sml *)
(* Binary codecs for the SQLite 3 database file format, Huffman-free big-endian
   varints, record payloads, B-tree page headers, rollback journals, WAL frames,
   and `-shm` WAL-index headers.

   Implements: SQLITE_FORMAT *)
structure SqliteFormat :> SQLITE_FORMAT =
struct
  exception FormatError of string

  val headerMagic : string = "SQLite format 3\000"
  val headerSize : int = 100
  val minPageSize : int = 512
  val maxPageSize : int = 65536
  val lockByteOffset : Position.int = Position.fromInt 1073741824

  val journalMagic : Word8Vector.vector =
    Word8Vector.fromList [0wxD9, 0wxD5, 0wx05, 0wxF9, 0wx20, 0wxA1, 0wx63, 0wxD7]

  val walMagicLe : Word32.word = 0wx377F0682
  val walMagicBe : Word32.word = 0wx377F0683
  val walHeaderSize : int = 32
  val walFrameHeaderSize : int = 24
  val walIndexHdrSize : int = 136

  type db_header =
    {pageSize : int,
     writeVersion : int,
     readVersion : int,
     reservedSpace : int,
     maxEmbeddedPayloadFrac : int,
     minEmbeddedPayloadFrac : int,
     leafPayloadFrac : int,
     fileChangeCounter : Word32.word,
     databaseSizePages : Word32.word,
     firstFreelistTrunk : Word32.word,
     totalFreelistPages : Word32.word,
     schemaCookie : Word32.word,
     schemaFormat : Word32.word,
     defaultCacheSize : Int32.int,
     largestRootPage : Word32.word,
     textEncoding : SqliteValue.text_encoding,
     userVersion : Int32.int,
     incrementalVacuum : Word32.word,
     applicationId : Int32.int,
     versionValidFor : Word32.word,
     sqliteVersionNumber : Word32.word}

  datatype page_kind =
      InteriorIndex
    | InteriorTable
    | LeafIndex
    | LeafTable

  type btree_page_header =
    {kind : page_kind,
     firstFreeblock : int,
     cellCount : int,
     cellContentStart : int,
     fragmentedFreeBytes : int,
     rightMostChild : Word32.word option}

  type journal_header =
    {pageCount : Int32.int,
     nonce : Word32.word,
     initialDbPages : Word32.word,
     sectorSize : Word32.word,
     pageSize : Word32.word}

  type wal_header =
    {magic : Word32.word,
     formatVersion : Word32.word,
     pageSize : Word32.word,
     checkpointSeq : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     checksum1 : Word32.word,
     checksum2 : Word32.word}

  type wal_frame_header =
    {pageNo : Word32.word,
     dbSizeAfterCommit : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     checksum1 : Word32.word,
     checksum2 : Word32.word}

  type wal_index_header =
    {version : Word32.word,
     isInit : bool,
     bigEndCksum : bool,
     pageSize : int,
     mxFrame : Word32.word,
     nPage : Word32.word,
     frameCksum1 : Word32.word,
     frameCksum2 : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     cksum1 : Word32.word,
     cksum2 : Word32.word}

  fun isValidPageSize (ps : int) : bool =
    ps >= minPageSize andalso ps <= maxPageSize andalso
    Word.andb (Word.fromInt ps, Word.fromInt (ps - 1)) = 0w0

  fun defaultHeader {pageSize : int, encoding : SqliteValue.text_encoding} : db_header =
    if not (isValidPageSize pageSize) then
      raise FormatError ("invalid SQLite page size: " ^ Int.toString pageSize)
    else
      {pageSize = pageSize,
       writeVersion = 1,
       readVersion = 1,
       reservedSpace = 0,
       maxEmbeddedPayloadFrac = 64,
       minEmbeddedPayloadFrac = 32,
       leafPayloadFrac = 32,
       fileChangeCounter = 0w1,
       databaseSizePages = 0w0,
       firstFreelistTrunk = 0w0,
       totalFreelistPages = 0w0,
       schemaCookie = 0w0,
       schemaFormat = 0w4,
       defaultCacheSize = 0,
       largestRootPage = 0w0,
       textEncoding = encoding,
       userVersion = 0,
       incrementalVacuum = 0w0,
       applicationId = 0,
       versionValidFor = 0w1,
       sqliteVersionNumber = 0w3045001}

  fun decodeDbHeader (bytes : Word8Vector.vector) : db_header =
    if Word8Vector.length bytes < headerSize then
      raise FormatError "database header shorter than 100 bytes"
    else
      let
        fun checkMagic i =
          if i >= 16 then true
          else if Word8.toInt (Word8Vector.sub (bytes, i)) = Char.ord (String.sub (headerMagic, i)) then
            checkMagic (i + 1)
          else false
        val () = if checkMagic 0 then () else raise FormatError "invalid SQLite header magic"
        val rawPs = Binary.getU16BE (bytes, 16)
        val ps = if rawPs = 1 then maxPageSize else rawPs
        val () =
          if isValidPageSize ps then ()
          else raise FormatError ("invalid database page size: " ^ Int.toString ps)
        val wv = Binary.getU8 (bytes, 18)
        val rv = Binary.getU8 (bytes, 19)
        val () =
          if (wv = 1 orelse wv = 2) andalso (rv = 1 orelse rv = 2) then ()
          else raise FormatError "unsupported database format read/write version"
        val res = Binary.getU8 (bytes, 20)
        val () =
          if ps - res < 480 then raise FormatError "usable page size below 480"
          else ()
        val maxFrac = Binary.getU8 (bytes, 21)
        val minFrac = Binary.getU8 (bytes, 22)
        val leafFrac = Binary.getU8 (bytes, 23)
        val () =
          if maxFrac = 64 andalso minFrac = 32 andalso leafFrac = 32 then ()
          else raise FormatError "invalid SQLite payload fractions"
        val schemaFmt = Binary.getU32BE (bytes, 44)
        val () =
          if schemaFmt <= 0w4 then ()
          else raise FormatError "unsupported schema format number"
        val encWord = Binary.getU32BE (bytes, 56)
        val enc =
          if encWord = 0w1 then SqliteValue.Utf8
          else if encWord = 0w2 then SqliteValue.Utf16Le
          else if encWord = 0w3 then SqliteValue.Utf16Be
          else raise FormatError "invalid text encoding in database header"
      in
        {pageSize = ps,
         writeVersion = wv,
         readVersion = rv,
         reservedSpace = res,
         maxEmbeddedPayloadFrac = maxFrac,
         minEmbeddedPayloadFrac = minFrac,
         leafPayloadFrac = leafFrac,
         fileChangeCounter = Binary.getU32BE (bytes, 24),
         databaseSizePages = Binary.getU32BE (bytes, 28),
         firstFreelistTrunk = Binary.getU32BE (bytes, 32),
         totalFreelistPages = Binary.getU32BE (bytes, 36),
         schemaCookie = Binary.getU32BE (bytes, 40),
         schemaFormat = schemaFmt,
         defaultCacheSize = Binary.getI32BE (bytes, 48),
         largestRootPage = Binary.getU32BE (bytes, 52),
         textEncoding = enc,
         userVersion = Binary.getI32BE (bytes, 60),
         incrementalVacuum = Binary.getU32BE (bytes, 64),
         applicationId = Binary.getI32BE (bytes, 68),
         versionValidFor = Binary.getU32BE (bytes, 92),
         sqliteVersionNumber = Binary.getU32BE (bytes, 96)}
      end

  fun encodeDbHeader (hdr : db_header) : Word8Vector.vector =
    let
      val ps = #pageSize hdr
      val res = #reservedSpace hdr
      val () =
        if isValidPageSize ps then ()
        else raise FormatError ("invalid SQLite page size: " ^ Int.toString ps)
      val () =
        if (#writeVersion hdr = 1 orelse #writeVersion hdr = 2)
           andalso (#readVersion hdr = 1 orelse #readVersion hdr = 2) then ()
        else raise FormatError "invalid database format read/write version"
      val () =
        if #schemaFormat hdr <= 0w4 then ()
        else raise FormatError "unsupported schema format number"
      val () =
        if res >= 0 andalso res <= 255 andalso ps - res >= 480 then ()
        else raise FormatError "invalid reserved space in database header"
      val () =
        if #maxEmbeddedPayloadFrac hdr = 64
           andalso #minEmbeddedPayloadFrac hdr = 32
           andalso #leafPayloadFrac hdr = 32 then ()
        else raise FormatError "invalid SQLite payload fractions"
      val arr = Word8Array.array (headerSize, 0w0)
      fun copyMagic i =
        if i >= 16 then ()
        else
          (Word8Array.update (arr, i, Word8.fromInt (Char.ord (String.sub (headerMagic, i))));
           copyMagic (i + 1))
      val () = copyMagic 0
      val rawPs = if ps = maxPageSize then 1 else ps
      val () = Binary.setU16BE (arr, 16, rawPs)
      val () = Word8Array.update (arr, 18, Word8.fromInt (#writeVersion hdr))
      val () = Word8Array.update (arr, 19, Word8.fromInt (#readVersion hdr))
      val () = Word8Array.update (arr, 20, Word8.fromInt res)
      val () = Word8Array.update (arr, 21, Word8.fromInt (#maxEmbeddedPayloadFrac hdr))
      val () = Word8Array.update (arr, 22, Word8.fromInt (#minEmbeddedPayloadFrac hdr))
      val () = Word8Array.update (arr, 23, Word8.fromInt (#leafPayloadFrac hdr))
      val () = Binary.setU32BE (arr, 24, #fileChangeCounter hdr)
      val () = Binary.setU32BE (arr, 28, #databaseSizePages hdr)
      val () = Binary.setU32BE (arr, 32, #firstFreelistTrunk hdr)
      val () = Binary.setU32BE (arr, 36, #totalFreelistPages hdr)
      val () = Binary.setU32BE (arr, 40, #schemaCookie hdr)
      val () = Binary.setU32BE (arr, 44, #schemaFormat hdr)
      val () = Binary.setU32BE (arr, 48, Binary.int32ToWord32 (#defaultCacheSize hdr))
      val () = Binary.setU32BE (arr, 52, #largestRootPage hdr)
      val encWord =
        case #textEncoding hdr of
          SqliteValue.Utf8 => 0w1 : Word32.word
        | SqliteValue.Utf16Le => 0w2 : Word32.word
        | SqliteValue.Utf16Be => 0w3 : Word32.word
      val () = Binary.setU32BE (arr, 56, encWord)
      val () = Binary.setU32BE (arr, 60, Binary.int32ToWord32 (#userVersion hdr))
      val () = Binary.setU32BE (arr, 64, #incrementalVacuum hdr)
      val () = Binary.setU32BE (arr, 68, Binary.int32ToWord32 (#applicationId hdr))
      val () = Binary.setU32BE (arr, 92, #versionValidFor hdr)
      val () = Binary.setU32BE (arr, 96, #sqliteVersionNumber hdr)
    in
      Word8Array.vector arr
    end

  fun encodeVarint (w : Word64.word) : Word8Vector.vector =
    if Word64.>> (w, 0w56) <> (0w0 : Word64.word) then
      let
        fun hiByte shift =
          Word8.fromInt (0x80 + Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wx7F)))
        val b8 = Word8.fromInt (Word64.toInt (Word64.andb (w, 0wxFF)))
      in
        Word8Vector.fromList
          [hiByte 0w57, hiByte 0w50, hiByte 0w43, hiByte 0w36,
           hiByte 0w29, hiByte 0w22, hiByte 0w15, hiByte 0w8, b8]
      end
    else
      let
        val last = Word8.fromInt (Word64.toInt (Word64.andb (w, 0wx7F)))
        fun loop (rem : Word64.word, acc : Word8.word list) : Word8Vector.vector =
          if rem = (0w0 : Word64.word) then Word8Vector.fromList acc
          else
            let
              val b = Word8.fromInt (0x80 + Word64.toInt (Word64.andb (rem, 0wx7F)))
            in
              loop (Word64.>> (rem, 0w7), b :: acc)
            end
      in
        loop (Word64.>> (w, 0w7), [last])
      end

  fun decodeVarint (v : Word8Vector.vector, off : int) : Word64.word * int =
    let
      val n = Word8Vector.length v
      fun loop (i : int, acc : Word64.word) : Word64.word * int =
        if i >= n - off then raise FormatError "truncated varint"
        else
          let
            val b = Word8.toInt (Word8Vector.sub (v, off + i))
          in
            if i = 8 then
              (Word64.orb (Word64.<< (acc, 0w8), Word64.fromInt b), off + 9)
            else if b < 128 then
              (Word64.orb (Word64.<< (acc, 0w7), Word64.fromInt b), off + i + 1)
            else
              loop (i + 1, Word64.orb (Word64.<< (acc, 0w7), Word64.fromInt (b - 128)))
          end
    in
      if off < 0 orelse off >= n then raise FormatError "varint offset out of bounds"
      else loop (0, 0w0)
    end

  fun varintLength (w : Word64.word) : int =
    if Word64.>> (w, 0w56) <> (0w0 : Word64.word) then 9
    else if Word64.>> (w, 0w49) <> (0w0 : Word64.word) then 8
    else if Word64.>> (w, 0w42) <> (0w0 : Word64.word) then 7
    else if Word64.>> (w, 0w35) <> (0w0 : Word64.word) then 6
    else if Word64.>> (w, 0w28) <> (0w0 : Word64.word) then 5
    else if Word64.>> (w, 0w21) <> (0w0 : Word64.word) then 4
    else if Word64.>> (w, 0w14) <> (0w0 : Word64.word) then 3
    else if Word64.>> (w, 0w7) <> (0w0 : Word64.word) then 2
    else 1

  fun pushVarint (buf : ByteBuf.t, w : Word64.word) : unit =
    if Word64.>> (w, 0w56) <> (0w0 : Word64.word) then
      let
        fun pushHi shift =
          ByteBuf.pushByte (buf,
            Word8.fromInt (0x80 + Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wx7F))))
      in
        pushHi 0w57; pushHi 0w50; pushHi 0w43; pushHi 0w36;
        pushHi 0w29; pushHi 0w22; pushHi 0w15; pushHi 0w8;
        ByteBuf.pushByte (buf, Word8.fromInt (Word64.toInt (Word64.andb (w, 0wxFF))))
      end
    else
      let
        val len = varintLength w
        fun loop k =
          if k = 0 then
            ByteBuf.pushByte (buf, Word8.fromInt (Word64.toInt (Word64.andb (w, 0wx7F))))
          else
            let
              val shift = Word.fromInt (k * 7)
              val b = Word8.fromInt (0x80 + Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wx7F)))
            in
              ByteBuf.pushByte (buf, b);
              loop (k - 1)
            end
      in
        loop (len - 1)
      end

  fun pushSignedBE (buf : ByteBuf.t, x : Int64.int, k : int) : unit =
    let
      val w = Word64.fromLargeInt (Int64.toLarge x)
      fun loop i =
        if i < 0 then ()
        else
          let
            val b = Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (i * 8)), 0wxFF)))
          in
            (ByteBuf.pushByte (buf, b); loop (i - 1))
          end
    in
      loop (k - 1)
    end

  fun readSignedBE (v : Word8Vector.vector, off : int, k : int) : Int64.int =
    let
      val first = Word8.toInt (Word8Vector.sub (v, off))
      val init : Word64.word =
        if first >= 128 then Word64.notb (0w0 : Word64.word) else 0w0
      fun loop (i : int, acc : Word64.word) : Int64.int =
        if i >= k then Int64.fromLarge (Word64.toLargeIntX acc)
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, off + i)))
          in
            loop (i + 1, Word64.orb (Word64.<< (acc, 0w8), b))
          end
    in
      loop (0, init)
    end

  fun encodeTextBytes (enc : SqliteValue.text_encoding, s : string) : Word8Vector.vector =
    case enc of
      SqliteValue.Utf8 => Byte.stringToBytes s
    | SqliteValue.Utf16Le =>
        (Encoding.encodeString (Encoding.Utf16LE, s)
         handle Encoding.EncodingError {message, ...} => raise FormatError message)
    | SqliteValue.Utf16Be =>
        (Encoding.encodeString (Encoding.Utf16BE, s)
         handle Encoding.EncodingError {message, ...} => raise FormatError message)

  fun decodeTextBytes (enc : SqliteValue.text_encoding, v : Word8Vector.vector) : string =
    case enc of
      SqliteValue.Utf8 => Byte.bytesToString v
    | SqliteValue.Utf16Le => Encoding.decodeBytesWith (Encoding.Utf16LE, Encoding.Replace, v)
    | SqliteValue.Utf16Be => Encoding.decodeBytesWith (Encoding.Utf16BE, Encoding.Replace, v)

  fun encodeRecord (enc : SqliteValue.text_encoding, vals : SqliteValue.value list) : Word8Vector.vector =
    let
      datatype col_repr =
          RepEmpty of Word64.word
        | RepInt of Word64.word * int * Int64.int
        | RepReal of real
        | RepBytes of Word64.word * Word8Vector.vector

      fun classify (v : SqliteValue.value) : col_repr =
        case v of
          SqliteValue.Null => RepEmpty 0w0
        | SqliteValue.Int i =>
            if i = (0 : Int64.int) then RepEmpty 0w8
            else if i = (1 : Int64.int) then RepEmpty 0w9
            else if i >= (~128 : Int64.int) andalso i <= (127 : Int64.int) then RepInt (0w1, 1, i)
            else if i >= (~32768 : Int64.int) andalso i <= (32767 : Int64.int) then RepInt (0w2, 2, i)
            else if i >= (~8388608 : Int64.int) andalso i <= (8388607 : Int64.int) then RepInt (0w3, 3, i)
            else if i >= (~2147483648 : Int64.int) andalso i <= (2147483647 : Int64.int) then RepInt (0w4, 4, i)
            else if i >= (~140737488355328 : Int64.int) andalso i <= (140737488355327 : Int64.int) then RepInt (0w5, 6, i)
            else RepInt (0w6, 8, i)
        | SqliteValue.Real r =>
            if Real.isNan r then RepEmpty 0w0 else RepReal r
        | SqliteValue.Blob b =>
            RepBytes (Word64.+ (0w12, Word64.<< (Word64.fromInt (Word8Vector.length b), 0w1)), b)
        | SqliteValue.Text s =>
            let val bs = encodeTextBytes (enc, s)
            in RepBytes (Word64.+ (0w13, Word64.<< (Word64.fromInt (Word8Vector.length bs), 0w1)), bs)
            end

      val reps = List.map classify vals
      val stLen = ref 0
      val dataSize = ref 0
      val () = List.app (fn r =>
        case r of
          RepEmpty st => stLen := !stLen + varintLength st
        | RepInt (st, k, _) =>
            (stLen := !stLen + varintLength st;
             dataSize := !dataSize + k)
        | RepReal _ =>
            (stLen := !stLen + 1;
             dataSize := !dataSize + 8)
        | RepBytes (st, bs) =>
            (stLen := !stLen + varintLength st;
             dataSize := !dataSize + Word8Vector.length bs)) reps

      val stBytes = !stLen

      fun findHdrLen (guessLen : int) : Word64.word * int =
        let
          val hdrTotal = Word64.fromInt (guessLen + stBytes)
          val vlen = varintLength hdrTotal
        in
          if vlen = guessLen then (hdrTotal, vlen)
          else findHdrLen vlen
        end

      val (hdrTotalW, hdrVLen) = findHdrLen 1
      val out = ByteBuf.new (hdrVLen + stBytes + !dataSize)
      val () = pushVarint (out, hdrTotalW)
      val () = List.app (fn r =>
        case r of
          RepEmpty st => pushVarint (out, st)
        | RepInt (st, _, _) => pushVarint (out, st)
        | RepReal _ => ByteBuf.pushByte (out, 0w7)
        | RepBytes (st, _) => pushVarint (out, st)) reps
      val () = List.app (fn r =>
        case r of
          RepEmpty _ => ()
        | RepInt (_, k, x) => pushSignedBE (out, x, k)
        | RepReal x => ByteBuf.pushBytes (out, BinaryFloat.encodeF64 (Binary.BigEndian, x))
        | RepBytes (_, bs) => ByteBuf.pushBytes (out, bs)) reps
    in
      ByteBuf.toVector out
    end

  fun decodeRecord (enc : SqliteValue.text_encoding, bytes : Word8Vector.vector) : SqliteValue.value list =
    let
      val len = Word8Vector.length bytes
      val (hdrSizeW, pos0) = decodeVarint (bytes, 0)
      val hdrSize =
        if hdrSizeW < (Word64.fromInt pos0) orelse hdrSizeW > Word64.fromInt len then
          raise FormatError "invalid SQLite record header size"
        else Word64.toInt hdrSizeW

      fun readSerialTypes (pos : int, acc : Word64.word list) : Word64.word list =
        if pos = hdrSize then List.rev acc
        else if pos > hdrSize then raise FormatError "corrupt SQLite record serial type header"
        else
          let val (st, nextPos) = decodeVarint (bytes, pos)
          in readSerialTypes (nextPos, st :: acc)
          end

      val sts = readSerialTypes (pos0, [])

      fun sliceVec (off : int, n : int) : Word8Vector.vector =
        Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, off, SOME n))

      fun readValues (stList : Word64.word list, dataOff : int, acc : SqliteValue.value list) : SqliteValue.value list =
        case stList of
          [] => List.rev acc
        | st :: rest =>
            if st = (0w0 : Word64.word) then readValues (rest, dataOff, SqliteValue.Null :: acc)
            else if st = (0w8 : Word64.word) then readValues (rest, dataOff, SqliteValue.Int (0 : Int64.int) :: acc)
            else if st = (0w9 : Word64.word) then readValues (rest, dataOff, SqliteValue.Int (1 : Int64.int) :: acc)
            else if st = (0w1 : Word64.word) then
              if 1 > len - dataOff then raise FormatError "truncated record int8"
              else readValues (rest, dataOff + 1, SqliteValue.Int (readSignedBE (bytes, dataOff, 1)) :: acc)
            else if st = (0w2 : Word64.word) then
              if 2 > len - dataOff then raise FormatError "truncated record int16"
              else readValues (rest, dataOff + 2, SqliteValue.Int (readSignedBE (bytes, dataOff, 2)) :: acc)
            else if st = (0w3 : Word64.word) then
              if 3 > len - dataOff then raise FormatError "truncated record int24"
              else readValues (rest, dataOff + 3, SqliteValue.Int (readSignedBE (bytes, dataOff, 3)) :: acc)
            else if st = (0w4 : Word64.word) then
              if 4 > len - dataOff then raise FormatError "truncated record int32"
              else readValues (rest, dataOff + 4, SqliteValue.Int (readSignedBE (bytes, dataOff, 4)) :: acc)
            else if st = (0w5 : Word64.word) then
              if 6 > len - dataOff then raise FormatError "truncated record int48"
              else readValues (rest, dataOff + 6, SqliteValue.Int (readSignedBE (bytes, dataOff, 6)) :: acc)
            else if st = (0w6 : Word64.word) then
              if 8 > len - dataOff then raise FormatError "truncated record int64"
              else readValues (rest, dataOff + 8, SqliteValue.Int (readSignedBE (bytes, dataOff, 8)) :: acc)
            else if st = (0w7 : Word64.word) then
              if 8 > len - dataOff then raise FormatError "truncated record float64"
              else
                let
                  val r = BinaryFloat.getF64BE (bytes, dataOff)
                  val v = if Real.isNan r then SqliteValue.Null else SqliteValue.Real r
                in
                  readValues (rest, dataOff + 8, v :: acc)
                end
            else if st < (0w12 : Word64.word) then
              raise FormatError "reserved SQLite record serial type"
            else
              let
                val isText = Word64.andb (st, 0w1) = (0w1 : Word64.word)
                val nW = Word64.>> (Word64.- (st, if isText then 0w13 else 0w12), 0w1)
              in
                if nW > Word64.fromInt (len - dataOff) then
                  raise FormatError "truncated record blob/text payload"
                else
                  let
                    val n = Word64.toInt nW
                    val payload = sliceVec (dataOff, n)
                    val v =
                      if isText then SqliteValue.Text (decodeTextBytes (enc, payload))
                      else SqliteValue.Blob payload
                  in
                    readValues (rest, dataOff + n, v :: acc)
                  end
              end
    in
      readValues (sts, hdrSize, [])
    end

  fun decodePageHeader (page : Word8Vector.vector, hdrOff : int) : btree_page_header =
    let
      val len = Word8Vector.length page
      val () =
        if hdrOff >= 0 andalso hdrOff <= len andalso 8 <= len - hdrOff then ()
        else raise FormatError "truncated B-tree page header"
      val tag = Binary.getU8 (page, hdrOff)
      val (kind, isInterior) =
        if tag = 0x02 then (InteriorIndex, true)
        else if tag = 0x05 then (InteriorTable, true)
        else if tag = 0x0A then (LeafIndex, false)
        else if tag = 0x0D then (LeafTable, false)
        else raise FormatError ("invalid B-tree page kind: " ^ Int.toString tag)
      val firstFreeblock = Binary.getU16BE (page, hdrOff + 1)
      val cellCount = Binary.getU16BE (page, hdrOff + 3)
      val rawStart = Binary.getU16BE (page, hdrOff + 5)
      val cellContentStart = if rawStart = 0 then maxPageSize else rawStart
      val fragmentedFreeBytes = Binary.getU8 (page, hdrOff + 7)
      val rightMostChild =
        if isInterior then
          if 12 > len - hdrOff then raise FormatError "truncated interior B-tree page header"
          else SOME (Binary.getU32BE (page, hdrOff + 8))
        else NONE
    in
      {kind = kind,
       firstFreeblock = firstFreeblock,
       cellCount = cellCount,
       cellContentStart = cellContentStart,
       fragmentedFreeBytes = fragmentedFreeBytes,
       rightMostChild = rightMostChild}
    end

  fun encodePageHeader (hdr : btree_page_header) : Word8Vector.vector =
    let
      val (tag, isInterior) =
        case #kind hdr of
          InteriorIndex => (0x02, true)
        | InteriorTable => (0x05, true)
        | LeafIndex => (0x0A, false)
        | LeafTable => (0x0D, false)
      val () =
        if #firstFreeblock hdr < 0 orelse #firstFreeblock hdr > 65535 then
          raise FormatError "invalid B-tree firstFreeblock"
        else if #cellCount hdr < 0 orelse #cellCount hdr > 65535 then
          raise FormatError "invalid B-tree cellCount"
        else if #cellContentStart hdr < 0 orelse #cellContentStart hdr > maxPageSize then
          raise FormatError "invalid B-tree cellContentStart"
        else if #fragmentedFreeBytes hdr < 0 orelse #fragmentedFreeBytes hdr > 255 then
          raise FormatError "invalid B-tree fragmentedFreeBytes"
        else ()
      val sz = if isInterior then 12 else 8
      val arr = Word8Array.array (sz, 0w0)
      val () = Word8Array.update (arr, 0, Word8.fromInt tag)
      val () = Binary.setU16BE (arr, 1, #firstFreeblock hdr)
      val () = Binary.setU16BE (arr, 3, #cellCount hdr)
      val rawStart = if #cellContentStart hdr = maxPageSize then 0 else #cellContentStart hdr
      val () = Binary.setU16BE (arr, 5, rawStart)
      val () = Word8Array.update (arr, 7, Word8.fromInt (#fragmentedFreeBytes hdr))
      val () =
        case (isInterior, #rightMostChild hdr) of
          (true, SOME rmc) => Binary.setU32BE (arr, 8, rmc)
        | (true, NONE) => raise FormatError "interior B-tree page header missing rightMostChild"
        | (false, NONE) => ()
        | (false, SOME _) => raise FormatError "leaf B-tree page header cannot have rightMostChild"
    in
      Word8Array.vector arr
    end

  fun pageChecksum (page : Word8Vector.vector, nonce : Word32.word) : Word32.word =
    let
      val n = Word8Vector.length page
      fun loop (i : int, ck : Word32.word) : Word32.word =
        if i <= 0 then ck
        else
          let val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (page, i)))
          in loop (i - 200, Word32.+ (ck, b))
          end
    in
      loop (n - 200, nonce)
    end

  fun walChecksum (bigEnd : bool, buf : Word8Vector.vector, off : int, len : int,
                   (s0, s1) : Word32.word * Word32.word) : Word32.word * Word32.word =
    let
      val bufLen = Word8Vector.length buf
      val () =
        if off >= 0 andalso len >= 0 andalso off <= bufLen andalso len <= bufLen - off andalso len mod 8 = 0 then ()
        else raise FormatError "invalid WAL checksum slice"
      val stop = off + len
      fun loop (i : int, a : Word32.word, b : Word32.word) : Word32.word * Word32.word =
        if i >= stop then (a, b)
        else
          let
            val x0 = if bigEnd then Binary.getU32BE (buf, i) else Binary.getU32LE (buf, i)
            val x1 = if bigEnd then Binary.getU32BE (buf, i + 4) else Binary.getU32LE (buf, i + 4)
            val a' = Word32.+ (Word32.+ (a, x0), b)
            val b' = Word32.+ (Word32.+ (b, x1), a')
          in
            loop (i + 8, a', b')
          end
    in
      loop (off, s0, s1)
    end

  fun encodeJournalHeader (hdr : journal_header) : Word8Vector.vector =
    let
      val arr = Word8Array.array (28, 0w0)
      val () = Word8Array.copyVec {src = journalMagic, dst = arr, di = 0}
      val () = Binary.setU32BE (arr, 8, Binary.int32ToWord32 (#pageCount hdr))
      val () = Binary.setU32BE (arr, 12, #nonce hdr)
      val () = Binary.setU32BE (arr, 16, #initialDbPages hdr)
      val () = Binary.setU32BE (arr, 20, #sectorSize hdr)
      val () = Binary.setU32BE (arr, 24, #pageSize hdr)
    in
      Word8Array.vector arr
    end

  fun decodeJournalHeader (buf : Word8Vector.vector) : journal_header option =
    if Word8Vector.length buf < 28 then NONE
    else
      let
        fun matchMagic i =
          if i >= 8 then true
          else if Word8Vector.sub (buf, i) = Word8Vector.sub (journalMagic, i) then matchMagic (i + 1)
          else false
      in
        if not (matchMagic 0) then NONE
        else
          SOME
            {pageCount = Binary.getI32BE (buf, 8),
             nonce = Binary.getU32BE (buf, 12),
             initialDbPages = Binary.getU32BE (buf, 16),
             sectorSize = Binary.getU32BE (buf, 20),
             pageSize = Binary.getU32BE (buf, 24)}
      end

  fun encodeWalHeader (hdr : wal_header) : Word8Vector.vector =
    let
      val magic = #magic hdr
      val bigEnd =
        if magic = walMagicBe then true
        else if magic = walMagicLe then false
        else raise FormatError "invalid WAL magic number"
      val arr = Word8Array.array (walHeaderSize, 0w0)
      val () = Binary.setU32BE (arr, 0, magic)
      val () = Binary.setU32BE (arr, 4, #formatVersion hdr)
      val () = Binary.setU32BE (arr, 8, #pageSize hdr)
      val () = Binary.setU32BE (arr, 12, #checkpointSeq hdr)
      val () = Binary.setU32BE (arr, 16, #salt1 hdr)
      val () = Binary.setU32BE (arr, 20, #salt2 hdr)
      val prefixVec = Word8Array.vector arr
      val (c1, c2) = walChecksum (bigEnd, prefixVec, 0, 24, (0w0, 0w0))
      val () = Binary.setU32BE (arr, 24, c1)
      val () = Binary.setU32BE (arr, 28, c2)
    in
      Word8Array.vector arr
    end

  fun decodeWalHeader (buf : Word8Vector.vector) : wal_header option =
    if Word8Vector.length buf < walHeaderSize then NONE
    else
      let
        val magic = Binary.getU32BE (buf, 0)
        val bigEndOpt =
          if magic = walMagicBe then SOME true
          else if magic = walMagicLe then SOME false
          else NONE
      in
        case bigEndOpt of
          NONE => NONE
        | SOME bigEnd =>
            let
              val c1 = Binary.getU32BE (buf, 24)
              val c2 = Binary.getU32BE (buf, 28)
              val (ec1, ec2) = walChecksum (bigEnd, buf, 0, 24, (0w0, 0w0))
            in
              if c1 = ec1 andalso c2 = ec2 then
                SOME
                  {magic = magic,
                   formatVersion = Binary.getU32BE (buf, 4),
                   pageSize = Binary.getU32BE (buf, 8),
                   checkpointSeq = Binary.getU32BE (buf, 12),
                   salt1 = Binary.getU32BE (buf, 16),
                   salt2 = Binary.getU32BE (buf, 20),
                   checksum1 = c1,
                   checksum2 = c2}
              else NONE
            end
      end

  fun encodeWalFrameHeader (hdr : wal_frame_header) : Word8Vector.vector =
    let
      val arr = Word8Array.array (walFrameHeaderSize, 0w0)
      val () = Binary.setU32BE (arr, 0, #pageNo hdr)
      val () = Binary.setU32BE (arr, 4, #dbSizeAfterCommit hdr)
      val () = Binary.setU32BE (arr, 8, #salt1 hdr)
      val () = Binary.setU32BE (arr, 12, #salt2 hdr)
      val () = Binary.setU32BE (arr, 16, #checksum1 hdr)
      val () = Binary.setU32BE (arr, 20, #checksum2 hdr)
    in
      Word8Array.vector arr
    end

  fun decodeWalFrameHeader (buf : Word8Vector.vector, off : int) : wal_frame_header =
    let
      val len = Word8Vector.length buf
    in
      if off < 0 orelse off > len orelse walFrameHeaderSize > len - off then
        raise FormatError "truncated WAL frame header"
      else
        {pageNo = Binary.getU32BE (buf, off),
         dbSizeAfterCommit = Binary.getU32BE (buf, off + 4),
         salt1 = Binary.getU32BE (buf, off + 8),
         salt2 = Binary.getU32BE (buf, off + 12),
         checksum1 = Binary.getU32BE (buf, off + 16),
         checksum2 = Binary.getU32BE (buf, off + 20)}
    end

  fun encodeWalIndexHeader (hdr : wal_index_header) : Word8Vector.vector =
    let
      val ps = #pageSize hdr
      val () =
        if ps = 0 orelse isValidPageSize ps then ()
        else raise FormatError ("invalid WAL-index page size: " ^ Int.toString ps)
      val rawPs = if ps = maxPageSize then 1 else ps
      val arr = Word8Array.array (48, 0w0)
      val () = Binary.setU32LE (arr, 0, #version hdr)
      val () = Binary.setU32LE (arr, 4, 0w0)
      val () = Binary.setU32LE (arr, 8, 0w0)
      val () = Word8Array.update (arr, 12, if #isInit hdr then 0w1 else 0w0)
      val () = Word8Array.update (arr, 13, if #bigEndCksum hdr then 0w1 else 0w0)
      val () = Binary.setU16LE (arr, 14, rawPs)
      val () = Binary.setU32LE (arr, 16, #mxFrame hdr)
      val () = Binary.setU32LE (arr, 20, #nPage hdr)
      val () = Binary.setU32LE (arr, 24, #frameCksum1 hdr)
      val () = Binary.setU32LE (arr, 28, #frameCksum2 hdr)
      val () = Binary.setU32BE (arr, 32, #salt1 hdr)
      val () = Binary.setU32BE (arr, 36, #salt2 hdr)
      val prefixVec = Word8Array.vector arr
      val (c1, c2) = walChecksum (false, prefixVec, 0, 40, (0w0, 0w0))
      val () = Binary.setU32LE (arr, 40, c1)
      val () = Binary.setU32LE (arr, 44, c2)
    in
      Word8Array.vector arr
    end

  fun decodeWalIndexHeader (buf : Word8Vector.vector, off : int) : wal_index_header option =
    let
      val len = Word8Vector.length buf
    in
      if off < 0 orelse off > len orelse 48 > len - off then NONE
      else
        let
          val c1 = Binary.getU32LE (buf, off + 40)
          val c2 = Binary.getU32LE (buf, off + 44)
          val (ec1, ec2) = walChecksum (false, buf, off, 40, (0w0, 0w0))
        in
          if c1 <> ec1 orelse c2 <> ec2 then NONE
          else
            let
              val version = Binary.getU32LE (buf, off)
              val isInitByte = Binary.getU8 (buf, off + 12)
              val bigEndByte = Binary.getU8 (buf, off + 13)
              val rawPs = Binary.getU16LE (buf, off + 14)
              val ps = if rawPs = 1 then maxPageSize else rawPs
              val isInit = isInitByte <> 0
              val mxFrame = Binary.getU32LE (buf, off + 16)
            in
              if version <> 0w3007000 then NONE
              else if isInit andalso not (isValidPageSize ps) andalso not (ps = 0 andalso mxFrame = 0w0) then NONE
              else
                SOME
                  {version = version,
                   isInit = isInit,
                   bigEndCksum = bigEndByte <> 0,
                   pageSize = ps,
                   mxFrame = mxFrame,
                   nPage = Binary.getU32LE (buf, off + 20),
                   frameCksum1 = Binary.getU32LE (buf, off + 24),
                   frameCksum2 = Binary.getU32LE (buf, off + 28),
                   salt1 = Binary.getU32BE (buf, off + 32),
                   salt2 = Binary.getU32BE (buf, off + 36),
                   cksum1 = c1,
                   cksum2 = c2}
            end
        end
    end
end
