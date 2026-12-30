(* Classic TIFF 6.0 (0x002A) and 64-bit BigTIFF (0x002B) binary IFD parser,
   cycle and bounds checker, Exif sub-IFD bridge, and multi-page writer. *)
structure TiffIfd =
struct
  datatype byte_order = datatype Binary.order

  datatype err_kind =
      EInvalidHeader
    | EInvalidIfd
    | ECyclicIfd
    | EMissingRequiredTag
    | EUnsupportedCompression
    | EUnsupportedLegacyJpeg6
    | EUnsupportedPhotometric
    | EUnsupportedBitDepth
    | EDecompressionFailed
    | ELimitExceeded
    | ETruncatedData

  exception InternalError of err_kind * int option * string

  type raw_tag = {
    tag : int,
    fieldType : int,
    count : int,
    bytes : Word8Vector.vector
  }

  type parsed_ifd = {
    offset : int,
    tags : raw_tag list
  }

  type page_write = {
    tags : raw_tag list,
    chunkOffsetsTag : int,
    chunks : Word8Vector.vector list,
    exifSub : raw_tag list option,
    interopSub : raw_tag list option,
    gpsSub : raw_tag list option
  }

  val maxIntVal : int =
    case Int.maxInt of
      SOME m => m
    | NONE => 1073741823

  val maxEntriesPerIfd : int = 65535

  (* Standard TIFF tag numbers *)
  val tagImageWidth = 256
  val tagImageLength = 257
  val tagBitsPerSample = 258
  val tagCompression = 259
  val tagPhotometric = 262
  val tagFillOrder = 266
  val tagImageDescription = 270
  val tagMake = 271
  val tagModel = 272
  val tagStripOffsets = 273
  val tagOrientation = 274
  val tagSamplesPerPixel = 277
  val tagRowsPerStrip = 278
  val tagStripByteCounts = 279
  val tagXResolution = 282
  val tagYResolution = 283
  val tagPlanarConfig = 284
  val tagT4Options = 292
  val tagT6Options = 293
  val tagResolutionUnit = 296
  val tagSoftware = 305
  val tagDateTime = 306
  val tagArtist = 315
  val tagPredictor = 317
  val tagColorMap = 320
  val tagTileWidth = 322
  val tagTileLength = 323
  val tagTileOffsets = 324
  val tagTileByteCounts = 325
  val tagInkSet = 332
  val tagExtraSamples = 338
  val tagSampleFormat = 339
  val tagJpegTables = 347
  val tagYCbCrCoefficients = 529
  val tagYCbCrSubSampling = 530
  val tagYCbCrPositioning = 531
  val tagReferenceBlackWhite = 532
  val tagCopyright = 33432
  val tagExifIfd = 34665
  val tagIccProfile = 34675
  val tagGpsIfd = 34853
  val tagInteropIfd = 40965

  fun fail (k : err_kind, off : int option, msg : string) : 'a =
    raise InternalError (k, off, msg)

  (* ---- Overflow-safe binary readers and writers (via lib/binary) ---- *)

  fun u8 (v : Word8Vector.vector, off : int) : int =
    Binary.getU8 (v, off)

  fun u16 (order : byte_order, v : Word8Vector.vector, off : int) : int =
    Binary.getU16 order (v, off)

  fun i16 (order : byte_order, v : Word8Vector.vector, off : int) : int =
    Binary.getI16 order (v, off)

  fun u32w (order : byte_order, v : Word8Vector.vector, off : int) : Word32.word =
    Binary.getU32 order (v, off)

  fun w32ToW64 (w : Word32.word) : Word64.word =
    let
      val hi = Word32.toInt (Word32.>> (w, 0w16))
      val lo = Word32.toInt (Word32.andb (w, 0wxFFFF))
    in
      Word64.orb (Word64.<< (Word64.fromInt hi, 0w16), Word64.fromInt lo)
    end

  fun w64Low32 (w : Word64.word) : Word32.word =
    let
      val hi = Word64.toInt (Word64.andb (Word64.>> (w, 0w16), 0wxFFFF))
      val lo = Word64.toInt (Word64.andb (w, 0wxFFFF))
    in
      Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo)
    end

  fun u64w (order : byte_order, v : Word8Vector.vector, off : int) : Word64.word =
    let
      val (lo, hi) =
        case order of
          LittleEndian => (Binary.getU32LE (v, off), Binary.getU32LE (v, off + 4))
        | BigEndian => (Binary.getU32BE (v, off + 4), Binary.getU32BE (v, off))
    in
      Word64.orb (Word64.<< (w32ToW64 hi, 0w32), w32ToW64 lo)
    end

  fun w64ToIntChecked (w : Word64.word, off : int option, maxAllowed : int,
                       err : err_kind, msg : string) : int =
    if maxAllowed < 0 orelse Word64.> (w, Word64.fromInt maxAllowed) then
      fail (err, off, msg)
    else
      Word64.toInt w

  val word32ToInt32 = Binary.word32ToInt32
  val int32ToWord32 = Binary.int32ToWord32
  val word32ToReal = Binary.word32ToReal

  fun writeU16 (order : byte_order, arr : Word8Array.array, off : int, n : int) : unit =
    Binary.setU16 order (arr, off, n)

  fun writeU32w (order : byte_order, arr : Word8Array.array, off : int, w : Word32.word) : unit =
    Binary.setU32 order (arr, off, w)

  fun writeU64w (order : byte_order, arr : Word8Array.array, off : int, w : Word64.word) : unit =
    let
      val lo = w64Low32 w
      val hi = w64Low32 (Word64.>> (w, 0w32))
    in
      case order of
        LittleEndian => (Binary.setU32LE (arr, off, lo); Binary.setU32LE (arr, off + 4, hi))
      | BigEndian => (Binary.setU32BE (arr, off, hi); Binary.setU32BE (arr, off + 4, lo))
    end

  fun sliceBytes (v : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  fun elemSize (bigTiff : bool, fieldType : int) : int option =
    case Exif.fieldTypeSize fieldType of
      SOME n => SOME n
    | NONE =>
        (case fieldType of
           11 => SOME 4   (* FLOAT *)
         | 12 => SOME 8   (* DOUBLE *)
         | 16 => if bigTiff then SOME 8 else NONE  (* LONG8 *)
         | 17 => if bigTiff then SOME 8 else NONE  (* SLONG8 *)
         | 18 => if bigTiff then SOME 8 else NONE  (* IFD8 *)
         | _ => NONE)

  fun isStructuralTag (tag : int) : bool =
    tag = tagImageWidth orelse tag = tagImageLength orelse tag = tagBitsPerSample
    orelse tag = tagCompression orelse tag = tagPhotometric orelse tag = tagFillOrder
    orelse tag = tagStripOffsets orelse tag = tagOrientation orelse tag = tagSamplesPerPixel
    orelse tag = tagRowsPerStrip orelse tag = tagStripByteCounts orelse tag = tagPlanarConfig
    orelse tag = tagT4Options orelse tag = tagT6Options orelse tag = tagPredictor
    orelse tag = tagColorMap orelse tag = tagTileWidth orelse tag = tagTileLength
    orelse tag = tagTileOffsets orelse tag = tagTileByteCounts orelse tag = tagInkSet
    orelse tag = tagExtraSamples orelse tag = tagSampleFormat
    orelse tag = tagYCbCrCoefficients orelse tag = tagYCbCrSubSampling
    orelse tag = tagYCbCrPositioning orelse tag = tagReferenceBlackWhite

  fun isDedicatedMetadataTag (tag : int) : bool =
    tag = tagXResolution orelse tag = tagYResolution orelse tag = tagResolutionUnit
    orelse tag = tagExifIfd orelse tag = tagIccProfile orelse tag = tagGpsIfd

  fun isExifIfd0CameraTag (tag : int) : bool =
    tag = tagImageDescription orelse tag = tagMake orelse tag = tagModel
    orelse tag = tagSoftware orelse tag = tagDateTime orelse tag = tagArtist
    orelse tag = tagCopyright

  (* ---- Header and IFD Parsing ---- *)

  fun parseHeader (bytes : Word8Vector.vector)
      : {order : byte_order, bigTiff : bool, headerSize : int, firstIfdOff : int} =
    let
      val len = Word8Vector.length bytes
      val () =
        if len < 8 then
          fail (ETruncatedData, SOME 0, "TIFF header truncated (need at least 8 bytes)")
        else ()
      val b0 = Word8Vector.sub (bytes, 0)
      val b1 = Word8Vector.sub (bytes, 1)
      val order =
        if b0 = 0wx49 andalso b1 = 0wx49 then LittleEndian
        else if b0 = 0wx4D andalso b1 = 0wx4D then BigEndian
        else fail (EInvalidHeader, SOME 0, "invalid TIFF byte-order mark (expected 'II' or 'MM')")
      val magic = u16 (order, bytes, 2)
    in
      if magic = 42 then
        let
          val offW = w32ToW64 (u32w (order, bytes, 4))
          val () =
            if offW = 0w0 then
              fail (EInvalidIfd, SOME 4, "TIFF header has zero first-IFD offset")
            else ()
          val off = w64ToIntChecked (offW, SOME 4, maxIntVal, EInvalidIfd,
                                     "Classic TIFF first-IFD offset exceeds addressable range")
          val () =
            if off < 8 then
              fail (EInvalidIfd, SOME 4, "Classic TIFF first-IFD offset points inside header")
            else if off >= len then
              fail (ETruncatedData, SOME 4, "Classic TIFF first-IFD offset beyond end of file")
            else ()
        in
          {order = order, bigTiff = false, headerSize = 8, firstIfdOff = off}
        end
      else if magic = 43 then
        let
          val () =
            if len < 16 then
              fail (ETruncatedData, SOME 0, "BigTIFF header truncated (need 16 bytes)")
            else ()
          val offSize = u16 (order, bytes, 4)
          val reserved = u16 (order, bytes, 6)
          val () =
            if offSize <> 8 then
              fail (EInvalidHeader, SOME 4, "BigTIFF offset byte size must be 8")
            else if reserved <> 0 then
              fail (EInvalidHeader, SOME 6, "BigTIFF reserved header field must be 0")
            else ()
          val offW = u64w (order, bytes, 8)
          val () =
            if offW = 0w0 then
              fail (EInvalidIfd, SOME 8, "BigTIFF header has zero first-IFD offset")
            else ()
          val off = w64ToIntChecked (offW, SOME 8, maxIntVal, EInvalidIfd,
                                     "BigTIFF first-IFD offset exceeds addressable range")
          val () =
            if off < 16 then
              fail (EInvalidIfd, SOME 8, "BigTIFF first-IFD offset points inside header")
            else if off >= len then
              fail (ETruncatedData, SOME 8, "BigTIFF first-IFD offset beyond end of file")
            else ()
        in
          {order = order, bigTiff = true, headerSize = 16, firstIfdOff = off}
        end
      else
        fail (EInvalidHeader, SOME 2,
              "invalid TIFF magic number (expected 0x002A or 0x002B)")
    end

  fun isVisited (visited : IntSet.set, off : int) : bool =
    IntSet.member (visited, off)

  fun accountMeta (metaRef : int ref, maxMeta : int, n : int, off : int) : unit =
    if maxMeta < 0 orelse n > maxMeta - !metaRef then
      fail (ELimitExceeded, SOME off, "TIFF metadata bytes exceed maxMetadataBytes limit")
    else
      metaRef := !metaRef + n

  fun checkStructuralTagLimit (tag : int, valCount : int, totalBytes : int,
                               structRef : int ref, maxStructBytes : int, off : int) : unit =
    let
      val () =
        if tag = tagColorMap then
          if totalBytes > 3 * 65536 * 2 then
            fail (ELimitExceeded, SOME off, "TIFF ColorMap tag exceeds maximum size")
          else ()
        else if tag = tagStripOffsets orelse tag = tagStripByteCounts
                orelse tag = tagTileOffsets orelse tag = tagTileByteCounts then
          ()
        else if tag = tagBitsPerSample orelse tag = tagSampleFormat orelse tag = tagExtraSamples then
          if valCount > 4096 then
            fail (ELimitExceeded, SOME off, "TIFF per-sample structural tag exceeds 4096 samples")
          else ()
        else if totalBytes > 1024 then
          fail (ELimitExceeded, SOME off, "TIFF scalar structural tag exceeds size limit")
        else ()
    in
      if totalBytes > maxStructBytes - !structRef then
        fail (ELimitExceeded, SOME off, "TIFF structural tag bytes exceed safety limit")
      else
        structRef := !structRef + totalBytes
    end

  fun parseSingleIfd {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        bytes : Word8Vector.vector,
        ifdOff : int,
        visitedRef : IntSet.set ref,
        metaBytesRef : int ref,
        structBytesRef : int ref,
        maxMetadataBytes : int,
        countAllAsMeta : bool
      } : parsed_ifd * int option =
    let
      val len = Word8Vector.length bytes
      val maxStructBytes = Int.max (maxMetadataBytes, 8 * 1024 * 1024)
      val () =
        if isVisited (!visitedRef, ifdOff) then
          fail (ECyclicIfd, SOME ifdOff, "cyclic IFD offset detected")
        else
          visitedRef := IntSet.add (!visitedRef, ifdOff)

      val (count, entriesStart, entrySize, inlineCap, countFieldBytes, nextFieldBytes) =
        if bigTiff then
          let
            val () =
              if len - ifdOff < 8 then
                fail (ETruncatedData, SOME ifdOff, "truncated BigTIFF IFD entry count")
              else ()
            val cntW = u64w (order, bytes, ifdOff)
            val cnt = w64ToIntChecked (cntW, SOME ifdOff, maxEntriesPerIfd, ELimitExceeded,
                                       "BigTIFF IFD entry count exceeds safety limit")
          in
            (cnt, ifdOff + 8, 20, 8, 8, 8)
          end
        else
          let
            val () =
              if len - ifdOff < 2 then
                fail (ETruncatedData, SOME ifdOff, "truncated Classic TIFF IFD entry count")
              else ()
            val cnt = u16 (order, bytes, ifdOff)
          in
            (cnt, ifdOff + 2, 12, 4, 2, 4)
          end

      val dirBytes = countFieldBytes + count * entrySize + nextFieldBytes
      val () =
        if len - ifdOff < dirBytes then
          fail (ETruncatedData, SOME ifdOff, "truncated TIFF IFD directory")
        else ()

      fun parseEntry (i : int, seenTags : IntSet.set, acc : raw_tag list) : raw_tag list =
        if i >= count then List.rev acc
        else
          let
            val eOff = entriesStart + i * entrySize
            val tag = u16 (order, bytes, eOff)
            val fieldType = u16 (order, bytes, eOff + 2)
            val countW =
              if bigTiff then u64w (order, bytes, eOff + 4)
              else w32ToW64 (u32w (order, bytes, eOff + 4))
            val valSlotOff = eOff + (if bigTiff then 12 else 8)
            val es =
              case elemSize (bigTiff, fieldType) of
                SOME s => s
              | NONE =>
                  fail (EInvalidIfd, SOME eOff,
                        "invalid TIFF field type " ^ Int.toString fieldType)
            val maxCnt = maxIntVal div es
            val valCount =
              w64ToIntChecked (countW, SOME eOff, maxCnt, ELimitExceeded,
                               "TIFF tag element count overflows addressable byte length")
            val totalBytes = valCount * es
            val isDup = IntSet.member (seenTags, tag)
          in
            if isDup then
              let
                (* Still validate out-of-line bounds without allocating duplicate payloads *)
                val () =
                  if totalBytes > inlineCap then
                    let
                      val offW =
                        if bigTiff then u64w (order, bytes, valSlotOff)
                        else w32ToW64 (u32w (order, bytes, valSlotOff))
                      val valOff =
                        w64ToIntChecked (offW, SOME valSlotOff, maxIntVal, EInvalidIfd,
                                         "TIFF tag data offset exceeds addressable range")
                    in
                      if valOff < headerSize then
                        fail (EInvalidIfd, SOME valSlotOff, "TIFF tag data offset points inside header")
                      else if valOff >= len orelse totalBytes > len - valOff then
                        fail (ETruncatedData, SOME valOff, "TIFF out-of-line tag payload truncated")
                      else ()
                    end
                  else ()
              in
                parseEntry (i + 1, seenTags, acc)
              end
            else
              let
                val () =
                  if countAllAsMeta orelse not (isStructuralTag tag) then
                    accountMeta (metaBytesRef, maxMetadataBytes, totalBytes, eOff)
                  else
                    checkStructuralTagLimit (tag, valCount, totalBytes, structBytesRef, maxStructBytes, eOff)
                (* Critical Big-Endian inline rule: inline values <= inlineCap bytes are ALWAYS
                   left-aligned starting at valSlotOff in both 'II' and 'MM' containers. *)
                val payload =
                  if totalBytes <= inlineCap then
                    sliceBytes (bytes, valSlotOff, totalBytes)
                  else
                    let
                      val offW =
                        if bigTiff then u64w (order, bytes, valSlotOff)
                        else w32ToW64 (u32w (order, bytes, valSlotOff))
                      val valOff =
                        w64ToIntChecked (offW, SOME valSlotOff, maxIntVal, EInvalidIfd,
                                         "TIFF tag data offset exceeds addressable range")
                      val () =
                        if valOff < headerSize then
                          fail (EInvalidIfd, SOME valSlotOff, "TIFF tag data offset points inside header")
                        else if valOff >= len orelse totalBytes > len - valOff then
                          fail (ETruncatedData, SOME valOff, "TIFF out-of-line tag payload truncated")
                        else ()
                    in
                      sliceBytes (bytes, valOff, totalBytes)
                    end
                val rt : raw_tag = {
                  tag = tag,
                  fieldType = fieldType,
                  count = valCount,
                  bytes = payload
                }
              in
                parseEntry (i + 1, IntSet.add (seenTags, tag), rt :: acc)
              end
          end

      val tags = parseEntry (0, IntSet.empty, [])
      val nextPos = entriesStart + count * entrySize
      val nextW =
        if bigTiff then u64w (order, bytes, nextPos)
        else w32ToW64 (u32w (order, bytes, nextPos))
      val nextOpt =
        if nextW = 0w0 then NONE
        else
          let
            val nOff =
              w64ToIntChecked (nextW, SOME nextPos, maxIntVal, EInvalidIfd,
                               "next-IFD offset exceeds addressable range")
            val () =
              if nOff < headerSize then
                fail (EInvalidIfd, SOME nextPos, "next-IFD offset points inside header")
              else if nOff >= len then
                fail (ETruncatedData, SOME nextPos, "next-IFD offset beyond end of file")
              else ()
          in
            SOME nOff
          end
    in
      ({offset = ifdOff, tags = tags}, nextOpt)
    end

  fun parseAllIfds (bytes : Word8Vector.vector, maxPages : int, maxMetadataBytes : int) : {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        ifds : parsed_ifd vector,
        visitedRef : IntSet.set ref,
        metaBytesRef : int ref
      } =
    let
      val () =
        if maxPages <= 0 then
          fail (ELimitExceeded, SOME 0, "maxPages limit must be positive")
        else ()
      val {order, bigTiff, headerSize, firstIfdOff} = parseHeader bytes
      val visitedRef = ref IntSet.empty
      val metaBytesRef = ref 0
      val structBytesRef = ref 0

      fun walk (ifdOff, pageCount, acc) =
        let
          val () =
            if pageCount >= maxPages then
              fail (ELimitExceeded, SOME ifdOff, "TIFF page count exceeds maxPages limit")
            else ()
          val (ifd, nextOpt) = parseSingleIfd {
            order = order,
            bigTiff = bigTiff,
            headerSize = headerSize,
            bytes = bytes,
            ifdOff = ifdOff,
            visitedRef = visitedRef,
            metaBytesRef = metaBytesRef,
            structBytesRef = structBytesRef,
            maxMetadataBytes = maxMetadataBytes,
            countAllAsMeta = false
          }
        in
          case nextOpt of
            NONE => Vector.fromList (List.rev (ifd :: acc))
          | SOME nOff =>
              if isVisited (!visitedRef, nOff) then
                fail (ECyclicIfd, SOME nOff, "cyclic IFD chain detected")
              else
                walk (nOff, pageCount + 1, ifd :: acc)
        end
    in
      {
        order = order,
        bigTiff = bigTiff,
        headerSize = headerSize,
        ifds = walk (firstIfdOff, 0, []),
        visitedRef = visitedRef,
        metaBytesRef = metaBytesRef
      }
    end

  fun parseFirstIfd (bytes : Word8Vector.vector, maxPages : int, maxMetadataBytes : int) : {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        ifd : parsed_ifd,
        visitedRef : IntSet.set ref,
        metaBytesRef : int ref
      } =
    let
      val () =
        if maxPages <= 0 then
          fail (ELimitExceeded, SOME 0, "maxPages limit must be positive")
        else ()
      val {order, bigTiff, headerSize, firstIfdOff} = parseHeader bytes
      val visitedRef = ref IntSet.empty
      val metaBytesRef = ref 0
      val structBytesRef = ref 0
      val (ifd, nextOpt) = parseSingleIfd {
        order = order,
        bigTiff = bigTiff,
        headerSize = headerSize,
        bytes = bytes,
        ifdOff = firstIfdOff,
        visitedRef = visitedRef,
        metaBytesRef = metaBytesRef,
        structBytesRef = structBytesRef,
        maxMetadataBytes = maxMetadataBytes,
        countAllAsMeta = false
      }
      val () =
        case nextOpt of
          SOME nOff =>
            if isVisited (!visitedRef, nOff) then
              fail (ECyclicIfd, SOME nOff, "cyclic IFD chain detected at IFD0")
            else ()
        | NONE => ()
    in
      {
        order = order,
        bigTiff = bigTiff,
        headerSize = headerSize,
        ifd = ifd,
        visitedRef = visitedRef,
        metaBytesRef = metaBytesRef
      }
    end

  (* ---- ByteSource O(IFD) Header / Sub-IFD Reader (no strip reads) ---- *)

  type parsed_ifd_inf = {
    offset : IntInf.int,
    tags : raw_tag list
  }

  val two32Inf : IntInf.int =
    case IntInf.fromString "4294967296" of
      SOME n => n
    | NONE => 0

  fun w64ToInf (w : Word64.word) : IntInf.int =
    let
      val hi = Word64.toLargeInt (Word64.>> (w, 0w32))
      val lo = Word64.toLargeInt (Word64.andb (w, 0wxFFFFFFFF))
    in
      IntInf.+ (IntInf.* (hi, two32Inf), lo)
    end

  fun w32ToInf (w : Word32.word) : IntInf.int =
    Word64.toLargeInt (w32ToW64 w)

  fun infToW64 (x : IntInf.int) : Word64.word =
    let
      val (hi, lo) = IntInf.quotRem (x, two32Inf)
    in
      Word64.orb (
        Word64.<< (Word64.fromLargeInt hi, 0w32),
        Word64.fromLargeInt lo)
    end

  fun readSourceExact (src : ByteSource.source, off : IntInf.int, n : int, msg : string) : Word8Vector.vector =
    ByteSource.readExact (src, off, n)
    handle IO.Io _ => fail (ETruncatedData, NONE, msg)

  fun parseHeaderFromSource (src : ByteSource.source) : {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        firstIfdOff : IntInf.int,
        fileSize : IntInf.int
      } =
    let
      val fileSize = ByteSource.size src
      val () =
        if fileSize < 8 then
          fail (ETruncatedData, SOME 0, "TIFF header truncated (need at least 8 bytes)")
        else ()
      val hdr8 = readSourceExact (src, 0, 8, "TIFF header truncated")
      val b0 = u8 (hdr8, 0)
      val b1 = u8 (hdr8, 1)
      val order =
        if b0 = 0x49 andalso b1 = 0x49 then LittleEndian
        else if b0 = 0x4D andalso b1 = 0x4D then BigEndian
        else fail (EInvalidHeader, SOME 0, "invalid TIFF byte-order mark (expected 'II' or 'MM')")
      val magic = u16 (order, hdr8, 2)
    in
      if magic = 42 then
        let
          val off = w32ToInf (u32w (order, hdr8, 4))
          val () =
            if off = 0 then
              fail (EInvalidIfd, SOME 4, "TIFF header has zero first-IFD offset")
            else if off < 8 then
              fail (EInvalidIfd, SOME 4, "Classic TIFF first-IFD offset points inside header")
            else if off >= fileSize then
              fail (ETruncatedData, SOME 4, "Classic TIFF first-IFD offset beyond end of file")
            else ()
        in
          {order = order, bigTiff = false, headerSize = 8, firstIfdOff = off, fileSize = fileSize}
        end
      else if magic = 43 then
        let
          val () =
            if fileSize < 16 then
              fail (ETruncatedData, SOME 0, "BigTIFF header truncated (need 16 bytes)")
            else ()
          val hdr16 = readSourceExact (src, 0, 16, "BigTIFF header truncated")
          val offSize = u16 (order, hdr16, 4)
          val reserved = u16 (order, hdr16, 6)
          val () =
            if offSize <> 8 then
              fail (EInvalidHeader, SOME 4, "BigTIFF offset byte size must be 8")
            else if reserved <> 0 then
              fail (EInvalidHeader, SOME 6, "BigTIFF reserved header field must be 0")
            else ()
          val off = w64ToInf (u64w (order, hdr16, 8))
          val () =
            if off = 0 then
              fail (EInvalidIfd, SOME 8, "BigTIFF header has zero first-IFD offset")
            else if off < 16 then
              fail (EInvalidIfd, SOME 8, "BigTIFF first-IFD offset points inside header")
            else if off >= fileSize then
              fail (ETruncatedData, SOME 8, "BigTIFF first-IFD offset beyond end of file")
            else ()
        in
          {order = order, bigTiff = true, headerSize = 16, firstIfdOff = off, fileSize = fileSize}
        end
      else
        fail (EInvalidHeader, SOME 2, "invalid TIFF magic number (expected 0x002A or 0x002B)")
    end

  fun parseSingleIfdFromSource {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        fileSize : IntInf.int,
        src : ByteSource.source,
        ifdOff : IntInf.int,
        visitedRef : IntInf.int list ref,
        metaBytesRef : int ref,
        structBytesRef : int ref,
        maxMetadataBytes : int,
        countAllAsMeta : bool
      } : parsed_ifd_inf * IntInf.int option =
    let
      val maxStructBytes = Int.max (maxMetadataBytes, 8 * 1024 * 1024)
      val () =
        if List.exists (fn p => p = ifdOff) (!visitedRef) then
          fail (ECyclicIfd, NONE, "cyclic IFD offset detected")
        else
          visitedRef := ifdOff :: (!visitedRef)
      val hdrBytes = if bigTiff then 8 else 2
      val () =
        if fileSize - ifdOff < IntInf.fromInt hdrBytes then
          fail (ETruncatedData, NONE, "truncated TIFF IFD entry count")
        else ()
      val cntVec = readSourceExact (src, ifdOff, hdrBytes, "truncated TIFF IFD entry count")
      val (count, entrySize, inlineCap, nextFieldBytes) =
        if bigTiff then
          let
            val cntW = u64w (order, cntVec, 0)
            val cnt = w64ToIntChecked (cntW, NONE, maxEntriesPerIfd, ELimitExceeded,
                                       "BigTIFF IFD entry count exceeds safety limit")
          in
            (cnt, 20, 8, 8)
          end
        else
          (u16 (order, cntVec, 0), 12, 4, 4)
      val entriesBytes = count * entrySize + nextFieldBytes
      val entriesOff = ifdOff + IntInf.fromInt hdrBytes
      val () =
        if fileSize - entriesOff < IntInf.fromInt entriesBytes then
          fail (ETruncatedData, NONE, "truncated TIFF IFD directory")
        else ()
      val dirVec = readSourceExact (src, entriesOff, entriesBytes, "truncated TIFF IFD directory")
      fun parseEntry (i : int, seenTags : IntSet.set, acc : raw_tag list) : raw_tag list =
        if i >= count then List.rev acc
        else
          let
            val eOff = i * entrySize
            val tag = u16 (order, dirVec, eOff)
            val fieldType = u16 (order, dirVec, eOff + 2)
            val countW =
              if bigTiff then u64w (order, dirVec, eOff + 4)
              else w32ToW64 (u32w (order, dirVec, eOff + 4))
            val valSlotOff = eOff + (if bigTiff then 12 else 8)
            val es =
              case elemSize (bigTiff, fieldType) of
                SOME s => s
              | NONE => fail (EInvalidIfd, NONE, "invalid TIFF field type " ^ Int.toString fieldType)
            val maxCnt = maxIntVal div es
            val valCount =
              w64ToIntChecked (countW, NONE, maxCnt, ELimitExceeded,
                               "TIFF tag element count overflows addressable byte length")
            val totalBytes = valCount * es
            val isDup = IntSet.member (seenTags, tag)
          in
            if isDup then
              let
                val () =
                  if totalBytes > inlineCap then
                    let
                      val valOff =
                        if bigTiff then w64ToInf (u64w (order, dirVec, valSlotOff))
                        else w32ToInf (u32w (order, dirVec, valSlotOff))
                    in
                      if valOff < IntInf.fromInt headerSize then
                        fail (EInvalidIfd, NONE, "TIFF tag data offset points inside header")
                      else if valOff >= fileSize orelse IntInf.fromInt totalBytes > fileSize - valOff then
                        fail (ETruncatedData, NONE, "TIFF out-of-line tag payload truncated")
                      else ()
                    end
                  else ()
              in
                parseEntry (i + 1, seenTags, acc)
              end
            else
              let
                val () =
                  if countAllAsMeta orelse not (isStructuralTag tag) then
                    accountMeta (metaBytesRef, maxMetadataBytes, totalBytes, 0)
                  else
                    checkStructuralTagLimit (tag, valCount, totalBytes, structBytesRef, maxStructBytes, 0)
                val payload =
                  if totalBytes <= inlineCap then
                    sliceBytes (dirVec, valSlotOff, totalBytes)
                  else
                    let
                      val valOff =
                        if bigTiff then w64ToInf (u64w (order, dirVec, valSlotOff))
                        else w32ToInf (u32w (order, dirVec, valSlotOff))
                      val () =
                        if valOff < IntInf.fromInt headerSize then
                          fail (EInvalidIfd, NONE, "TIFF tag data offset points inside header")
                        else if valOff >= fileSize orelse IntInf.fromInt totalBytes > fileSize - valOff then
                          fail (ETruncatedData, NONE, "TIFF out-of-line tag payload truncated")
                        else ()
                    in
                      readSourceExact (src, valOff, totalBytes, "TIFF out-of-line tag payload truncated")
                    end
              in
                parseEntry (i + 1, IntSet.add (seenTags, tag),
                            {tag = tag, fieldType = fieldType, count = valCount, bytes = payload} :: acc)
              end
          end
      val tags = parseEntry (0, IntSet.empty, [])
      val nextPos = count * entrySize
      val nextOff =
        if bigTiff then w64ToInf (u64w (order, dirVec, nextPos))
        else w32ToInf (u32w (order, dirVec, nextPos))
      val nextOpt =
        if nextOff = 0 then NONE
        else if nextOff < IntInf.fromInt headerSize then
          fail (EInvalidIfd, NONE, "next-IFD offset points inside header")
        else if nextOff >= fileSize then
          fail (ETruncatedData, NONE, "next-IFD offset beyond end of file")
        else
          SOME nextOff
    in
      ({offset = ifdOff, tags = tags}, nextOpt)
    end

  fun parseAllIfdsFromSource (src : ByteSource.source, maxPages : int, maxMetadataBytes : int) : {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        fileSize : IntInf.int,
        ifds : parsed_ifd_inf vector,
        visited : IntInf.int list
      } =
    let
      val () =
        if maxPages <= 0 then
          fail (ELimitExceeded, SOME 0, "maxPages limit must be positive")
        else ()
      val {order, bigTiff, headerSize, firstIfdOff, fileSize} = parseHeaderFromSource src
      val visitedRef = ref []
      val metaBytesRef = ref 0
      val structBytesRef = ref 0
      fun walk (ifdOff, pageCount, acc) =
        let
          val () =
            if pageCount >= maxPages then
              fail (ELimitExceeded, NONE, "TIFF page count exceeds maxPages limit")
            else ()
          val (ifd, nextOpt) = parseSingleIfdFromSource {
            order = order, bigTiff = bigTiff, headerSize = headerSize,
            fileSize = fileSize, src = src, ifdOff = ifdOff,
            visitedRef = visitedRef, metaBytesRef = metaBytesRef,
            structBytesRef = structBytesRef,
            maxMetadataBytes = maxMetadataBytes, countAllAsMeta = false
          }
        in
          case nextOpt of
            NONE => Vector.fromList (List.rev (ifd :: acc))
          | SOME nOff =>
              if List.exists (fn p => p = nOff) (!visitedRef) then
                fail (ECyclicIfd, NONE, "cyclic IFD chain detected")
              else
                walk (nOff, pageCount + 1, ifd :: acc)
        end
      val ifds = walk (firstIfdOff, 0, [])
    in
      {
        order = order,
        bigTiff = bigTiff,
        headerSize = headerSize,
        fileSize = fileSize,
        ifds = ifds,
        visited = !visitedRef
      }
    end

  (* ---- Typed Tag Extraction Helpers ---- *)

  fun findTag (tags : raw_tag list, tagId : int) : raw_tag option =
    List.find (fn (t : raw_tag) => #tag t = tagId) tags

  fun readUIntList (order : byte_order, {tag, fieldType, count, bytes} : raw_tag,
                    maxAllowed : int) : int list =
    let
      fun err () =
        fail (EInvalidIfd, NONE,
              "tag " ^ Int.toString tag ^ " expected unsigned integer field type")
    in
      case fieldType of
        1 => List.tabulate (count, fn k =>
               let val v = u8 (bytes, k)
               in
                 if v > maxAllowed then
                   fail (ELimitExceeded, NONE, "tag " ^ Int.toString tag ^ " value exceeds limit")
                 else v
               end)
      | 3 => List.tabulate (count, fn k =>
               let val v = u16 (order, bytes, k * 2)
               in
                 if v > maxAllowed then
                   fail (ELimitExceeded, NONE, "tag " ^ Int.toString tag ^ " value exceeds limit")
                 else v
               end)
      | 4 => List.tabulate (count, fn k =>
               w64ToIntChecked (w32ToW64 (u32w (order, bytes, k * 4)), NONE, maxAllowed,
                                ELimitExceeded, "tag " ^ Int.toString tag ^ " LONG exceeds limit"))
      | 13 => List.tabulate (count, fn k =>
                w64ToIntChecked (w32ToW64 (u32w (order, bytes, k * 4)), NONE, maxAllowed,
                                 ELimitExceeded, "tag " ^ Int.toString tag ^ " IFD exceeds limit"))
      | 16 => List.tabulate (count, fn k =>
                w64ToIntChecked (u64w (order, bytes, k * 8), NONE, maxAllowed,
                                 ELimitExceeded, "tag " ^ Int.toString tag ^ " LONG8 exceeds limit"))
      | 18 => List.tabulate (count, fn k =>
                w64ToIntChecked (u64w (order, bytes, k * 8), NONE, maxAllowed,
                                 ELimitExceeded, "tag " ^ Int.toString tag ^ " IFD8 exceeds limit"))
      | _ => err ()
    end

  fun readUIntInfList (order : byte_order, {tag, fieldType, count, bytes} : raw_tag)
      : IntInf.int list =
    case fieldType of
      1 => List.tabulate (count, fn k => IntInf.fromInt (u8 (bytes, k)))
    | 3 => List.tabulate (count, fn k => IntInf.fromInt (u16 (order, bytes, k * 2)))
    | 4 => List.tabulate (count, fn k => w32ToInf (u32w (order, bytes, k * 4)))
    | 13 => List.tabulate (count, fn k => w32ToInf (u32w (order, bytes, k * 4)))
    | 16 => List.tabulate (count, fn k => w64ToInf (u64w (order, bytes, k * 8)))
    | 18 => List.tabulate (count, fn k => w64ToInf (u64w (order, bytes, k * 8)))
    | _ =>
        fail (EInvalidIfd, NONE,
              "tag " ^ Int.toString tag ^ " expected unsigned integer field type")

  fun readUIntOne (order : byte_order, rt : raw_tag, maxAllowed : int) : int option =
    case readUIntList (order, rt, maxAllowed) of
      x :: _ => SOME x
    | [] => NONE

  fun readRationalList (order : byte_order, {fieldType, count, bytes, ...} : raw_tag)
      : (real * real) list =
    if fieldType = 5 then
      List.tabulate (count, fn k =>
        (word32ToReal (u32w (order, bytes, k * 8)),
         word32ToReal (u32w (order, bytes, k * 8 + 4))))
    else if fieldType = 10 then
      List.tabulate (count, fn k =>
        (Real.fromLargeInt (Int32.toLarge (word32ToInt32 (u32w (order, bytes, k * 8)))),
         Real.fromLargeInt (Int32.toLarge (word32ToInt32 (u32w (order, bytes, k * 8 + 4))))))
    else
      []

  fun readDpi (order : byte_order, tags : raw_tag list) : {x : real, y : real} option =
    let
      fun readRes tagId =
        case findTag (tags, tagId) of
          NONE => NONE
        | SOME rt =>
            (case readRationalList (order, rt) of
               (num, den) :: _ =>
                 if Real.isFinite num andalso Real.isFinite den andalso den > 0.0 andalso num > 0.0 then
                   SOME (num / den)
                 else NONE
             | [] => NONE)
    in
      case (readRes tagXResolution, readRes tagYResolution) of
        (SOME xr, SOME yr) =>
          let
            val unitScale =
              case findTag (tags, tagResolutionUnit) of
                NONE => SOME 1.0
              | SOME rt =>
                  (case readUIntOne (order, rt, 65535) of
                     SOME 2 => SOME 1.0
                   | SOME 3 => SOME 2.54
                   | _ => NONE)
          in
            case unitScale of
              SOME s => SOME {x = xr * s, y = yr * s}
            | NONE => NONE
          end
      | _ => NONE
    end

  (* ---- Exif Sub-IFD Bridge ---- *)

  fun decodeExifValue (order : byte_order, {fieldType, count, bytes, ...} : raw_tag) : Exif.value option =
    Exif.decodeField order {fieldType = fieldType, count = count, bytes = bytes, offset = 0}

  fun encodeExifValue (order : byte_order, tag : int, v : Exif.value) : raw_tag =
    let
      val {fieldType, count, bytes} = Exif.encodeField order v
    in
      {tag = tag, fieldType = fieldType, count = count, bytes = bytes}
    end

  fun parseExifCore {
        order : byte_order,
        headerSize : int,
        fileSize : IntInf.int,
        mainTags : raw_tag list,
        parseSub : IntInf.int -> raw_tag list
      } : Exif.t option =
    let
      fun readSubIfdPtr (tags : raw_tag list, ptrTag : int) : IntInf.int option =
        case findTag (tags, ptrTag) of
          NONE => NONE
        | SOME rt =>
            (case readUIntInfList (order, rt) of
               [] => NONE
             | off :: _ =>
                 if off = 0 then NONE
                 else if off < IntInf.fromInt headerSize then
                   fail (EInvalidIfd, NONE, "sub-IFD offset points inside header")
                 else if off >= fileSize then
                   fail (ETruncatedData, NONE, "sub-IFD offset beyond end of file")
                 else SOME off)

      val exifPtr = readSubIfdPtr (mainTags, tagExifIfd)
      val gpsPtr = readSubIfdPtr (mainTags, tagGpsIfd)
      val hasCameraMain = List.exists (fn (t : raw_tag) => isExifIfd0CameraTag (#tag t)) mainTags
    in
      if not (Option.isSome exifPtr) andalso not (Option.isSome gpsPtr) andalso not hasCameraMain then
        NONE
      else
        let
          val baseExif = Exif.parse (Exif.toBytes order Exif.empty)

          fun addTags (kind : Exif.ifd_kind, tags : raw_tag list, skipTags : int list, ex : Exif.t) =
            List.foldl (fn (rt : raw_tag, acc) =>
              if List.exists (fn s => s = #tag rt) skipTags then acc
              else
                case decodeExifValue (order, rt) of
                  NONE => acc
                | SOME v =>
                    (Exif.set (acc, {ifd = kind, tag = #tag rt, value = v})
                     handle Exif.ExifError _ => acc)) ex tags

          val ifd0MetaTags =
            List.filter (fn (t : raw_tag) =>
              isExifIfd0CameraTag (#tag t)
              orelse #tag t = tagOrientation
              orelse #tag t = tagXResolution
              orelse #tag t = tagYResolution
              orelse #tag t = tagResolutionUnit) mainTags

          val ex1 = addTags (Exif.Ifd0, ifd0MetaTags, [], baseExif)

          val ex2 =
            case exifPtr of
              NONE => ex1
            | SOME subOff =>
                let
                  val subTags = parseSub subOff
                  val interopPtr = readSubIfdPtr (subTags, tagInteropIfd)
                  val exA = addTags (Exif.ExifIfd, subTags, [tagInteropIfd], ex1)
                in
                  case interopPtr of
                    NONE => exA
                  | SOME iOff => addTags (Exif.InteropIfd, parseSub iOff, [], exA)
                end

          val ex3 =
            case gpsPtr of
              NONE => ex2
            | SOME gOff => addTags (Exif.GpsIfd, parseSub gOff, [], ex2)
        in
          SOME ex3
        end
    end

  fun parseExifFromIfd {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        bytes : Word8Vector.vector,
        mainTags : raw_tag list,
        visitedRef : IntSet.set ref,
        metaBytesRef : int ref,
        maxMetadataBytes : int
      } : Exif.t option =
    let
      val structBytesRef = ref 0
    in
      parseExifCore {
        order = order,
        headerSize = headerSize,
        fileSize = IntInf.fromInt (Word8Vector.length bytes),
        mainTags = mainTags,
        parseSub = fn off =>
          let
            val (subIfd, _) = parseSingleIfd {
              order = order, bigTiff = bigTiff, headerSize = headerSize,
              bytes = bytes, ifdOff = IntInf.toInt off, visitedRef = visitedRef,
              metaBytesRef = metaBytesRef, structBytesRef = structBytesRef,
              maxMetadataBytes = maxMetadataBytes,
              countAllAsMeta = true
            }
          in
            #tags subIfd
          end
      }
    end

  fun parseExifFromSource {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        fileSize : IntInf.int,
        src : ByteSource.source,
        mainTags : raw_tag list,
        visited : IntInf.int list,
        maxMetadataBytes : int
      } : Exif.t option =
    let
      val visitedRef = ref visited
      val metaBytesRef = ref 0
      val structBytesRef = ref 0
    in
      parseExifCore {
        order = order,
        headerSize = headerSize,
        fileSize = fileSize,
        mainTags = mainTags,
        parseSub = fn off =>
          let
            val (subIfd, _) = parseSingleIfdFromSource {
              order = order, bigTiff = bigTiff, headerSize = headerSize,
              fileSize = fileSize, src = src, ifdOff = off,
              visitedRef = visitedRef, metaBytesRef = metaBytesRef,
              structBytesRef = structBytesRef,
              maxMetadataBytes = maxMetadataBytes, countAllAsMeta = true
            }
          in
            #tags subIfd
          end
      }
    end

  fun buildExifSubIfds (order : byte_order, ex : Exif.t, skipIfd0Tags : int list) : {
        ifd0Tags : raw_tag list,
        exifSub : raw_tag list option,
        interopSub : raw_tag list option,
        gpsSub : raw_tag list option
      } =
    let
      val all = Exif.entries ex
      fun collect (kind, skips) =
        List.rev (List.foldl (fn ({ifd, tag, value}, acc) =>
          if ifd = kind andalso not (List.exists (fn s => s = tag) skips) then
            encodeExifValue (order, tag, value) :: acc
          else acc) [] all)
      val ifd0 = collect (Exif.Ifd0, tagExifIfd :: tagGpsIfd :: skipIfd0Tags)
      val exifT = collect (Exif.ExifIfd, [tagInteropIfd])
      val interopT = collect (Exif.InteropIfd, [])
      val gpsT = collect (Exif.GpsIfd, [])
    in
      {
        ifd0Tags = ifd0,
        exifSub = if List.null exifT andalso List.null interopT then NONE else SOME exifT,
        interopSub = if List.null interopT then NONE else SOME interopT,
        gpsSub = if List.null gpsT then NONE else SOME gpsT
      }
    end

  (* ---- Tag Constructors ---- *)

  fun makeShortTag (order : byte_order, tag : int, vals : int list) : raw_tag =
    let
      val n = List.length vals
      val arr = Word8Array.array (n * 2, 0w0)
      fun go (_, []) = ()
        | go (k, x :: xs) = (writeU16 (order, arr, k * 2, x); go (k + 1, xs))
    in
      go (0, vals);
      {tag = tag, fieldType = 3, count = n, bytes = Word8Array.vector arr}
    end

  fun makeLongTag (order : byte_order, tag : int, vals : int list) : raw_tag =
    let
      val n = List.length vals
      val arr = Word8Array.array (n * 4, 0w0)
      fun go (_, []) = ()
        | go (k, x :: xs) = (writeU32w (order, arr, k * 4, Word32.fromInt x); go (k + 1, xs))
    in
      go (0, vals);
      {tag = tag, fieldType = 4, count = n, bytes = Word8Array.vector arr}
    end

  fun makeLong8Tag (order : byte_order, tag : int, vals : int list) : raw_tag =
    let
      val n = List.length vals
      val arr = Word8Array.array (n * 8, 0w0)
      fun go (_, []) = ()
        | go (k, x :: xs) = (writeU64w (order, arr, k * 8, Word64.fromInt x); go (k + 1, xs))
    in
      go (0, vals);
      {tag = tag, fieldType = 16, count = n, bytes = Word8Array.vector arr}
    end

  fun makeOffsetTag (order : byte_order, bigTiff : bool, tag : int, vals : int list) : raw_tag =
    if bigTiff then makeLong8Tag (order, tag, vals)
    else makeLongTag (order, tag, vals)

  fun makeIfdPtrTag (order : byte_order, bigTiff : bool, tag : int, off : int) : raw_tag =
    if bigTiff then
      let
        val arr = Word8Array.array (8, 0w0)
      in
        writeU64w (order, arr, 0, Word64.fromInt off);
        {tag = tag, fieldType = 18, count = 1, bytes = Word8Array.vector arr}
      end
    else
      makeLongTag (order, tag, [off])

  fun makeRationalTag (order : byte_order, tag : int, pairs : (Word32.word * Word32.word) list) : raw_tag =
    let
      val n = List.length pairs
      val arr = Word8Array.array (n * 8, 0w0)
      fun go (_, []) = ()
        | go (k, (num, den) :: xs) =
            (writeU32w (order, arr, k * 8, num);
             writeU32w (order, arr, k * 8 + 4, den);
             go (k + 1, xs))
    in
      go (0, pairs);
      {tag = tag, fieldType = 5, count = n, bytes = Word8Array.vector arr}
    end

  fun makeUndefTag (tag : int, bv : Word8Vector.vector) : raw_tag =
    {tag = tag, fieldType = 7, count = Word8Vector.length bv, bytes = bv}

  fun gcd (a : int, 0) = a
    | gcd (a, b) = gcd (b, a mod b)

  fun realToPositiveRational (v : real) : Word32.word * Word32.word =
    if not (Real.isFinite v) orelse v <= 0.0 orelse v > 2000000000.0 then
      fail (EInvalidIfd, NONE, "DPI values must be finite positive numbers")
    else
      let
        val scale =
          if v < 0.01 then 1000000
          else if v <= 200000.0 then 10000
          else if v <= 20000000.0 then 100
          else 1
        val rawNum = Real.round (v * Real.fromInt scale)
        val num = if rawNum < 1 then 1 else rawNum
        val g = gcd (num, scale)
      in
        (Word32.fromInt (num div g), Word32.fromInt (scale div g))
      end

  (* ---- Multi-Page TIFF / BigTIFF Writer ---- *)

  fun align2 (n : int) : int = n + (n mod 2)

  fun validateRawTag (bigTiff : bool, {tag, fieldType, count, bytes} : raw_tag) : unit =
    (if tag < 0 orelse tag > 65535 then
       fail (EInvalidIfd, NONE, "TIFF tag number out of 0..65535 range")
     else ();
     case elemSize (bigTiff, fieldType) of
       NONE =>
         fail (EInvalidIfd, NONE,
               "unsupported TIFF fieldType " ^ Int.toString fieldType ^ " for container format")
     | SOME es =>
         if count < 0 orelse count > maxIntVal div es
            orelse Word8Vector.length bytes <> count * es then
           fail (EInvalidIfd, NONE,
                 "raw_tag payload length does not match count * element size for tag "
                 ^ Int.toString tag)
         else ())

  fun validateTagMap (bigTiff : bool, tags : raw_tag list) : raw_tag IntMap.map =
    List.foldl (fn (t : raw_tag, acc) =>
      (validateRawTag (bigTiff, t); IntMap.insert (acc, #tag t, t))) IntMap.empty tags

  fun sortAndValidateTags (bigTiff : bool, tags : raw_tag list) : raw_tag list =
    IntMap.values (validateTagMap (bigTiff, tags))

  fun ifdBlockSize (bigTiff : bool, tags : raw_tag list) : int =
    let
      val n = List.length tags
      val () =
        if not bigTiff andalso n > 65535 then
          fail (ELimitExceeded, NONE, "Classic TIFF IFD entry count exceeds 65535")
        else ()
      val overhead = if bigTiff then 16 else 6
      val entrySize = if bigTiff then 20 else 12
      val inlineCap = if bigTiff then 8 else 4
      val ool =
        List.foldl (fn (t : raw_tag, acc) =>
          let val bl = Word8Vector.length (#bytes t)
          in if bl > inlineCap then acc + align2 bl else acc end) 0 tags
    in
      align2 (overhead + n * entrySize + ool)
    end

  fun writeIfdBlock (order : byte_order, bigTiff : bool, arr : Word8Array.array,
                     ifdOff : int, tags : raw_tag list, nextIfdOff : int) : unit =
    let
      val n = List.length tags
      val (entriesStart, entrySize, inlineCap, valOffDelta, nextPos, dataStart) =
        if bigTiff then
          (writeU64w (order, arr, ifdOff, Word64.fromInt n);
           (ifdOff + 8, 20, 8, 12, ifdOff + 8 + n * 20, ifdOff + 16 + n * 20))
        else
          (writeU16 (order, arr, ifdOff, n);
           (ifdOff + 2, 12, 4, 8, ifdOff + 2 + n * 12, ifdOff + 6 + n * 12))

      fun writeEntries ([], _, _) = ()
        | writeEntries (({tag, fieldType, count, bytes} : raw_tag) :: rest, eOff, cursor) =
            let
              val bl = Word8Vector.length bytes
              val () = writeU16 (order, arr, eOff, tag)
              val () = writeU16 (order, arr, eOff + 2, fieldType)
              val () =
                if bigTiff then writeU64w (order, arr, eOff + 4, Word64.fromInt count)
                else writeU32w (order, arr, eOff + 4, Word32.fromInt count)
              val valSlot = eOff + valOffDelta
            in
              if bl <= inlineCap then
                (* Left-aligned in both 'II' and 'MM'; remaining slot bytes are already 0. *)
                (Word8Array.copyVec {src = bytes, dst = arr, di = valSlot};
                 writeEntries (rest, eOff + entrySize, cursor))
              else
                (if bigTiff then writeU64w (order, arr, valSlot, Word64.fromInt cursor)
                 else writeU32w (order, arr, valSlot, Word32.fromInt cursor);
                 Word8Array.copyVec {src = bytes, dst = arr, di = cursor};
                 writeEntries (rest, eOff + entrySize, cursor + align2 bl))
            end
    in
      writeEntries (tags, entriesStart, dataStart);
      if bigTiff then writeU64w (order, arr, nextPos, Word64.fromInt nextIfdOff)
      else writeU32w (order, arr, nextPos, Word32.fromInt nextIfdOff)
    end

  fun writeDocument (order : byte_order, bigTiff : bool, pages : page_write list)
      : Word8Vector.vector =
    if List.null pages then
      fail (EInvalidIfd, NONE, "encodeDocument requires at least one page")
    else
      let
        val headerSize = if bigTiff then 16 else 8

        (* Pass 1: compute exact offsets for every IFD, sub-IFD, and chunk *)
        fun layoutPages ([], cursor, acc) = (cursor, List.rev acc)
          | layoutPages (({tags, chunkOffsetsTag, chunks, exifSub, interopSub, gpsSub} : page_write) :: rest,
                         cursor, acc) =
              let
                val pageStart = align2 cursor
                val nChunks = List.length chunks
                val dummyChunkTag = makeOffsetTag (order, bigTiff, chunkOffsetsTag,
                                                   List.tabulate (nChunks, fn _ => 0))
                val hasInterop = Option.isSome interopSub
                val hasExif = Option.isSome exifSub orelse hasInterop
                val hasGps = Option.isSome gpsSub

                val mainMap0 =
                  let
                    val t1 = dummyChunkTag :: tags
                    val t2 = if hasExif then makeIfdPtrTag (order, bigTiff, tagExifIfd, 0) :: t1 else t1
                    val t3 = if hasGps then makeIfdPtrTag (order, bigTiff, tagGpsIfd, 0) :: t2 else t2
                  in
                    validateTagMap (bigTiff, t3)
                  end
                val mainTags0 = IntMap.values mainMap0
                val exifMap0 =
                  if hasExif then
                    let
                      val base = Option.getOpt (exifSub, [])
                      val withInterop =
                        if hasInterop then makeIfdPtrTag (order, bigTiff, tagInteropIfd, 0) :: base
                        else base
                    in
                      validateTagMap (bigTiff, withInterop)
                    end
                  else IntMap.empty
                val exifTags0 = IntMap.values exifMap0
                val interopTags0 =
                  case interopSub of
                    SOME ts => sortAndValidateTags (bigTiff, ts)
                  | NONE => []
                val gpsTags0 =
                  case gpsSub of
                    SOME ts => sortAndValidateTags (bigTiff, ts)
                  | NONE => []

                val mainSize = ifdBlockSize (bigTiff, mainTags0)
                val exifOff = pageStart + mainSize
                val exifSize = if hasExif then ifdBlockSize (bigTiff, exifTags0) else 0
                val interopOff = exifOff + exifSize
                val interopSize = if hasInterop then ifdBlockSize (bigTiff, interopTags0) else 0
                val gpsOff = interopOff + interopSize
                val gpsSize = if hasGps then ifdBlockSize (bigTiff, gpsTags0) else 0
                val chunksStart = gpsOff + gpsSize

                fun placeChunks ([], cOff, offsRev) = (cOff, List.rev offsRev)
                  | placeChunks (ch :: cs, cOff, offsRev) =
                      let
                        val chLen = Word8Vector.length ch
                      in
                        if chLen = 0 then
                          placeChunks (cs, cOff, 0 :: offsRev)
                        else
                          let val aOff = align2 cOff
                          in placeChunks (cs, aOff + chLen, aOff :: offsRev) end
                      end
                val (pageEnd, chunkOffs) = placeChunks (chunks, chunksStart, [])

                (* Replace placeholder tags with real offsets *)
                val realChunkTag = makeOffsetTag (order, bigTiff, chunkOffsetsTag, chunkOffs)
                val mainTagsFinal =
                  let
                    val m1 = IntMap.insert (mainMap0, #tag realChunkTag, realChunkTag)
                    val m2 = if hasExif then IntMap.insert (m1, tagExifIfd, makeIfdPtrTag (order, bigTiff, tagExifIfd, exifOff)) else m1
                    val m3 = if hasGps then IntMap.insert (m2, tagGpsIfd, makeIfdPtrTag (order, bigTiff, tagGpsIfd, gpsOff)) else m2
                  in
                    IntMap.values m3
                  end
                val exifTagsFinal =
                  if hasExif andalso hasInterop then
                    IntMap.values (IntMap.insert (exifMap0, tagInteropIfd, makeIfdPtrTag (order, bigTiff, tagInteropIfd, interopOff)))
                  else exifTags0

                val plan = {
                  mainOff = pageStart,
                  mainTags = mainTagsFinal,
                  exifOpt = if hasExif then SOME (exifOff, exifTagsFinal) else NONE,
                  interopOpt = if hasInterop then SOME (interopOff, interopTags0) else NONE,
                  gpsOpt = if hasGps then SOME (gpsOff, gpsTags0) else NONE,
                  chunks = ListPair.zip (chunkOffs, chunks)
                }
              in
                layoutPages (rest, align2 pageEnd, plan :: acc)
              end

        val (totalSize, plans) = layoutPages (pages, headerSize, [])
        val () =
          if not bigTiff andalso (totalSize div 65536) >= 65536 then
            fail (ELimitExceeded, NONE,
                  "Classic TIFF exceeds 4 GiB offset limit (enable bigTiff = true)")
          else ()

        val arr = Word8Array.array (totalSize, 0w0)

        (* Write TIFF / BigTIFF header *)
        val () =
          case order of
            LittleEndian =>
              (Word8Array.update (arr, 0, 0wx49);
               Word8Array.update (arr, 1, 0wx49))
          | BigEndian =>
              (Word8Array.update (arr, 0, 0wx4D);
               Word8Array.update (arr, 1, 0wx4D))
        val firstOff = #mainOff (List.hd plans)
        val () =
          if bigTiff then
            (writeU16 (order, arr, 2, 43);
             writeU16 (order, arr, 4, 8);
             writeU16 (order, arr, 6, 0);
             writeU64w (order, arr, 8, Word64.fromInt firstOff))
          else
            (writeU16 (order, arr, 2, 42);
             writeU32w (order, arr, 4, Word32.fromInt firstOff))

        (* Pass 2: emit all IFDs, sub-IFDs, and chunk payloads *)
        fun emitPlans [] = ()
          | emitPlans (p :: rest) =
              let
                val nextOff =
                  case rest of
                    [] => 0
                  | q :: _ => #mainOff q
              in
                writeIfdBlock (order, bigTiff, arr, #mainOff p, #mainTags p, nextOff);
                (case #exifOpt p of
                   SOME (off, ts) => writeIfdBlock (order, bigTiff, arr, off, ts, 0)
                 | NONE => ());
                (case #interopOpt p of
                   SOME (off, ts) => writeIfdBlock (order, bigTiff, arr, off, ts, 0)
                 | NONE => ());
                (case #gpsOpt p of
                   SOME (off, ts) => writeIfdBlock (order, bigTiff, arr, off, ts, 0)
                 | NONE => ());
                List.app (fn (cOff, ch) =>
                  Word8Array.copyVec {src = ch, dst = arr, di = cOff}) (#chunks p);
                emitPlans rest
              end
      in
        emitPlans plans;
        Word8Array.vector arr
      end

  fun checkedClassicU32 (x : IntInf.int) : Word32.word =
    if IntInf.< (x, 0) orelse IntInf.>= (x, two32Inf) then
      fail (ELimitExceeded, NONE, "Classic TIFF exceeds 4 GiB offset limit (enable bigTiff = true)")
    else
      Word32.fromLargeInt x

  fun makeOffsetInfTag (order : byte_order, bigTiff : bool, tag : int, vals : IntInf.int list) : raw_tag =
    if bigTiff then
      let
        val n = List.length vals
        val arr = Word8Array.array (n * 8, 0w0)
        fun go (_, []) = ()
          | go (k, x :: xs) = (writeU64w (order, arr, k * 8, infToW64 x); go (k + 1, xs))
      in
        go (0, vals);
        {tag = tag, fieldType = 16, count = n, bytes = Word8Array.vector arr}
      end
    else
      let
        val n = List.length vals
        val arr = Word8Array.array (n * 4, 0w0)
        fun go (_, []) = ()
          | go (k, x :: xs) =
              (writeU32w (order, arr, k * 4, checkedClassicU32 x);
               go (k + 1, xs))
      in
        go (0, vals);
        {tag = tag, fieldType = 4, count = n, bytes = Word8Array.vector arr}
      end

  fun makeIfdPtrInfTag (order : byte_order, bigTiff : bool, tag : int, off : IntInf.int) : raw_tag =
    if bigTiff then
      let val arr = Word8Array.array (8, 0w0)
      in
        writeU64w (order, arr, 0, infToW64 off);
        {tag = tag, fieldType = 18, count = 1, bytes = Word8Array.vector arr}
      end
    else
      let val arr = Word8Array.array (4, 0w0)
      in
        writeU32w (order, arr, 0, checkedClassicU32 off);
        {tag = tag, fieldType = 4, count = 1, bytes = Word8Array.vector arr}
      end

  fun locateIfdTagPayloads (bigTiff : bool, baseOff : IntInf.int, sorted : raw_tag list)
      : (int * IntInf.int) list =
    let
      val n = List.length sorted
      val (entriesStart, entrySize, inlineCap, valOffDelta, dataStart) =
        if bigTiff then (8, 20, 8, 12, 16 + n * 20)
        else (2, 12, 4, 8, 6 + n * 12)
      fun walk ([], _, _, acc) = List.rev acc
        | walk (({tag, bytes, ...} : raw_tag) :: rest, eOff, cursor, acc) =
            let
              val bl = Word8Vector.length bytes
            in
              if bl <= inlineCap then
                walk (rest, eOff + entrySize, cursor,
                      (tag, baseOff + IntInf.fromInt (eOff + valOffDelta)) :: acc)
              else
                walk (rest, eOff + entrySize, cursor + align2 bl,
                      (tag, baseOff + IntInf.fromInt cursor) :: acc)
            end
    in
      walk (sorted, entriesStart, dataStart, [])
    end

  fun writeStandaloneIfdBlockInf (order : byte_order, bigTiff : bool,
                                  baseOff : IntInf.int, tags : raw_tag list,
                                  nextIfdOff : IntInf.int) : Word8Vector.vector =
    let
      val sorted = sortAndValidateTags (bigTiff, tags)
      val blkSize = ifdBlockSize (bigTiff, sorted)
      val arr = Word8Array.array (blkSize, 0w0)
      val n = List.length sorted
      val (entriesStart, entrySize, inlineCap, valOffDelta, nextPos, dataStart) =
        if bigTiff then
          (writeU64w (order, arr, 0, Word64.fromInt n);
           (8, 20, 8, 12, 8 + n * 20, 16 + n * 20))
        else
          (writeU16 (order, arr, 0, n);
           (2, 12, 4, 8, 2 + n * 12, 6 + n * 12))
      fun writeEntries ([], _, _) = ()
        | writeEntries (({tag, fieldType, count, bytes} : raw_tag) :: rest, eOff, cursor) =
            let
              val bl = Word8Vector.length bytes
              val () = writeU16 (order, arr, eOff, tag)
              val () = writeU16 (order, arr, eOff + 2, fieldType)
              val () =
                if bigTiff then writeU64w (order, arr, eOff + 4, Word64.fromInt count)
                else writeU32w (order, arr, eOff + 4, Word32.fromInt count)
              val valSlot = eOff + valOffDelta
            in
              if bl <= inlineCap then
                (Word8Array.copyVec {src = bytes, dst = arr, di = valSlot};
                 writeEntries (rest, eOff + entrySize, cursor))
              else
                let val absOff = baseOff + IntInf.fromInt cursor
                in
                  if bigTiff then writeU64w (order, arr, valSlot, infToW64 absOff)
                  else writeU32w (order, arr, valSlot, checkedClassicU32 absOff);
                  Word8Array.copyVec {src = bytes, dst = arr, di = cursor};
                  writeEntries (rest, eOff + entrySize, cursor + align2 bl)
                end
            end
    in
      writeEntries (sorted, entriesStart, dataStart);
      if bigTiff then writeU64w (order, arr, nextPos, infToW64 nextIfdOff)
      else writeU32w (order, arr, nextPos, checkedClassicU32 nextIfdOff);
      Word8Array.vector arr
    end
end
