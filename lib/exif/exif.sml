(* Shared TIFF 6.0 / Exif 2.32 IFD metadata reader and writer
   (docs/plans/lib/image.md, M2). *)

(* Implements: EXIF *)
structure Exif :> EXIF =
struct
  datatype byte_order = datatype Binary.order

  datatype ifd_kind =
      Ifd0
    | Ifd1
    | ExifIfd
    | GpsIfd
    | InteropIfd

  datatype value =
      Bytes of Word8Vector.vector
    | Ascii of string
    | Shorts of int vector
    | Longs of Word32.word vector
    | Rationals of (Word32.word * Word32.word) vector
    | SBytes of int vector
    | Undefined of Word8Vector.vector
    | SShorts of int vector
    | SLongs of Int32.int vector
    | SRationals of (Int32.int * Int32.int) vector

  type entry = {ifd : ifd_kind, tag : int, value : value}

  datatype error_code =
      InvalidHeader
    | InvalidByteOrder
    | InvalidOffset
    | CyclicIfd
    | LimitExceeded
    | TruncatedData
    | InvalidApp1Prefix

  exception ExifError of {code : error_code, offset : int option, message : string}

  fun ifdRank Ifd0 = 0
    | ifdRank Ifd1 = 1
    | ifdRank ExifIfd = 2
    | ifdRank GpsIfd = 3
    | ifdRank InteropIfd = 4

  fun compareKey ((ifd1, tag1), (ifd2, tag2)) =
    case Int.compare (ifdRank ifd1, ifdRank ifd2) of
      EQUAL => Int.compare (tag1, tag2)
    | c => c

  structure EntryMap = OrdMapFn (struct type ord_key = ifd_kind * int val compare = compareKey end)

  type t = {
    order : byte_order,
    entries : value EntryMap.map
  }

  (* ---- Constants ---- *)

  val maxTotalEntries = 4096
  val maxTotalIfds = 1024
  val maxDecodedBytesHard = 67108864

  val tagGpsLatRef = 0x0001
  val tagGpsLat = 0x0002
  val tagGpsLonRef = 0x0003
  val tagGpsLon = 0x0004
  val tagGpsAltRef = 0x0005
  val tagGpsAlt = 0x0006
  val tagMake = 0x010F
  val tagModel = 0x0110
  val tagOrientation = 0x0112
  val tagXResolution = 0x011A
  val tagYResolution = 0x011B
  val tagResolutionUnit = 0x0128
  val tagSoftware = 0x0131
  val tagExifIfd = 0x8769
  val tagGpsIfd = 0x8825
  val tagDateTimeOriginal = 0x9003
  val tagInteropIfd = 0xA005

  val app1Prefix =
    Word8Vector.fromList [0wx45, 0wx78, 0wx69, 0wx66, 0wx00, 0wx00]

  fun fail (code, offset, message) =
    raise ExifError {code = code, offset = offset, message = message}

  (* ---- Endian binary helpers (via lib/binary) ---- *)

  fun readU16 (order, v, off) = Binary.getU16 order (v, off)
  fun readI16 (order, v, off) = Binary.getI16 order (v, off)
  fun readU32 (order, v, off) = Binary.getU32 order (v, off)
  fun readI32 (order, v, off) = Binary.getI32 order (v, off)
  fun writeU16 (order, arr, off, n) = Binary.setU16 order (arr, off, n)
  fun writeU32 (order, arr, off, w) = Binary.setU32 order (arr, off, w)

  fun validateTag tag =
    if tag < 0 orelse tag > 65535 then
      fail (InvalidHeader, NONE, "TIFF tag must be in 0..65535")
    else ()

  fun validateValue v =
    case v of
      Shorts vec =>
        Vector.app (fn x =>
          if x < 0 orelse x > 65535 then
            fail (InvalidHeader, NONE, "TIFF SHORT value out of 0..65535 range")
          else ()) vec
    | SBytes vec =>
        Vector.app (fn x =>
          if x < ~128 orelse x > 127 then
            fail (InvalidHeader, NONE, "TIFF SBYTE value out of ~128..127 range")
          else ()) vec
    | SShorts vec =>
        Vector.app (fn x =>
          if x < ~32768 orelse x > 32767 then
            fail (InvalidHeader, NONE, "TIFF SSHORT value out of ~32768..32767 range")
          else ()) vec
    | _ => ()

  (* ---- Parsing ---- *)

  fun typeElemSize 1 = SOME 1   (* BYTE *)
    | typeElemSize 2 = SOME 1   (* ASCII *)
    | typeElemSize 3 = SOME 2   (* SHORT *)
    | typeElemSize 4 = SOME 4   (* LONG *)
    | typeElemSize 5 = SOME 8   (* RATIONAL *)
    | typeElemSize 6 = SOME 1   (* SBYTE *)
    | typeElemSize 7 = SOME 1   (* UNDEFINED *)
    | typeElemSize 8 = SOME 2   (* SSHORT *)
    | typeElemSize 9 = SOME 4   (* SLONG *)
    | typeElemSize 10 = SOME 8  (* SRATIONAL *)
    | typeElemSize 13 = SOME 4  (* IFD pointer (TIFF Tech Note 1) *)
    | typeElemSize _ = NONE

  fun decodeAscii (bytes, dataOff, count) =
    let
      fun trimEnd n =
        if n <= 0 then 0
        else if Word8Vector.sub (bytes, dataOff + n - 1) = 0w0 then trimEnd (n - 1)
        else n
      val kept = trimEnd count
    in
      CharVector.tabulate (kept, fn k => Byte.byteToChar (Word8Vector.sub (bytes, dataOff + k)))
    end

  val fieldTypeSize = typeElemSize

  fun decodeField (order : byte_order) ({fieldType, count, bytes, offset = dataOff} : {fieldType : int, count : int, bytes : Word8Vector.vector, offset : int}) : value option =
    case typeElemSize fieldType of
      NONE => NONE
    | SOME elemSize =>
        let
          val len = Word8Vector.length bytes
          val () =
            if count < 0 orelse dataOff < 0 orelse dataOff > len
               orelse count > (len - dataOff) div elemSize then
              fail (TruncatedData, SOME dataOff, "TIFF field span exceeds input buffer")
            else ()
        in
          case fieldType of
            1 => SOME (Bytes (Word8Vector.tabulate (count, fn k => Word8Vector.sub (bytes, dataOff + k))))
          | 2 => SOME (Ascii (decodeAscii (bytes, dataOff, count)))
          | 3 => SOME (Shorts (Vector.tabulate (count, fn k => readU16 (order, bytes, dataOff + 2 * k))))
          | 4 => SOME (Longs (Vector.tabulate (count, fn k => readU32 (order, bytes, dataOff + 4 * k))))
          | 5 =>
              SOME (Rationals (Vector.tabulate (count, fn k =>
                (readU32 (order, bytes, dataOff + 8 * k),
                 readU32 (order, bytes, dataOff + 8 * k + 4)))))
          | 6 =>
              SOME (SBytes (Vector.tabulate (count, fn k =>
                Binary.getI8 (bytes, dataOff + k))))
          | 7 => SOME (Undefined (Word8Vector.tabulate (count, fn k => Word8Vector.sub (bytes, dataOff + k))))
          | 8 => SOME (SShorts (Vector.tabulate (count, fn k => readI16 (order, bytes, dataOff + 2 * k))))
          | 9 => SOME (SLongs (Vector.tabulate (count, fn k => readI32 (order, bytes, dataOff + 4 * k))))
          | 10 =>
              SOME (SRationals (Vector.tabulate (count, fn k =>
                (readI32 (order, bytes, dataOff + 8 * k),
                 readI32 (order, bytes, dataOff + 8 * k + 4)))))
          | 13 => SOME (Longs (Vector.tabulate (count, fn k => readU32 (order, bytes, dataOff + 4 * k))))
          | _ => NONE
        end

  fun decodeValue (order, bytes, fieldType, dataOff, count) =
    case decodeField order {fieldType = fieldType, count = count, bytes = bytes, offset = dataOff} of
      SOME v => v
    | NONE => fail (InvalidHeader, SOME dataOff, "unexpected TIFF field type")

  fun subIfdTarget (Ifd0, tag) =
        if tag = tagExifIfd then SOME ExifIfd
        else if tag = tagGpsIfd then SOME GpsIfd
        else NONE
    | subIfdTarget (ExifIfd, tag) =
        if tag = tagInteropIfd then SOME InteropIfd
        else NONE
    | subIfdTarget _ = NONE

  fun parse bytes =
    let
      val len = Word8Vector.length bytes
      val () =
        if len < 8 then
          fail (TruncatedData, SOME 0, "TIFF header truncated (need at least 8 bytes)")
        else ()
      val b0 = Word8Vector.sub (bytes, 0)
      val b1 = Word8Vector.sub (bytes, 1)
      val order =
        if b0 = 0wx49 andalso b1 = 0wx49 then LittleEndian
        else if b0 = 0wx4D andalso b1 = 0wx4D then BigEndian
        else fail (InvalidByteOrder, SOME 0, "invalid TIFF byte order mark (expected 'II' or 'MM')")
      val magic = readU16 (order, bytes, 2)
      val () =
        if magic <> 42 then
          fail (InvalidHeader, SOME 2, "invalid TIFF magic number (expected 0x002A)")
        else ()
      fun checkIfdOffset (offW, srcOff, label) =
        case Binary.u32ToInt offW of
          NONE => fail (InvalidOffset, SOME srcOff, label ^ " offset out of range")
        | SOME off =>
            if off < 8 orelse off >= len then
              fail (InvalidOffset, SOME srcOff, label ^ " offset out of range")
            else off

      val ifd0OffW = readU32 (order, bytes, 4)
      val ifd0Off = checkIfdOffset (ifd0OffW, 4, "IFD0")

      val visited = ref IntSet.empty
      val totalIfds = ref 0
      val totalEntries = ref 0
      val totalDecodedBytes = ref 0
      val maxDecodedBytes =
        let
          val doubled =
            if len >= maxDecodedBytesHard div 2 then maxDecodedBytesHard
            else 2 * len
        in
          Int.min (maxDecodedBytesHard, Int.max (65536, doubled))
        end
      val accEntries = ref (EntryMap.empty : value EntryMap.map)

      fun isVisited off = IntSet.member (!visited, off)
      fun markVisited off =
        let
          val () =
            if !totalIfds >= maxTotalIfds then
              fail (LimitExceeded, SOME off, "Exif IFD count exceeds 1024 limit")
            else totalIfds := !totalIfds + 1
        in
          visited := IntSet.add (!visited, off)
        end

      (* Validate any trailing IFD2+ chain links for cycles and entry limits without storing entries. *)
      fun validateExtraChain ifdOff =
        let
          val () =
            if isVisited ifdOff then
              fail (CyclicIfd, SOME ifdOff, "cyclic IFD offset detected")
            else markVisited ifdOff
          val () =
            if len - ifdOff < 2 then
              fail (TruncatedData, SOME ifdOff, "truncated IFD entry count")
            else ()
          val count = readU16 (order, bytes, ifdOff)
          val () =
            if count > maxTotalEntries - !totalEntries then
              fail (LimitExceeded, SOME ifdOff, "Exif IFD entry count exceeds 4096 limit")
            else totalEntries := !totalEntries + count
          val dirSize = 6 + count * 12
          val () =
            if len - ifdOff < dirSize then
              fail (TruncatedData, SOME ifdOff, "truncated IFD directory")
            else ()
          val nextPos = ifdOff + 2 + count * 12
          val nextOffW = readU32 (order, bytes, nextPos)
        in
          if nextOffW = 0w0 then ()
          else validateExtraChain (checkIfdOffset (nextOffW, nextPos, "next IFD"))
        end

      fun parseIfd (kind, ifdOff) =
        let
          val () =
            if isVisited ifdOff then
              fail (CyclicIfd, SOME ifdOff, "cyclic IFD offset detected")
            else markVisited ifdOff
          val () =
            if len - ifdOff < 2 then
              fail (TruncatedData, SOME ifdOff, "truncated IFD entry count")
            else ()
          val count = readU16 (order, bytes, ifdOff)
          val () =
            if count > maxTotalEntries - !totalEntries then
              fail (LimitExceeded, SOME ifdOff, "Exif IFD entry count exceeds 4096 limit")
            else totalEntries := !totalEntries + count
          val dirSize = 6 + count * 12
          val () =
            if len - ifdOff < dirSize then
              fail (TruncatedData, SOME ifdOff, "truncated IFD directory")
            else ()

          fun loop (i, subIfds) =
            if i >= count then List.rev subIfds
            else
              let
                val entryOff = ifdOff + 2 + i * 12
                val tag = readU16 (order, bytes, entryOff)
                val fieldType = readU16 (order, bytes, entryOff + 2)
                val valCountW = readU32 (order, bytes, entryOff + 4)
              in
                case typeElemSize fieldType of
                  NONE => loop (i + 1, subIfds)
                | SOME elemSize =>
                    let
                      val valCount =
                        case Binary.u32ToInt valCountW of
                          NONE => fail (TruncatedData, SOME entryOff, "IFD field value length exceeds payload")
                        | SOME c =>
                            if c < 0 orelse c > len div elemSize then
                              fail (TruncatedData, SOME entryOff, "IFD field value length exceeds payload")
                            else c
                      val totalBytes = valCount * elemSize
                      val dataOff =
                        if totalBytes <= 4 then entryOff + 8
                        else
                          let
                            val valOffW = readU32 (order, bytes, entryOff + 8)
                            val valOff = checkIfdOffset (valOffW, entryOff + 8, "IFD value")
                          in
                            if totalBytes > len - valOff then
                              fail (TruncatedData, SOME valOff, "IFD out-of-line value truncated")
                            else valOff
                          end
                      val () =
                        if totalBytes > maxDecodedBytes - !totalDecodedBytes then
                          fail (LimitExceeded, SOME entryOff, "Exif decoded value bytes exceed limit")
                        else totalDecodedBytes := !totalDecodedBytes + totalBytes
                    in
                      case subIfdTarget (kind, tag) of
                        SOME targetKind =>
                          if (fieldType = 4 orelse fieldType = 13) andalso valCount = 1 then
                            let
                              val subOffW = readU32 (order, bytes, dataOff)
                              val subOff = checkIfdOffset (subOffW, entryOff, "sub-IFD")
                            in
                              loop (i + 1, (targetKind, subOff) :: subIfds)
                            end
                          else
                            let
                              val v = decodeValue (order, bytes, fieldType, dataOff, valCount)
                            in
                              accEntries := EntryMap.insert (!accEntries, (kind, tag), v);
                              loop (i + 1, subIfds)
                            end
                      | NONE =>
                          let
                            val v = decodeValue (order, bytes, fieldType, dataOff, valCount)
                          in
                            accEntries := EntryMap.insert (!accEntries, (kind, tag), v);
                            loop (i + 1, subIfds)
                          end
                    end
              end

          val subIfds = loop (0, [])
          val nextPos = ifdOff + 2 + count * 12
          val nextOffW = readU32 (order, bytes, nextPos)
          val () = List.app parseIfd subIfds
        in
          if nextOffW = 0w0 then ()
          else
            case kind of
              Ifd0 => parseIfd (Ifd1, checkIfdOffset (nextOffW, nextPos, "IFD1"))
            | Ifd1 => validateExtraChain (checkIfdOffset (nextOffW, nextPos, "next IFD"))
            | _ => validateExtraChain (checkIfdOffset (nextOffW, nextPos, "sub-IFD next"))
        end

      val () = parseIfd (Ifd0, ifd0Off)
    in
      {order = order, entries = !accEntries}
    end

  fun hasApp1Prefix bytes =
    Word8Vector.length bytes >= 6 andalso
    let
      fun eq i =
        if i >= 6 then true
        else Word8Vector.sub (bytes, i) = Word8Vector.sub (app1Prefix, i) andalso eq (i + 1)
    in
      eq 0
    end

  fun parseApp1 bytes =
    if not (hasApp1Prefix bytes) then
      fail (InvalidApp1Prefix, SOME 0, "expected JPEG APP1 \"Exif\\0\\0\" prefix")
    else
      let
        val tiffBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 6, NONE))
      in
        parse tiffBytes
        handle ExifError {code, offset, message} =>
          raise ExifError {
            code = code,
            offset = Option.map (fn n => n + 6) offset,
            message = message
          }
      end

  (* ---- Serialization ---- *)

  fun align2 n = n + (n mod 2)

  fun valueMeta v =
    case v of
      Bytes bv =>
        let val n = Word8Vector.length bv in (1, n, n) end
    | Ascii s =>
        let val n = String.size s + 1 in (2, n, n) end
    | Shorts vec =>
        let val n = Vector.length vec in (3, n, 2 * n) end
    | Longs vec =>
        let val n = Vector.length vec in (4, n, 4 * n) end
    | Rationals vec =>
        let val n = Vector.length vec in (5, n, 8 * n) end
    | SBytes vec =>
        let val n = Vector.length vec in (6, n, n) end
    | Undefined bv =>
        let val n = Word8Vector.length bv in (7, n, n) end
    | SShorts vec =>
        let val n = Vector.length vec in (8, n, 2 * n) end
    | SLongs vec =>
        let val n = Vector.length vec in (9, n, 4 * n) end
    | SRationals vec =>
        let val n = Vector.length vec in (10, n, 8 * n) end

  fun writeValuePayload (order, arr, off, v) =
    case v of
      Bytes bv =>
        Word8Vector.appi (fn (k, b) => Word8Array.update (arr, off + k, b)) bv
    | Ascii s =>
        let
          val n = String.size s
          fun go i =
            if i >= n then Word8Array.update (arr, off + n, 0w0)
            else (Word8Array.update (arr, off + i, Byte.charToByte (String.sub (s, i))); go (i + 1))
        in
          go 0
        end
    | Shorts vec =>
        Vector.appi (fn (k, x) => writeU16 (order, arr, off + 2 * k, x)) vec
    | Longs vec =>
        Vector.appi (fn (k, w) => writeU32 (order, arr, off + 4 * k, w)) vec
    | Rationals vec =>
        Vector.appi (fn (k, (num, den)) =>
          (writeU32 (order, arr, off + 8 * k, num);
           writeU32 (order, arr, off + 8 * k + 4, den))) vec
    | SBytes vec =>
        Vector.appi (fn (k, x) =>
          let val b = if x < 0 then x + 256 else x
          in Word8Array.update (arr, off + k, Word8.fromInt b) end) vec
    | Undefined bv =>
        Word8Vector.appi (fn (k, b) => Word8Array.update (arr, off + k, b)) bv
    | SShorts vec =>
        Vector.appi (fn (k, x) =>
          let val u = if x < 0 then x + 65536 else x
          in writeU16 (order, arr, off + 2 * k, u) end) vec
    | SLongs vec =>
        Vector.appi (fn (k, x) =>
          writeU32 (order, arr, off + 4 * k, Binary.int32ToWord32 x)) vec
    | SRationals vec =>
        Vector.appi (fn (k, (num, den)) =>
          (writeU32 (order, arr, off + 8 * k, Binary.int32ToWord32 num);
           writeU32 (order, arr, off + 8 * k + 4, Binary.int32ToWord32 den))) vec

  fun encodeField (order : byte_order) (v : value) : {fieldType : int, count : int, bytes : Word8Vector.vector} =
    let
      val () = validateValue v
      val (fieldType, count, byteLen) = valueMeta v
      val arr = Word8Array.array (byteLen, 0w0)
      val () = writeValuePayload (order, arr, 0, v)
    in
      {fieldType = fieldType, count = count, bytes = Word8Array.vector arr}
    end

  fun outOfLineSize items =
    List.foldl (fn ((_, v), acc) =>
      let val (_, _, byteLen) = valueMeta v
      in if byteLen > 4 then acc + align2 byteLen else acc end) 0 items

  fun ifdBlockSize (entryCount, items) =
    if entryCount > 65535 then
      fail (LimitExceeded, NONE, "IFD entry count exceeds TIFF 16-bit maximum")
    else
      6 + 12 * entryCount + outOfLineSize items

  fun writeIfd (order, arr, ifdOff, items, nextIfdOff) =
    let
      val count = List.length items
      val () = writeU16 (order, arr, ifdOff, count)
      val dataStart = ifdOff + 6 + 12 * count
      fun go ([], _, _) = ()
        | go ((tag, v) :: rest, entryOff, dataCursor) =
            let
              val (typeCode, valCount, byteLen) = valueMeta v
              val () = writeU16 (order, arr, entryOff, tag)
              val () = writeU16 (order, arr, entryOff + 2, typeCode)
              val () = writeU32 (order, arr, entryOff + 4, Word32.fromInt valCount)
            in
              if byteLen <= 4 then
                (writeValuePayload (order, arr, entryOff + 8, v);
                 go (rest, entryOff + 12, dataCursor))
              else
                (writeU32 (order, arr, entryOff + 8, Word32.fromInt dataCursor);
                 writeValuePayload (order, arr, dataCursor, v);
                 go (rest, entryOff + 12, dataCursor + align2 byteLen))
            end
    in
      go (items, ifdOff + 2, dataStart);
      writeU32 (order, arr, ifdOff + 2 + 12 * count, Word32.fromInt nextIfdOff)
    end

  fun toBytes order ({entries, ...} : t) =
    let
      fun collect (kind, skipTags) =
        EntryMap.foldli (fn ((ifd, tag), value, acc) =>
          if ifd = kind andalso not (List.exists (fn s => s = tag) skipTags) then
            (validateTag tag; validateValue value; IntMap.insert (acc, tag, value))
          else acc) IntMap.empty entries

      val ifd0Map = collect (Ifd0, [tagExifIfd, tagGpsIfd])
      val ifd1Map = collect (Ifd1, [])
      val exifMap = collect (ExifIfd, [tagInteropIfd])
      val gpsMap = collect (GpsIfd, [])
      val interopMap = collect (InteropIfd, [])

      val ifd0Raw = IntMap.toList ifd0Map
      val ifd1Raw = IntMap.toList ifd1Map
      val exifRaw = IntMap.toList exifMap
      val gpsRaw = IntMap.toList gpsMap
      val interopRaw = IntMap.toList interopMap

      val hasInterop = not (IntMap.isEmpty interopMap)
      val hasExif = not (IntMap.isEmpty exifMap) orelse hasInterop
      val hasGps = not (IntMap.isEmpty gpsMap)
      val hasIfd1 = not (IntMap.isEmpty ifd1Map)

      val ifd0Count =
        IntMap.size ifd0Map +
        (if hasExif then 1 else 0) +
        (if hasGps then 1 else 0)
      val exifCount =
        IntMap.size exifMap + (if hasInterop then 1 else 0)

      val ifd0Off = 8
      val ifd0Size = ifdBlockSize (ifd0Count, ifd0Raw)

      val exifOff = ifd0Off + ifd0Size
      val exifSize = if hasExif then ifdBlockSize (exifCount, exifRaw) else 0

      val interopOff = exifOff + exifSize
      val interopSize =
        if hasInterop then ifdBlockSize (IntMap.size interopMap, interopRaw) else 0

      val gpsOff = interopOff + interopSize
      val gpsSize =
        if hasGps then ifdBlockSize (IntMap.size gpsMap, gpsRaw) else 0

      val ifd1Off = gpsOff + gpsSize
      val ifd1Size =
        if hasIfd1 then ifdBlockSize (IntMap.size ifd1Map, ifd1Raw) else 0

      val totalSize = ifd1Off + ifd1Size
      val () =
        if totalSize div 65536 >= 65536 then
          fail (LimitExceeded, NONE, "serialized TIFF payload exceeds 32-bit offset limit")
        else ()

      val ifd0Items =
        let
          val m1 =
            if hasExif then
              IntMap.insert (ifd0Map, tagExifIfd, Longs (Vector.fromList [Word32.fromInt exifOff]))
            else ifd0Map
          val m2 =
            if hasGps then
              IntMap.insert (m1, tagGpsIfd, Longs (Vector.fromList [Word32.fromInt gpsOff]))
            else m1
        in
          IntMap.toList m2
        end

      val exifItems =
        if hasInterop then
          IntMap.toList (IntMap.insert (exifMap, tagInteropIfd, Longs (Vector.fromList [Word32.fromInt interopOff])))
        else exifRaw

      val arr = Word8Array.array (totalSize, 0w0)
      val () =
        case order of
          LittleEndian =>
            (Word8Array.update (arr, 0, 0wx49);
             Word8Array.update (arr, 1, 0wx49))
        | BigEndian =>
            (Word8Array.update (arr, 0, 0wx4D);
             Word8Array.update (arr, 1, 0wx4D))
      val () = writeU16 (order, arr, 2, 42)
      val () = writeU32 (order, arr, 4, Word32.fromInt ifd0Off)

      val () = writeIfd (order, arr, ifd0Off, ifd0Items, if hasIfd1 then ifd1Off else 0)
      val () = if hasExif then writeIfd (order, arr, exifOff, exifItems, 0) else ()
      val () = if hasInterop then writeIfd (order, arr, interopOff, interopRaw, 0) else ()
      val () = if hasGps then writeIfd (order, arr, gpsOff, gpsRaw, 0) else ()
      val () = if hasIfd1 then writeIfd (order, arr, ifd1Off, ifd1Raw, 0) else ()
    in
      Word8Array.vector arr
    end

  fun toApp1Bytes order exif =
    Word8Vector.concat [app1Prefix, toBytes order exif]

  (* ---- Inspection and editing ---- *)

  val empty : t = {order = LittleEndian, entries = EntryMap.empty}

  fun byteOrder ({order, ...} : t) = order

  fun entries ({entries, ...} : t) =
    List.map (fn ((ifd, tag), value) => {ifd = ifd, tag = tag, value = value}) (EntryMap.toList entries)

  fun lookup ({entries, ...} : t, ifd, tag) =
    EntryMap.find (entries, (ifd, tag))

  fun set ({order, entries} : t, {ifd, tag, value}) =
    (validateTag tag;
     validateValue value;
     {order = order, entries = EntryMap.insert (entries, (ifd, tag), value)})

  fun remove ({order, entries} : t, ifd, tag) =
    {order = order, entries = EntryMap.remove (entries, (ifd, tag))}

  (* ---- Common camera and geometry tag helpers ---- *)

  fun orientation exif =
    case lookup (exif, Ifd0, tagOrientation) of
      SOME (Shorts v) =>
        if Vector.length v >= 1 then
          let val n = Vector.sub (v, 0)
          in if n >= 1 andalso n <= 8 then SOME n else NONE end
        else NONE
    | _ => NONE

  fun setOrientation (exif, n) =
    if n < 1 orelse n > 8 then
      fail (InvalidHeader, NONE, "Exif orientation must be in 1..8")
    else
      set (exif, {ifd = Ifd0, tag = tagOrientation, value = Shorts (Vector.fromList [n])})

  fun readFirstRational (exif, tag) =
    case lookup (exif, Ifd0, tag) of
      SOME (Rationals v) =>
        if Vector.length v >= 1 then
          let val (num, den) = Vector.sub (v, 0)
          in
            if den = 0w0 then NONE
            else SOME (Binary.word32ToReal num / Binary.word32ToReal den)
          end
        else NONE
    | _ => NONE

  fun dpi exif =
    case (readFirstRational (exif, tagXResolution), readFirstRational (exif, tagYResolution)) of
      (SOME xr, SOME yr) =>
        let
          val scaleOpt =
            case lookup (exif, Ifd0, tagResolutionUnit) of
              NONE => SOME 1.0
            | SOME (Shorts v) =>
                if Vector.length v >= 1 then
                  case Vector.sub (v, 0) of
                    2 => SOME 1.0
                  | 3 => SOME 2.54
                  | _ => NONE
                else NONE
            | _ => NONE
        in
          case scaleOpt of
            SOME scale => SOME {x = xr * scale, y = yr * scale}
          | NONE => NONE
        end
    | _ => NONE

  fun gcd (a, 0) = a
    | gcd (a, b) = gcd (b, a mod b)

  fun gcdLarge (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if b = 0 then a else gcdLarge (b, a mod b)

  fun realToPositiveRational v =
    if not (Real.isFinite v) orelse v <= 0.0 orelse v > 2000000000.0 then
      fail (InvalidHeader, NONE, "DPI values must be finite positive numbers")
    else
      let
        val scale =
          if v < 0.0001 then 1000000000
          else if v < 0.01 then 1000000
          else if v <= 200000.0 then 10000
          else if v <= 20000000.0 then 100
          else 1
        val scaleI = IntInf.fromInt scale
        val rawNum = Real.toLargeInt IEEEReal.TO_NEAREST (v * Real.fromInt scale)
        val num = if rawNum < 1 then IntInf.fromInt 1 else rawNum
        val g = gcdLarge (num, scaleI)
      in
        (Word32.fromLargeInt (IntInf.quot (num, g)), Word32.fromLargeInt (IntInf.quot (scaleI, g)))
      end

  fun setDpi (exif, {x, y}) =
    let
      val rx = realToPositiveRational x
      val ry = realToPositiveRational y
      val e1 = set (exif, {ifd = Ifd0, tag = tagXResolution, value = Rationals (Vector.fromList [rx])})
      val e2 = set (e1, {ifd = Ifd0, tag = tagYResolution, value = Rationals (Vector.fromList [ry])})
      val e3 = set (e2, {ifd = Ifd0, tag = tagResolutionUnit, value = Shorts (Vector.fromList [2])})
    in
      e3
    end

  fun lookupAscii (exif, ifd, tag) =
    case lookup (exif, ifd, tag) of
      SOME (Ascii s) => SOME s
    | _ => NONE

  fun dateTimeOriginal exif = lookupAscii (exif, ExifIfd, tagDateTimeOriginal)
  fun make exif = lookupAscii (exif, Ifd0, tagMake)
  fun model exif = lookupAscii (exif, Ifd0, tagModel)
  fun software exif = lookupAscii (exif, Ifd0, tagSoftware)

  (* ---- GPS WGS84 coordinate helpers ---- *)

  type gps_coord = {
    latDeg : real,
    lonDeg : real,
    altMeters : real option
  }

  fun decodeDms (v : (Word32.word * Word32.word) vector) : real option =
    if Vector.length v <> 3 then NONE
    else
      let
        val (dn, dd) = Vector.sub (v, 0)
        val (mn, md) = Vector.sub (v, 1)
        val (sn, sd) = Vector.sub (v, 2)
      in
        if dd = 0w0 orelse md = 0w0 orelse sd = 0w0 then NONE
        else
          let
            val d = Binary.word32ToReal dn / Binary.word32ToReal dd
            val m = Binary.word32ToReal mn / Binary.word32ToReal md
            val s = Binary.word32ToReal sn / Binary.word32ToReal sd
            val total = d + m / 60.0 + s / 3600.0
          in
            if Real.isFinite total then SOME total else NONE
          end
      end

  fun gpsCoord exif =
    let
      val latSignOpt =
        case lookupAscii (exif, GpsIfd, tagGpsLatRef) of
          SOME "N" => SOME 1.0
        | SOME "S" => SOME ~1.0
        | _ => NONE
      val lonSignOpt =
        case lookupAscii (exif, GpsIfd, tagGpsLonRef) of
          SOME "E" => SOME 1.0
        | SOME "W" => SOME ~1.0
        | _ => NONE
      val latMagOpt =
        case lookup (exif, GpsIfd, tagGpsLat) of
          SOME (Rationals v) => decodeDms v
        | _ => NONE
      val lonMagOpt =
        case lookup (exif, GpsIfd, tagGpsLon) of
          SOME (Rationals v) => decodeDms v
        | _ => NONE
    in
      case (latSignOpt, latMagOpt, lonSignOpt, lonMagOpt) of
        (SOME sLat, SOME magLat, SOME sLon, SOME magLon) =>
          let
            val latDeg = if sLat < 0.0 andalso magLat > 0.0 then ~magLat else magLat
            val lonDeg = if sLon < 0.0 andalso magLon > 0.0 then ~magLon else magLon
          in
            if latDeg < ~90.0 orelse latDeg > 90.0
               orelse lonDeg < ~180.0 orelse lonDeg > 180.0 then
              NONE
            else
              let
                val altMeters =
                  case lookup (exif, GpsIfd, tagGpsAlt) of
                    SOME (Rationals av) =>
                      if Vector.length av >= 1 then
                        let val (an, ad) = Vector.sub (av, 0)
                        in
                          if ad = 0w0 then NONE
                          else
                            let val mag = Binary.word32ToReal an / Binary.word32ToReal ad
                            in
                              if not (Real.isFinite mag) then NONE
                              else
                                case lookup (exif, GpsIfd, tagGpsAltRef) of
                                  NONE => SOME mag
                                | SOME (Bytes bv) =>
                                    if Word8Vector.length bv >= 1 then
                                      case Word8Vector.sub (bv, 0) of
                                        0w0 => SOME mag
                                      | 0w1 => SOME (if Real.== (mag, 0.0) then 0.0 else ~mag)
                                      | _ => NONE
                                    else NONE
                                | SOME _ => NONE
                            end
                        end
                      else NONE
                  | _ => NONE
              in
                SOME {latDeg = latDeg, lonDeg = lonDeg, altMeters = altMeters}
              end
          end
      | _ => NONE
    end

  fun realToNonNegRational (v : real) : Word32.word * Word32.word =
    if not (Real.isFinite v) orelse v < 0.0 orelse v > 4294967295.0 then
      fail (InvalidHeader, NONE, "GPS altitude magnitude out of valid rational range")
    else if Real.== (v, 0.0) then (0w0, 0w1)
    else
      let
        val scale =
          if v < 10000.0 then 10000
          else if v <= 40000000.0 then 100
          else 1
        val scaleI = IntInf.fromInt scale
        val numI = Real.toLargeInt IEEEReal.TO_NEAREST (v * Real.fromInt scale)
        val g = gcdLarge (numI, scaleI)
        val rNum = IntInf.quot (numI, g)
        val rDen = IntInf.quot (scaleI, g)
        val maxW32 = IntInf.fromLarge (Word32.toLargeInt (Word32.notb 0w0))
      in
        if rNum > maxW32 then
          let val whole = Real.toLargeInt IEEEReal.TO_NEAREST v
          in
            if whole > maxW32 then
              fail (InvalidHeader, NONE, "GPS altitude exceeds 32-bit rational")
            else (Word32.fromLargeInt whole, 0w1)
          end
        else
          (Word32.fromLargeInt rNum, Word32.fromLargeInt rDen)
      end

  fun degToDmsRationals (absDeg : real) : (Word32.word * Word32.word) vector =
    let
      val deg0 = Real.floor absDeg
      val remMin = Real.max (0.0, (absDeg - Real.fromInt deg0) * 60.0)
      val min0 = Int.min (59, Real.floor remMin)
      val remSec = Real.max (0.0, (remMin - Real.fromInt min0) * 60.0)
      val secScale = 100000
      val secScaled0 = Real.round (remSec * Real.fromInt secScale)
      val (min1, secScaled) =
        if secScaled0 >= 60 * secScale then (min0 + 1, 0)
        else (min0, Int.max (0, secScaled0))
      val (deg1, min2) =
        if min1 >= 60 then (deg0 + 1, 0)
        else (deg0, min1)
      val g = gcd (secScaled, secScale)
    in
      Vector.fromList [
        (Word32.fromInt deg1, 0w1),
        (Word32.fromInt min2, 0w1),
        (Word32.fromInt (secScaled div g), Word32.fromInt (secScale div g))
      ]
    end

  fun setGpsCoord (exif, {latDeg, lonDeg, altMeters}) =
    let
      val () =
        if not (Real.isFinite latDeg) orelse latDeg < ~90.0 orelse latDeg > 90.0 then
          fail (InvalidHeader, NONE, "GPS latitude must be finite in [-90.0, 90.0]")
        else ()
      val () =
        if not (Real.isFinite lonDeg) orelse lonDeg < ~180.0 orelse lonDeg > 180.0 then
          fail (InvalidHeader, NONE, "GPS longitude must be finite in [-180.0, 180.0]")
        else ()
      val latRef = if latDeg < 0.0 then "S" else "N"
      val lonRef = if lonDeg < 0.0 then "W" else "E"
      val e1 = set (exif, {ifd = GpsIfd, tag = tagGpsLatRef, value = Ascii latRef})
      val e2 = set (e1, {ifd = GpsIfd, tag = tagGpsLat, value = Rationals (degToDmsRationals (Real.abs latDeg))})
      val e3 = set (e2, {ifd = GpsIfd, tag = tagGpsLonRef, value = Ascii lonRef})
      val e4 = set (e3, {ifd = GpsIfd, tag = tagGpsLon, value = Rationals (degToDmsRationals (Real.abs lonDeg))})
    in
      case altMeters of
        NONE =>
          remove (remove (e4, GpsIfd, tagGpsAltRef), GpsIfd, tagGpsAlt)
      | SOME alt =>
          let
            val () =
              if not (Real.isFinite alt) then
                fail (InvalidHeader, NONE, "GPS altitude must be finite")
              else ()
            val altRefByte = if alt < 0.0 then 0w1 else 0w0
            val altRat = realToNonNegRational (Real.abs alt)
            val e5 = set (e4, {ifd = GpsIfd, tag = tagGpsAltRef, value = Bytes (Word8Vector.fromList [altRefByte])})
          in
            set (e5, {ifd = GpsIfd, tag = tagGpsAlt, value = Rationals (Vector.fromList [altRat])})
          end
    end
end
