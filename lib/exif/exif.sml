(* Shared TIFF 6.0 / Exif 2.32 IFD metadata reader and writer
   (docs/plans/lib/image.md, M2). *)

(* Implements: EXIF *)
structure Exif :> EXIF =
struct
  datatype byte_order = LittleEndian | BigEndian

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

  type t = {
    order : byte_order,
    entries : entry list
  }

  (* ---- Constants ---- *)

  val maxTotalEntries = 4096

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

  (* ---- Canonical IFD ordering and entry helpers ---- *)

  fun ifdRank Ifd0 = 0
    | ifdRank Ifd1 = 1
    | ifdRank ExifIfd = 2
    | ifdRank GpsIfd = 3
    | ifdRank InteropIfd = 4

  fun compareKey ((ifd1, tag1), (ifd2, tag2)) =
    let
      val r1 = ifdRank ifd1
      val r2 = ifdRank ifd2
    in
      if r1 < r2 then LESS
      else if r1 > r2 then GREATER
      else Int.compare (tag1, tag2)
    end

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

  fun insertSorted (e : entry, []) = [e]
    | insertSorted (e, x :: xs) =
        (case compareKey ((#ifd e, #tag e), (#ifd x, #tag x)) of
           LESS => e :: x :: xs
         | EQUAL => e :: xs
         | GREATER => x :: insertSorted (e, xs))

  fun removeSorted (_, _, []) = []
    | removeSorted (ifd, tag, (x : entry) :: xs) =
        (case compareKey ((ifd, tag), (#ifd x, #tag x)) of
           LESS => x :: xs
         | EQUAL => xs
         | GREATER => x :: removeSorted (ifd, tag, xs))

  fun lookupSorted (_, _, []) = NONE
    | lookupSorted (ifd, tag, (x : entry) :: xs) =
        (case compareKey ((ifd, tag), (#ifd x, #tag x)) of
           LESS => NONE
         | EQUAL => SOME (#value x)
         | GREATER => lookupSorted (ifd, tag, xs))

  (* ---- Endian binary reading and writing ---- *)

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

  fun readU16 (order, v, off) =
    let
      val b0 = Word8.toInt (Word8Vector.sub (v, off))
      val b1 = Word8.toInt (Word8Vector.sub (v, off + 1))
    in
      case order of
        LittleEndian => b0 + b1 * 256
      | BigEndian => b0 * 256 + b1
    end

  fun readI16 (order, v, off) =
    let
      val u = readU16 (order, v, off)
    in
      if u >= 32768 then u - 65536 else u
    end

  fun readU32 (order, v, off) =
    let
      val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off)))
      val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1)))
      val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 2)))
      val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 3)))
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

  fun readI32 (order, v, off) =
    word32ToInt32 (readU32 (order, v, off))

  fun writeU16 (order, arr, off, n) =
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

  fun writeU32 (order, arr, off, w) =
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

  fun decodeValue (order, bytes, fieldType, dataOff, count) =
    case fieldType of
      1 => Bytes (Word8Vector.tabulate (count, fn k => Word8Vector.sub (bytes, dataOff + k)))
    | 2 => Ascii (decodeAscii (bytes, dataOff, count))
    | 3 => Shorts (Vector.tabulate (count, fn k => readU16 (order, bytes, dataOff + 2 * k)))
    | 4 => Longs (Vector.tabulate (count, fn k => readU32 (order, bytes, dataOff + 4 * k)))
    | 5 =>
        Rationals (Vector.tabulate (count, fn k =>
          (readU32 (order, bytes, dataOff + 8 * k),
           readU32 (order, bytes, dataOff + 8 * k + 4))))
    | 6 =>
        SBytes (Vector.tabulate (count, fn k =>
          Word8.toIntX (Word8Vector.sub (bytes, dataOff + k))))
    | 7 => Undefined (Word8Vector.tabulate (count, fn k => Word8Vector.sub (bytes, dataOff + k)))
    | 8 => SShorts (Vector.tabulate (count, fn k => readI16 (order, bytes, dataOff + 2 * k)))
    | 9 => SLongs (Vector.tabulate (count, fn k => readI32 (order, bytes, dataOff + 4 * k)))
    | 10 =>
        SRationals (Vector.tabulate (count, fn k =>
          (readI32 (order, bytes, dataOff + 8 * k),
           readI32 (order, bytes, dataOff + 8 * k + 4))))
    | 13 => Longs (Vector.tabulate (count, fn k => readU32 (order, bytes, dataOff + 4 * k)))
    | _ => fail (InvalidHeader, SOME dataOff, "unexpected TIFF field type")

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
      val lenW = Word32.fromInt len
      val ifd0OffW = readU32 (order, bytes, 4)
      val () =
        if Word32.< (ifd0OffW, 0w8) orelse Word32.>= (ifd0OffW, lenW) then
          fail (InvalidOffset, SOME 4, "IFD0 offset out of range")
        else ()
      val ifd0Off = Word32.toInt ifd0OffW

      val visited = ref ([] : int list)
      val totalEntries = ref 0
      val accEntries = ref ([] : entry list)

      fun isVisited off = List.exists (fn x => x = off) (!visited)

      fun checkIfdOffset (offW, srcOff, label) =
        if Word32.< (offW, 0w8) orelse Word32.>= (offW, lenW) then
          fail (InvalidOffset, SOME srcOff, label ^ " offset out of range")
        else Word32.toInt offW

      (* Validate any trailing IFD2+ chain links for cycles and entry limits without storing entries. *)
      fun validateExtraChain ifdOff =
        let
          val () =
            if isVisited ifdOff then
              fail (CyclicIfd, SOME ifdOff, "cyclic IFD offset detected")
            else visited := ifdOff :: !visited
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
            else visited := ifdOff :: !visited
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
                      val maxCountW = Word32.fromInt (len div elemSize)
                      val () =
                        if Word32.> (valCountW, maxCountW) then
                          fail (TruncatedData, SOME entryOff, "IFD field value length exceeds payload")
                        else ()
                      val valCount = Word32.toInt valCountW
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
                              accEntries := insertSorted ({ifd = kind, tag = tag, value = v}, !accEntries);
                              loop (i + 1, subIfds)
                            end
                      | NONE =>
                          let
                            val v = decodeValue (order, bytes, fieldType, dataOff, valCount)
                          in
                            accEntries := insertSorted ({ifd = kind, tag = tag, value = v}, !accEntries);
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
            | _ =>
                let
                  val nextOff = checkIfdOffset (nextOffW, nextPos, "sub-IFD next")
                in
                  if isVisited nextOff then
                    fail (CyclicIfd, SOME nextPos, "cyclic sub-IFD next offset detected")
                  else ()
                end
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
        val len = Word8Vector.length bytes
        val tiffBytes = Word8Vector.tabulate (len - 6, fn i => Word8Vector.sub (bytes, i + 6))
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
          writeU32 (order, arr, off + 4 * k, int32ToWord32 x)) vec
    | SRationals vec =>
        Vector.appi (fn (k, (num, den)) =>
          (writeU32 (order, arr, off + 8 * k, int32ToWord32 num);
           writeU32 (order, arr, off + 8 * k + 4, int32ToWord32 den))) vec

  fun insertByTag (item as (tag : int, _ : value), []) = [item]
    | insertByTag (item as (tag, _), (x as (t, _)) :: xs) =
        if tag < t then item :: x :: xs
        else if tag = t then item :: xs
        else x :: insertByTag (item, xs)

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
        List.foldl (fn ({ifd, tag, value}, acc) =>
          if ifd = kind andalso not (List.exists (fn s => s = tag) skipTags) then
            (validateTag tag; validateValue value; insertByTag ((tag, value), acc))
          else acc) [] entries

      val ifd0Raw = collect (Ifd0, [tagExifIfd, tagGpsIfd])
      val ifd1Raw = collect (Ifd1, [])
      val exifRaw = collect (ExifIfd, [tagInteropIfd])
      val gpsRaw = collect (GpsIfd, [])
      val interopRaw = collect (InteropIfd, [])

      val hasInterop = not (List.null interopRaw)
      val hasExif = not (List.null exifRaw) orelse hasInterop
      val hasGps = not (List.null gpsRaw)
      val hasIfd1 = not (List.null ifd1Raw)

      val ifd0Count =
        List.length ifd0Raw +
        (if hasExif then 1 else 0) +
        (if hasGps then 1 else 0)
      val exifCount =
        List.length exifRaw + (if hasInterop then 1 else 0)

      val ifd0Off = 8
      val ifd0Size = ifdBlockSize (ifd0Count, ifd0Raw)

      val exifOff = ifd0Off + ifd0Size
      val exifSize = if hasExif then ifdBlockSize (exifCount, exifRaw) else 0

      val interopOff = exifOff + exifSize
      val interopSize =
        if hasInterop then ifdBlockSize (List.length interopRaw, interopRaw) else 0

      val gpsOff = interopOff + interopSize
      val gpsSize =
        if hasGps then ifdBlockSize (List.length gpsRaw, gpsRaw) else 0

      val ifd1Off = gpsOff + gpsSize
      val ifd1Size =
        if hasIfd1 then ifdBlockSize (List.length ifd1Raw, ifd1Raw) else 0

      val totalSize = ifd1Off + ifd1Size
      val () =
        if totalSize div 65536 >= 65536 then
          fail (LimitExceeded, NONE, "serialized TIFF payload exceeds 32-bit offset limit")
        else ()

      val ifd0Items =
        let
          val items1 =
            if hasExif then
              insertByTag ((tagExifIfd, Longs (Vector.fromList [Word32.fromInt exifOff])), ifd0Raw)
            else ifd0Raw
          val items2 =
            if hasGps then
              insertByTag ((tagGpsIfd, Longs (Vector.fromList [Word32.fromInt gpsOff])), items1)
            else items1
        in
          items2
        end

      val exifItems =
        if hasInterop then
          insertByTag ((tagInteropIfd, Longs (Vector.fromList [Word32.fromInt interopOff])), exifRaw)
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

  val empty : t = {order = LittleEndian, entries = []}

  fun byteOrder ({order, ...} : t) = order

  fun entries ({entries, ...} : t) = entries

  fun lookup ({entries, ...} : t, ifd, tag) =
    lookupSorted (ifd, tag, entries)

  fun set ({order, entries} : t, e as {ifd = _, tag, value}) =
    (validateTag tag;
     validateValue value;
     {order = order, entries = insertSorted (e, entries)})

  fun remove ({order, entries} : t, ifd, tag) =
    {order = order, entries = removeSorted (ifd, tag, entries)}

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
            else SOME (word32ToReal num / word32ToReal den)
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

  fun realToPositiveRational v =
    if not (Real.isFinite v) orelse v <= 0.0 orelse v > 2000000000.0 then
      fail (InvalidHeader, NONE, "DPI values must be finite positive numbers")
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
end
