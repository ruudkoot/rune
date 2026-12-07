(* Classic TIFF 6.0 (0x002A) and 64-bit BigTIFF (0x002B) binary IFD parser,
   cycle and bounds checker, Exif sub-IFD bridge, and multi-page writer. *)
structure TiffIfd =
struct
  datatype byte_order = LittleEndian | BigEndian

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

  (* ---- Overflow-safe binary readers and writers ---- *)

  fun u8 (v : Word8Vector.vector, off : int) : int =
    Word8.toInt (Word8Vector.sub (v, off))

  fun u16 (order : byte_order, v : Word8Vector.vector, off : int) : int =
    let
      val b0 = u8 (v, off)
      val b1 = u8 (v, off + 1)
    in
      case order of
        LittleEndian => b0 + b1 * 256
      | BigEndian => b0 * 256 + b1
    end

  fun i16 (order : byte_order, v : Word8Vector.vector, off : int) : int =
    let val u = u16 (order, v, off)
    in if u >= 32768 then u - 65536 else u end

  fun u32w (order : byte_order, v : Word8Vector.vector, off : int) : Word32.word =
    let
      val b0 = Word32.fromInt (u8 (v, off))
      val b1 = Word32.fromInt (u8 (v, off + 1))
      val b2 = Word32.fromInt (u8 (v, off + 2))
      val b3 = Word32.fromInt (u8 (v, off + 3))
    in
      case order of
        LittleEndian =>
          Word32.orb (
            Word32.orb (b0, Word32.<< (b1, 0w8)),
            Word32.orb (Word32.<< (b2, 0w16), Word32.<< (b3, 0w24)))
      | BigEndian =>
          Word32.orb (
            Word32.orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
            Word32.orb (Word32.<< (b2, 0w8), b3))
    end

  fun u64w (order : byte_order, v : Word8Vector.vector, off : int) : Word64.word =
    let
      fun b k = Word64.fromInt (u8 (v, off + k))
    in
      case order of
        LittleEndian =>
          Word64.orb (
            Word64.orb (
              Word64.orb (b 0, Word64.<< (b 1, 0w8)),
              Word64.orb (Word64.<< (b 2, 0w16), Word64.<< (b 3, 0w24))),
            Word64.orb (
              Word64.orb (Word64.<< (b 4, 0w32), Word64.<< (b 5, 0w40)),
              Word64.orb (Word64.<< (b 6, 0w48), Word64.<< (b 7, 0w56))))
      | BigEndian =>
          Word64.orb (
            Word64.orb (
              Word64.orb (Word64.<< (b 0, 0w56), Word64.<< (b 1, 0w48)),
              Word64.orb (Word64.<< (b 2, 0w40), Word64.<< (b 3, 0w32))),
            Word64.orb (
              Word64.orb (Word64.<< (b 4, 0w24), Word64.<< (b 5, 0w16)),
              Word64.orb (Word64.<< (b 6, 0w8), b 7)))
    end

  fun w32ToW64 (w : Word32.word) : Word64.word =
    let
      val hi = Word32.toInt (Word32.>> (w, 0w16))
      val lo = Word32.toInt (Word32.andb (w, 0wxFFFF))
    in
      Word64.orb (Word64.<< (Word64.fromInt hi, 0w16), Word64.fromInt lo)
    end

  fun w64ToIntChecked (w : Word64.word, off : int option, maxAllowed : int,
                       err : err_kind, msg : string) : int =
    if maxAllowed < 0 orelse Word64.> (w, Word64.fromInt maxAllowed) then
      fail (err, off, msg)
    else
      Word64.toInt w

  fun word32ToInt32 (w : Word32.word) : Int32.int =
    let
      val hi = Word32.toInt (Word32.>> (w, 0w16))
      val lo = Word32.toInt (Word32.andb (w, 0wxFFFF))
      val hiS = if hi >= 32768 then hi - 65536 else hi
    in
      Int32.+ (Int32.* (Int32.fromInt hiS, 65536), Int32.fromInt lo)
    end

  fun int32ToWord32 (x : Int32.int) : Word32.word =
    let
      val q = Int32.toInt (Int32.div (x, 65536))
      val r = Int32.toInt (Int32.mod (x, 65536))
      val hi = if q < 0 then q + 65536 else q
    in
      Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt r)
    end

  fun word32ToReal (w : Word32.word) : real =
    let
      val hi = Word32.toInt (Word32.>> (w, 0w16))
      val lo = Word32.toInt (Word32.andb (w, 0wxFFFF))
    in
      Real.fromInt hi * 65536.0 + Real.fromInt lo
    end

  fun writeU16 (order : byte_order, arr : Word8Array.array, off : int, n : int) : unit =
    let
      val lo = Word8.fromInt (n mod 256)
      val hi = Word8.fromInt ((n div 256) mod 256)
    in
      case order of
        LittleEndian =>
          (Word8Array.update (arr, off, lo);
           Word8Array.update (arr, off + 1, hi))
      | BigEndian =>
          (Word8Array.update (arr, off, hi);
           Word8Array.update (arr, off + 1, lo))
    end

  fun writeU32w (order : byte_order, arr : Word8Array.array, off : int, w : Word32.word) : unit =
    let
      val b0 = Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))
      val b1 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)))
      val b2 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)))
      val b3 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))
    in
      case order of
        LittleEndian =>
          (Word8Array.update (arr, off, b0);
           Word8Array.update (arr, off + 1, b1);
           Word8Array.update (arr, off + 2, b2);
           Word8Array.update (arr, off + 3, b3))
      | BigEndian =>
          (Word8Array.update (arr, off, b3);
           Word8Array.update (arr, off + 1, b2);
           Word8Array.update (arr, off + 2, b1);
           Word8Array.update (arr, off + 3, b0))
    end

  fun writeU64w (order : byte_order, arr : Word8Array.array, off : int, w : Word64.word) : unit =
    let
      fun byteAt shift =
        Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wxFF)))
    in
      case order of
        LittleEndian =>
          (Word8Array.update (arr, off, byteAt 0w0);
           Word8Array.update (arr, off + 1, byteAt 0w8);
           Word8Array.update (arr, off + 2, byteAt 0w16);
           Word8Array.update (arr, off + 3, byteAt 0w24);
           Word8Array.update (arr, off + 4, byteAt 0w32);
           Word8Array.update (arr, off + 5, byteAt 0w40);
           Word8Array.update (arr, off + 6, byteAt 0w48);
           Word8Array.update (arr, off + 7, byteAt 0w56))
      | BigEndian =>
          (Word8Array.update (arr, off, byteAt 0w56);
           Word8Array.update (arr, off + 1, byteAt 0w48);
           Word8Array.update (arr, off + 2, byteAt 0w40);
           Word8Array.update (arr, off + 3, byteAt 0w32);
           Word8Array.update (arr, off + 4, byteAt 0w24);
           Word8Array.update (arr, off + 5, byteAt 0w16);
           Word8Array.update (arr, off + 6, byteAt 0w8);
           Word8Array.update (arr, off + 7, byteAt 0w0))
    end

  fun sliceBytes (v : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  fun elemSize (bigTiff : bool, fieldType : int) : int option =
    case fieldType of
      1 => SOME 1   (* BYTE *)
    | 2 => SOME 1   (* ASCII *)
    | 3 => SOME 2   (* SHORT *)
    | 4 => SOME 4   (* LONG *)
    | 5 => SOME 8   (* RATIONAL *)
    | 6 => SOME 1   (* SBYTE *)
    | 7 => SOME 1   (* UNDEFINED *)
    | 8 => SOME 2   (* SSHORT *)
    | 9 => SOME 4   (* SLONG *)
    | 10 => SOME 8  (* SRATIONAL *)
    | 11 => SOME 4  (* FLOAT *)
    | 12 => SOME 8  (* DOUBLE *)
    | 13 => SOME 4  (* IFD *)
    | 16 => if bigTiff then SOME 8 else NONE  (* LONG8 *)
    | 17 => if bigTiff then SOME 8 else NONE  (* SLONG8 *)
    | 18 => if bigTiff then SOME 8 else NONE  (* IFD8 *)
    | _ => NONE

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

  fun isVisited (visited : int list, off : int) : bool =
    List.exists (fn x => x = off) visited

  fun accountMeta (metaRef : int ref, maxMeta : int, n : int, off : int) : unit =
    if maxMeta < 0 orelse n > maxMeta - !metaRef then
      fail (ELimitExceeded, SOME off, "TIFF metadata bytes exceed maxMetadataBytes limit")
    else
      metaRef := !metaRef + n

  fun parseSingleIfd {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        bytes : Word8Vector.vector,
        ifdOff : int,
        visitedRef : int list ref,
        metaBytesRef : int ref,
        maxMetadataBytes : int,
        countAllAsMeta : bool
      } : parsed_ifd * int option =
    let
      val len = Word8Vector.length bytes
      val () =
        if isVisited (!visitedRef, ifdOff) then
          fail (ECyclicIfd, SOME ifdOff, "cyclic IFD offset detected")
        else
          visitedRef := ifdOff :: !visitedRef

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

      fun parseEntry (i : int, acc : raw_tag list) : raw_tag list =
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
            val () =
              if countAllAsMeta orelse not (isStructuralTag tag) then
                accountMeta (metaBytesRef, maxMetadataBytes, totalBytes, eOff)
              else ()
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
            parseEntry (i + 1, rt :: acc)
          end

      val tags = parseEntry (0, [])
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
        visitedRef : int list ref,
        metaBytesRef : int ref
      } =
    let
      val () =
        if maxPages <= 0 then
          fail (ELimitExceeded, SOME 0, "maxPages limit must be positive")
        else ()
      val {order, bigTiff, headerSize, firstIfdOff} = parseHeader bytes
      val visitedRef = ref ([] : int list)
      val metaBytesRef = ref 0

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
        visitedRef : int list ref,
        metaBytesRef : int ref
      } =
    let
      val () =
        if maxPages <= 0 then
          fail (ELimitExceeded, SOME 0, "maxPages limit must be positive")
        else ()
      val {order, bigTiff, headerSize, firstIfdOff} = parseHeader bytes
      val visitedRef = ref ([] : int list)
      val metaBytesRef = ref 0
      val (ifd, nextOpt) = parseSingleIfd {
        order = order,
        bigTiff = bigTiff,
        headerSize = headerSize,
        bytes = bytes,
        ifdOff = firstIfdOff,
        visitedRef = visitedRef,
        metaBytesRef = metaBytesRef,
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
    case fieldType of
      1 => SOME (Exif.Bytes bytes)
    | 2 =>
        let
          fun trim n =
            if n <= 0 then 0
            else if Word8Vector.sub (bytes, n - 1) = 0w0 then trim (n - 1)
            else n
          val kept = trim count
        in
          SOME (Exif.Ascii (CharVector.tabulate (kept, fn k =>
            Byte.byteToChar (Word8Vector.sub (bytes, k)))))
        end
    | 3 => SOME (Exif.Shorts (Vector.tabulate (count, fn k => u16 (order, bytes, k * 2))))
    | 4 => SOME (Exif.Longs (Vector.tabulate (count, fn k => u32w (order, bytes, k * 4))))
    | 5 =>
        SOME (Exif.Rationals (Vector.tabulate (count, fn k =>
          (u32w (order, bytes, k * 8), u32w (order, bytes, k * 8 + 4)))))
    | 6 =>
        SOME (Exif.SBytes (Vector.tabulate (count, fn k =>
          Word8.toIntX (Word8Vector.sub (bytes, k)))))
    | 7 => SOME (Exif.Undefined bytes)
    | 8 => SOME (Exif.SShorts (Vector.tabulate (count, fn k => i16 (order, bytes, k * 2))))
    | 9 =>
        SOME (Exif.SLongs (Vector.tabulate (count, fn k =>
          word32ToInt32 (u32w (order, bytes, k * 4)))))
    | 10 =>
        SOME (Exif.SRationals (Vector.tabulate (count, fn k =>
          (word32ToInt32 (u32w (order, bytes, k * 8)),
           word32ToInt32 (u32w (order, bytes, k * 8 + 4))))))
    | 13 => SOME (Exif.Longs (Vector.tabulate (count, fn k => u32w (order, bytes, k * 4))))
    | _ => NONE

  fun encodeExifValue (order : byte_order, tag : int, v : Exif.value) : raw_tag =
    case v of
      Exif.Bytes bv =>
        {tag = tag, fieldType = 1, count = Word8Vector.length bv, bytes = bv}
    | Exif.Ascii s =>
        let
          val n = String.size s
          val bv = Word8Vector.tabulate (n + 1, fn i =>
            if i = n then 0w0 else Byte.charToByte (String.sub (s, i)))
        in
          {tag = tag, fieldType = 2, count = n + 1, bytes = bv}
        end
    | Exif.Shorts vec =>
        let
          val n = Vector.length vec
          val arr = Word8Array.array (n * 2, 0w0)
          val () = Vector.appi (fn (k, x) => writeU16 (order, arr, k * 2, x)) vec
        in
          {tag = tag, fieldType = 3, count = n, bytes = Word8Array.vector arr}
        end
    | Exif.Longs vec =>
        let
          val n = Vector.length vec
          val arr = Word8Array.array (n * 4, 0w0)
          val () = Vector.appi (fn (k, w) => writeU32w (order, arr, k * 4, w)) vec
        in
          {tag = tag, fieldType = 4, count = n, bytes = Word8Array.vector arr}
        end
    | Exif.Rationals vec =>
        let
          val n = Vector.length vec
          val arr = Word8Array.array (n * 8, 0w0)
          val () = Vector.appi (fn (k, (num, den)) =>
            (writeU32w (order, arr, k * 8, num);
             writeU32w (order, arr, k * 8 + 4, den))) vec
        in
          {tag = tag, fieldType = 5, count = n, bytes = Word8Array.vector arr}
        end
    | Exif.SBytes vec =>
        let
          val n = Vector.length vec
          val bv = Word8Vector.tabulate (n, fn k =>
            let val x = Vector.sub (vec, k)
            in Word8.fromInt (if x < 0 then x + 256 else x) end)
        in
          {tag = tag, fieldType = 6, count = n, bytes = bv}
        end
    | Exif.Undefined bv =>
        {tag = tag, fieldType = 7, count = Word8Vector.length bv, bytes = bv}
    | Exif.SShorts vec =>
        let
          val n = Vector.length vec
          val arr = Word8Array.array (n * 2, 0w0)
          val () = Vector.appi (fn (k, x) =>
            let val u = if x < 0 then x + 65536 else x
            in writeU16 (order, arr, k * 2, u) end) vec
        in
          {tag = tag, fieldType = 8, count = n, bytes = Word8Array.vector arr}
        end
    | Exif.SLongs vec =>
        let
          val n = Vector.length vec
          val arr = Word8Array.array (n * 4, 0w0)
          val () = Vector.appi (fn (k, x) => writeU32w (order, arr, k * 4, int32ToWord32 x)) vec
        in
          {tag = tag, fieldType = 9, count = n, bytes = Word8Array.vector arr}
        end
    | Exif.SRationals vec =>
        let
          val n = Vector.length vec
          val arr = Word8Array.array (n * 8, 0w0)
          val () = Vector.appi (fn (k, (num, den)) =>
            (writeU32w (order, arr, k * 8, int32ToWord32 num);
             writeU32w (order, arr, k * 8 + 4, int32ToWord32 den))) vec
        in
          {tag = tag, fieldType = 10, count = n, bytes = Word8Array.vector arr}
        end

  fun parseExifFromIfd {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        bytes : Word8Vector.vector,
        mainTags : raw_tag list,
        visitedRef : int list ref,
        metaBytesRef : int ref,
        maxMetadataBytes : int
      } : Exif.t option =
    let
      val len = Word8Vector.length bytes

      fun readSubIfdPtr (tags : raw_tag list, ptrTag : int) : int option =
        case findTag (tags, ptrTag) of
          NONE => NONE
        | SOME rt =>
            (case readUIntOne (order, rt, maxIntVal) of
               NONE => NONE
             | SOME off =>
                 if off = 0 then NONE
                 else if off < headerSize then
                   fail (EInvalidIfd, SOME off, "sub-IFD offset points inside header")
                 else if off >= len then
                   fail (ETruncatedData, SOME off, "sub-IFD offset beyond end of file")
                 else SOME off)

      val exifPtr = readSubIfdPtr (mainTags, tagExifIfd)
      val gpsPtr = readSubIfdPtr (mainTags, tagGpsIfd)
      val hasCameraMain = List.exists (fn (t : raw_tag) => isExifIfd0CameraTag (#tag t)) mainTags
    in
      if not (Option.isSome exifPtr) andalso not (Option.isSome gpsPtr) andalso not hasCameraMain then
        NONE
      else
        let
          val exifOrder =
            case order of
              LittleEndian => Exif.LittleEndian
            | BigEndian => Exif.BigEndian
          val baseExif = Exif.parse (Exif.toBytes exifOrder Exif.empty)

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
                  val (subIfd, _) = parseSingleIfd {
                    order = order, bigTiff = bigTiff, headerSize = headerSize,
                    bytes = bytes, ifdOff = subOff, visitedRef = visitedRef,
                    metaBytesRef = metaBytesRef, maxMetadataBytes = maxMetadataBytes,
                    countAllAsMeta = true
                  }
                  val subTags = #tags subIfd
                  val interopPtr = readSubIfdPtr (subTags, tagInteropIfd)
                  val exA = addTags (Exif.ExifIfd, subTags, [tagInteropIfd], ex1)
                in
                  case interopPtr of
                    NONE => exA
                  | SOME iOff =>
                      let
                        val (iIfd, _) = parseSingleIfd {
                          order = order, bigTiff = bigTiff, headerSize = headerSize,
                          bytes = bytes, ifdOff = iOff, visitedRef = visitedRef,
                          metaBytesRef = metaBytesRef, maxMetadataBytes = maxMetadataBytes,
                          countAllAsMeta = true
                        }
                      in
                        addTags (Exif.InteropIfd, #tags iIfd, [], exA)
                      end
                end

          val ex3 =
            case gpsPtr of
              NONE => ex2
            | SOME gOff =>
                let
                  val (gIfd, _) = parseSingleIfd {
                    order = order, bigTiff = bigTiff, headerSize = headerSize,
                    bytes = bytes, ifdOff = gOff, visitedRef = visitedRef,
                    metaBytesRef = metaBytesRef, maxMetadataBytes = maxMetadataBytes,
                    countAllAsMeta = true
                  }
                in
                  addTags (Exif.GpsIfd, #tags gIfd, [], ex2)
                end
        in
          SOME ex3
        end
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
         if count < 0 orelse Word8Vector.length bytes <> count * es then
           fail (EInvalidIfd, NONE,
                 "raw_tag payload length does not match count * element size for tag "
                 ^ Int.toString tag)
         else ())

  fun insertTagSorted (t : raw_tag, []) = [t]
    | insertTagSorted (t, (x : raw_tag) :: xs) =
        if #tag t < #tag x then t :: x :: xs
        else if #tag t = #tag x then t :: xs
        else x :: insertTagSorted (t, xs)

  fun sortAndValidateTags (bigTiff : bool, tags : raw_tag list) : raw_tag list =
    List.foldl (fn (t, acc) => (validateRawTag (bigTiff, t); insertTagSorted (t, acc))) [] tags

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

                val mainTags0 =
                  let
                    val t1 = dummyChunkTag :: tags
                    val t2 = if hasExif then makeIfdPtrTag (order, bigTiff, tagExifIfd, 0) :: t1 else t1
                    val t3 = if hasGps then makeIfdPtrTag (order, bigTiff, tagGpsIfd, 0) :: t2 else t2
                  in
                    sortAndValidateTags (bigTiff, t3)
                  end
                val exifTags0 =
                  if hasExif then
                    let
                      val base = Option.getOpt (exifSub, [])
                      val withInterop =
                        if hasInterop then makeIfdPtrTag (order, bigTiff, tagInteropIfd, 0) :: base
                        else base
                    in
                      sortAndValidateTags (bigTiff, withInterop)
                    end
                  else []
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
                        val aOff = align2 cOff
                        val chLen = Word8Vector.length ch
                      in
                        placeChunks (cs, aOff + chLen, aOff :: offsRev)
                      end
                val (pageEnd, chunkOffs) = placeChunks (chunks, chunksStart, [])

                (* Replace placeholder tags with real offsets *)
                val realChunkTag = makeOffsetTag (order, bigTiff, chunkOffsetsTag, chunkOffs)
                val mainTagsFinal =
                  let
                    val t1 = insertTagSorted (realChunkTag, mainTags0)
                    val t2 = if hasExif then insertTagSorted (makeIfdPtrTag (order, bigTiff, tagExifIfd, exifOff), t1) else t1
                    val t3 = if hasGps then insertTagSorted (makeIfdPtrTag (order, bigTiff, tagGpsIfd, gpsOff), t2) else t2
                  in
                    t3
                  end
                val exifTagsFinal =
                  if hasExif andalso hasInterop then
                    insertTagSorted (makeIfdPtrTag (order, bigTiff, tagInteropIfd, interopOff), exifTags0)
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
end
