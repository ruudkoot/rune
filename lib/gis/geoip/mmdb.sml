(* MaxMind DB (MMDB) v2.0 binary search tree reader and pointer-deduplicating
   writer over lib/net/addr (docs/plans/lib/gis.md, M15).

   Implements: MMDB *)
structure Mmdb :> MMDB =
struct
  datatype value =
      Utf8String of string
    | Double of real
    | Bytes of Word8Vector.vector
    | Uint16 of int
    | Uint32 of Word32.word
    | Map of (string * value) list
    | Int32 of Int32.int
    | Uint64 of Word64.word
    | Uint128 of IntInf.int
    | Array of value list
    | DataCacheContainer
    | EndMarker
    | Boolean of bool
    | Float of real

  type metadata = {
    nodeCount : int,
    recordSize : int,
    ipVersion : int,
    databaseType : string,
    languages : string list,
    binaryFormatMajorVersion : int,
    binaryFormatMinorVersion : int,
    buildEpoch : Word64.word,
    description : (string * string) list
  }

  type metadata_spec = {
    ipVersion : int,
    recordSize : int option,
    databaseType : string,
    languages : string list,
    description : (string * string) list,
    buildEpoch : Word64.word option
  }

  val maxPointerDepth = 32

  (* 14-byte EOF metadata marker: 0xAB 0xCD 0xEF "MaxMind.com" *)
  val metadataMarker =
    Word8Vector.fromList
      [0wxAB, 0wxCD, 0wxEF,
       0wx4D, 0wx61, 0wx78, 0wx4D, 0wx69, 0wx6E, 0wx64, 0wx2E, 0wx63, 0wx6F, 0wx6D]

  val markerLen = 14
  val separatorBytes = 16
  val maxMetadataScanBytes = 131072 (* 128 KiB per MMDB v2.0 spec *)

  datatype t = Db of {
    bytes : Word8Vector.vector,
    meta : metadata,
    dataStart : int,
    dataEnd : int,
    limits : GisLimits.limits
  }

  (* ---- Structural helpers ---- *)

  fun bytesEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun loop i =
        if i >= n then true
        else if Word8Vector.sub (a, i) = Word8Vector.sub (b, i) then loop (i + 1)
        else false
    in
      n = Word8Vector.length b andalso loop 0
    end

  fun realBitsEqual (x : real, y : real) : bool =
    if Real.isNan x andalso Real.isNan y then true
    else Real.== (x, y)

  fun equalValue (a : value, b : value) : bool =
    case (a, b) of
      (Utf8String s1, Utf8String s2) => s1 = s2
    | (Double d1, Double d2) => realBitsEqual (d1, d2)
    | (Bytes v1, Bytes v2) => bytesEqual (v1, v2)
    | (Uint16 n1, Uint16 n2) => n1 = n2
    | (Uint32 w1, Uint32 w2) => w1 = w2
    | (Int32 i1, Int32 i2) => i1 = i2
    | (Uint64 w1, Uint64 w2) => w1 = w2
    | (Uint128 i1, Uint128 i2) => i1 = i2
    | (Boolean b1, Boolean b2) => b1 = b2
    | (Float f1, Float f2) => realBitsEqual (f1, f2)
    | (DataCacheContainer, DataCacheContainer) => true
    | (EndMarker, EndMarker) => true
    | (Array xs, Array ys) => equalList (xs, ys)
    | (Map m1, Map m2) => equalMap (m1, m2)
    | _ => false

  and equalList ([], []) = true
    | equalList (x :: xs, y :: ys) = equalValue (x, y) andalso equalList (xs, ys)
    | equalList _ = false

  and equalMap ([], []) = true
    | equalMap ((k1, v1) :: r1, (k2, v2) :: r2) =
        k1 = k2 andalso equalValue (v1, v2) andalso equalMap (r1, r2)
    | equalMap _ = false

  fun mapFind (key : string, Map kvs) : value option =
        (case List.find (fn (k, _) => k = key) kvs of
           SOME (_, v) => SOME v
         | NONE => NONE)
    | mapFind _ = NONE

  (* ---- Data section decoder (bounds & cycle safe) ---- *)

  fun readByte (bytes : Word8Vector.vector, pos : int, limitEnd : int) : int * int =
    if pos < 0 orelse pos >= limitEnd then
      GisError.failDetail (GisError.FormatError, "truncated MMDB data section",
        "offset " ^ Int.toString pos)
    else
      (Word8.toInt (Word8Vector.sub (bytes, pos)), pos + 1)

  fun readSliceVec (bytes : Word8Vector.vector, pos : int, n : int, limitEnd : int,
                    maxBytes : int, what : string) : Word8Vector.vector * int =
    if n < 0 orelse n > maxBytes then
      GisError.failDetail (GisError.LimitExceeded, what ^ " exceeds size limit",
        Int.toString n ^ " > " ^ Int.toString maxBytes)
    else if pos < 0 orelse n > limitEnd - pos then
      GisError.failDetail (GisError.FormatError, "truncated MMDB " ^ what,
        "wanted " ^ Int.toString n ^ ", remaining " ^ Int.toString (Int.max (0, limitEnd - pos)))
    else
      (Word8Vector.tabulate (n, fn i => Word8Vector.sub (bytes, pos + i)), pos + n)

  fun readStringAt (bytes : Word8Vector.vector, pos : int, n : int, limitEnd : int,
                    maxBytes : int) : string * int =
    if n < 0 orelse n > maxBytes then
      GisError.failDetail (GisError.LimitExceeded, "Utf8String exceeds size limit",
        Int.toString n ^ " > " ^ Int.toString maxBytes)
    else if pos < 0 orelse n > limitEnd - pos then
      GisError.failDetail (GisError.FormatError, "truncated MMDB Utf8String",
        "wanted " ^ Int.toString n ^ ", remaining " ^ Int.toString (Int.max (0, limitEnd - pos)))
    else
      (CharVector.tabulate (n, fn i => Char.chr (Word8.toInt (Word8Vector.sub (bytes, pos + i)))),
       pos + n)

  fun readUintBEInf (bytes : Word8Vector.vector, pos : int, n : int, limitEnd : int) : IntInf.int * int =
    if n < 0 orelse pos < 0 orelse n > limitEnd - pos then
      GisError.fail (GisError.FormatError, "truncated MMDB integer payload")
    else
      let
        val base = IntInf.fromInt 256
        fun loop (i, acc) =
          if i >= n then (acc, pos + n)
          else
            let val b = IntInf.fromInt (Word8.toInt (Word8Vector.sub (bytes, pos + i)))
            in loop (i + 1, IntInf.+ (IntInf.* (acc, base), b)) end
      in
        loop (0, IntInf.fromInt 0)
      end

  fun readUintBE32 (bytes : Word8Vector.vector, pos : int, n : int, limitEnd : int) : Word32.word * int =
    if n < 0 orelse n > 4 then
      GisError.failDetail (GisError.FormatError, "invalid 32-bit integer payload size", Int.toString n)
    else if pos < 0 orelse n > limitEnd - pos then
      GisError.fail (GisError.FormatError, "truncated MMDB 32-bit integer")
    else
      let
        fun loop (i, acc) =
          if i >= n then (acc, pos + n)
          else
            let val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (bytes, pos + i)))
            in loop (i + 1, Word32.orb (Word32.<< (acc, 0w8), b)) end
      in
        loop (0, 0w0)
      end

  fun readUintBE64 (bytes : Word8Vector.vector, pos : int, n : int, limitEnd : int) : Word64.word * int =
    if n < 0 orelse n > 8 then
      GisError.failDetail (GisError.FormatError, "invalid 64-bit integer payload size", Int.toString n)
    else if pos < 0 orelse n > limitEnd - pos then
      GisError.fail (GisError.FormatError, "truncated MMDB 64-bit integer")
    else
      let
        fun loop (i, acc) =
          if i >= n then (acc, pos + n)
          else
            let val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (bytes, pos + i)))
            in loop (i + 1, Word64.orb (Word64.<< (acc, 0w8), b)) end
      in
        loop (0, 0w0)
      end

  fun decodeSize (bytes : Word8Vector.vector, sizeBits : int, pos : int, limitEnd : int) : int * int =
    if sizeBits < 29 then (sizeBits, pos)
    else if sizeBits = 29 then
      let val (b0, p1) = readByte (bytes, pos, limitEnd)
      in (29 + b0, p1) end
    else if sizeBits = 30 then
      let
        val (b0, p1) = readByte (bytes, pos, limitEnd)
        val (b1, p2) = readByte (bytes, p1, limitEnd)
      in (285 + b0 * 256 + b1, p2) end
    else (* sizeBits = 31 *)
      let
        val (b0, p1) = readByte (bytes, pos, limitEnd)
        val (b1, p2) = readByte (bytes, p1, limitEnd)
        val (b2, p3) = readByte (bytes, p2, limitEnd)
      in (65821 + b0 * 65536 + b1 * 256 + b2, p3) end

  fun decodePointerOffset (bytes : Word8Vector.vector, sizeBits : int, pos : int,
                           sectionStart : int, sectionEnd : int) : int * int =
    let
      val s = sizeBits div 8
      val v = sizeBits mod 8
      val (offInf, nextPos) =
        case s of
          0 =>
            let val (b0, p1) = readByte (bytes, pos, sectionEnd)
            in (IntInf.fromInt (v * 256 + b0), p1) end
        | 1 =>
            let
              val (b0, p1) = readByte (bytes, pos, sectionEnd)
              val (b1, p2) = readByte (bytes, p1, sectionEnd)
            in (IntInf.fromInt (v * 65536 + b0 * 256 + b1 + 2048), p2) end
        | 2 =>
            let
              val (b0, p1) = readByte (bytes, pos, sectionEnd)
              val (b1, p2) = readByte (bytes, p1, sectionEnd)
              val (b2, p3) = readByte (bytes, p2, sectionEnd)
              val base = IntInf.+ (IntInf.* (IntInf.fromInt v, IntInf.fromInt 16777216),
                                   IntInf.fromInt (b0 * 65536 + b1 * 256 + b2))
            in (IntInf.+ (base, IntInf.fromInt 526336), p3) end
        | _ => (* s = 3: 4 bytes unsigned 32-bit offset *)
            let
              val (w, p1) = readUintBE32 (bytes, pos, 4, sectionEnd)
            in (Word32.toLargeInt w, p1) end
      val sectionLen = IntInf.fromInt (sectionEnd - sectionStart)
    in
      if IntInf.< (offInf, IntInf.fromInt 0) orelse IntInf.>= (offInf, sectionLen) then
        GisError.failDetail (GisError.FormatError, "MMDB pointer offset out of bounds",
          IntInf.toString offInf)
      else
        (sectionStart + IntInf.toInt offInf, nextPos)
    end

  val maxPlatIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun clampToInt (x : IntInf.int) : int =
    if IntInf.<= (x, IntInf.fromInt 0) then 0
    else if IntInf.> (x, maxPlatIntInf) then IntInf.toInt maxPlatIntInf
    else IntInf.toInt x

  fun decodeValueAt (limits : GisLimits.limits, bytes : Word8Vector.vector,
                     sectionStart : int, sectionEnd : int, startPos : int) : value * int =
    let
      val maxItemsCap = Int.min (#maxCoords limits, Int.max (64, #maxParts limits))
      val maxBytesCap = clampToInt (#maxInputBytes limits)
      val itemsSeen = ref 0
      val bytesDecoded = ref 0

      fun bumpItems () =
        let val n = !itemsSeen + 1
        in
          if n > maxItemsCap then
            GisError.failDetail (GisError.LimitExceeded, "MMDB decoded value item count exceeded",
              Int.toString n ^ " > " ^ Int.toString maxItemsCap)
          else
            itemsSeen := n
        end

      fun chargeBytes (n : int, what : string) =
        if n < 0 then
          GisError.failDetail (GisError.FormatError, what ^ " has negative size", Int.toString n)
        else if n > maxBytesCap - !bytesDecoded then
          GisError.failDetail (GisError.LimitExceeded,
            "MMDB decoded payload bytes exceeded limit",
            IntInf.toString (IntInf.+ (IntInf.fromInt (!bytesDecoded), IntInf.fromInt n))
            ^ " > " ^ Int.toString maxBytesCap)
        else
          bytesDecoded := !bytesDecoded + n

      fun dec (ptrDepth : int, nestDepth : int, pos : int) : value * int =
        let
          val _ =
            if ptrDepth > maxPointerDepth then
              GisError.failDetail (GisError.LimitExceeded, "MMDB pointer depth exceeded (cycle detected)",
                Int.toString ptrDepth ^ " > " ^ Int.toString maxPointerDepth)
            else ()
          val _ = GisLimits.checkDepth (limits, nestDepth)
          val _ = bumpItems ()
          val (ctrl, p1) = readByte (bytes, pos, sectionEnd)
          val rawType = ctrl div 32
          val sizeBits = ctrl mod 32
          val (typ, pAfterType) =
            if rawType = 0 then
              let
                val (ext, p2) = readByte (bytes, p1, sectionEnd)
                val fullType = 7 + ext
              in
                if ext = 0 orelse fullType > 15 then
                  GisError.failDetail (GisError.FormatError, "invalid MMDB extended type",
                    Int.toString fullType)
                else
                  (fullType, p2)
              end
            else
              (rawType, p1)
        in
          case typ of
            1 => (* Pointer *)
              let
                val (targetPos, nextPos) =
                  decodePointerOffset (bytes, sizeBits, pAfterType, sectionStart, sectionEnd)
                val (v, _) = dec (ptrDepth + 1, nestDepth, targetPos)
              in
                (v, nextPos)
              end
          | 14 => (* Boolean *)
              (case sizeBits of
                 0 => (Boolean false, pAfterType)
               | 1 => (Boolean true, pAfterType)
               | _ => GisError.failDetail (GisError.FormatError, "invalid MMDB boolean size",
                        Int.toString sizeBits))
          | _ =>
              let
                val (payloadSize, pPayload) = decodeSize (bytes, sizeBits, pAfterType, sectionEnd)
                val rem = sectionEnd - pPayload
              in
                case typ of
                  2 => (* Utf8String *)
                    let
                      val _ = chargeBytes (payloadSize, "Utf8String")
                      val (s, pEnd) = readStringAt (bytes, pPayload, payloadSize, sectionEnd, maxBytesCap)
                    in (Utf8String s, pEnd) end
                | 3 => (* Double *)
                    if payloadSize <> 8 then
                      GisError.failDetail (GisError.FormatError, "MMDB Double requires 8 bytes",
                        Int.toString payloadSize)
                    else if rem < 8 then
                      GisError.fail (GisError.FormatError, "truncated MMDB Double")
                    else
                      (Double (BinaryFloat.getF64BE (bytes, pPayload)), pPayload + 8)
                | 4 => (* Bytes *)
                    let
                      val _ = chargeBytes (payloadSize, "Bytes")
                      val (v, pEnd) = readSliceVec (bytes, pPayload, payloadSize, sectionEnd,
                                                    maxBytesCap, "Bytes")
                    in (Bytes v, pEnd) end
                | 5 => (* Uint16 *)
                    if payloadSize > 2 then
                      GisError.failDetail (GisError.FormatError, "MMDB Uint16 exceeds 2 bytes",
                        Int.toString payloadSize)
                    else
                      let val (w, pEnd) = readUintBE32 (bytes, pPayload, payloadSize, sectionEnd)
                      in (Uint16 (Word32.toInt w), pEnd) end
                | 6 => (* Uint32 *)
                    let val (w, pEnd) = readUintBE32 (bytes, pPayload, payloadSize, sectionEnd)
                    in (Uint32 w, pEnd) end
                | 7 => (* Map *)
                    let
                      val _ = GisLimits.checkParts (limits, payloadSize)
                      val _ =
                        if payloadSize > rem div 2 then
                          GisError.failDetail (GisError.FormatError,
                            "truncated MMDB Map: insufficient bytes for entries",
                            "count=" ^ Int.toString payloadSize ^ ", remaining=" ^ Int.toString rem)
                        else ()
                      fun loopMap (0, curPos, acc) = (Map (List.rev acc), curPos)
                        | loopMap (k, curPos, acc) =
                            let
                              val (kVal, pAfterKey) = dec (ptrDepth, nestDepth + 1, curPos)
                              val keyStr =
                                case kVal of
                                  Utf8String s => s
                                | _ => GisError.fail (GisError.FormatError,
                                         "MMDB Map key must be Utf8String")
                              val (vVal, pAfterVal) = dec (ptrDepth, nestDepth + 1, pAfterKey)
                            in
                              loopMap (k - 1, pAfterVal, (keyStr, vVal) :: acc)
                            end
                    in
                      loopMap (payloadSize, pPayload, [])
                    end
                | 8 => (* Int32 *)
                    let val (w, pEnd) = readUintBE32 (bytes, pPayload, payloadSize, sectionEnd)
                    in (Int32 (Binary.word32ToInt32 w), pEnd) end
                | 9 => (* Uint64 *)
                    let val (w, pEnd) = readUintBE64 (bytes, pPayload, payloadSize, sectionEnd)
                    in (Uint64 w, pEnd) end
                | 10 => (* Uint128 *)
                    if payloadSize > 16 then
                      GisError.failDetail (GisError.FormatError, "MMDB Uint128 exceeds 16 bytes",
                        Int.toString payloadSize)
                    else
                      let val (n, pEnd) = readUintBEInf (bytes, pPayload, payloadSize, sectionEnd)
                      in (Uint128 n, pEnd) end
                | 11 => (* Array *)
                    let
                      val _ = GisLimits.checkParts (limits, payloadSize)
                      val _ =
                        if payloadSize > rem then
                          GisError.failDetail (GisError.FormatError,
                            "truncated MMDB Array: insufficient bytes for elements",
                            "count=" ^ Int.toString payloadSize ^ ", remaining=" ^ Int.toString rem)
                        else ()
                      fun loopArr (0, curPos, acc) = (Array (List.rev acc), curPos)
                        | loopArr (k, curPos, acc) =
                            let val (elem, pNext) = dec (ptrDepth, nestDepth + 1, curPos)
                            in loopArr (k - 1, pNext, elem :: acc) end
                    in
                      loopArr (payloadSize, pPayload, [])
                    end
                | 12 => (* DataCacheContainer *)
                    if payloadSize <> 0 then
                      GisError.failDetail (GisError.FormatError, "unsupported non-empty DataCacheContainer",
                        Int.toString payloadSize)
                    else
                      (DataCacheContainer, pPayload)
                | 13 => (* EndMarker *)
                    if payloadSize <> 0 then
                      GisError.failDetail (GisError.FormatError, "MMDB EndMarker must have zero size",
                        Int.toString payloadSize)
                    else
                      (EndMarker, pPayload)
                | 15 => (* Float *)
                    if payloadSize <> 4 then
                      GisError.failDetail (GisError.FormatError, "MMDB Float requires 4 bytes",
                        Int.toString payloadSize)
                    else if rem < 4 then
                      GisError.fail (GisError.FormatError, "truncated MMDB Float")
                    else
                      (Float (BinaryFloat.getF32BE (bytes, pPayload)), pPayload + 4)
                | _ =>
                    GisError.failDetail (GisError.FormatError, "unknown MMDB data type", Int.toString typ)
              end
        end
    in
      dec (0, 0, startPos)
    end

  (* ---- Metadata parsing ---- *)

  fun findMetadataMarker (bytes : Word8Vector.vector) : int =
    let
      val len = Word8Vector.length bytes
      val minIdx = Int.max (0, len - maxMetadataScanBytes)
      fun matchAt i =
        let
          fun loop j =
            if j >= markerLen then true
            else if Word8Vector.sub (bytes, i + j) = Word8Vector.sub (metadataMarker, j) then loop (j + 1)
            else false
        in loop 0 end
      fun scan i =
        if i < minIdx then
          GisError.fail (GisError.FormatError, "missing or oversized MaxMind.com metadata marker")
        else if matchAt i then i
        else scan (i - 1)
    in
      if len < markerLen then
        GisError.fail (GisError.FormatError, "input too short for MMDB metadata marker")
      else
        scan (len - markerLen)
    end

  fun valueToNonNegInt (what : string, v : value) : int =
    let
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
    in
      case v of
        Uint16 n => n
      | Uint32 w =>
          let val i = Word32.toLargeInt w
          in
            if IntInf.> (i, maxIntInf) then
              GisError.failDetail (GisError.LimitExceeded, what ^ " exceeds integer range", Word32.toString w)
            else IntInf.toInt i
          end
      | Uint64 w =>
          let val i = Word64.toLargeInt w
          in
            if IntInf.> (i, maxIntInf) then
              GisError.failDetail (GisError.LimitExceeded, what ^ " exceeds integer range", Word64.toString w)
            else IntInf.toInt i
          end
      | _ => GisError.failDetail (GisError.FormatError, "expected unsigned integer for " ^ what, "")
    end

  fun valueToWord64 (what : string, v : value) : Word64.word =
    case v of
      Uint16 n => Word64.fromInt n
    | Uint32 w => Word64.fromLarge (Word32.toLarge w)
    | Uint64 w => w
    | Uint128 n =>
        if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, Word64.toLargeInt (0wxFFFFFFFFFFFFFFFF : Word64.word)) then
          GisError.fail (GisError.FormatError, what ^ " exceeds 64-bit unsigned range")
        else Word64.fromLargeInt n
    | _ => GisError.fail (GisError.FormatError, "expected unsigned integer for " ^ what)

  fun parseMetadata (limits : GisLimits.limits, bytes : Word8Vector.vector,
                     metaStart : int, metaEnd : int) : metadata =
    let
      val (metaVal, _) = decodeValueAt (limits, bytes, metaStart, metaEnd, metaStart)
      val kvs =
        case metaVal of
          Map entries => entries
        | _ => GisError.fail (GisError.FormatError, "MMDB metadata must be a Map")
      fun req field =
        case List.find (fn (k, _) => k = field) kvs of
          SOME (_, v) => v
        | NONE => GisError.failDetail (GisError.FormatError, "missing required MMDB metadata field", field)
      fun opt field =
        case List.find (fn (k, _) => k = field) kvs of
          SOME (_, v) => SOME v
        | NONE => NONE
      val nodeCount = valueToNonNegInt ("node_count", req "node_count")
      val recordSize = valueToNonNegInt ("record_size", req "record_size")
      val ipVersion = valueToNonNegInt ("ip_version", req "ip_version")
      val majorVer = valueToNonNegInt ("binary_format_major_version", req "binary_format_major_version")
      val minorVer =
        case opt "binary_format_minor_version" of
          SOME v => valueToNonNegInt ("binary_format_minor_version", v)
        | NONE => 0
      val dbType =
        case opt "database_type" of
          SOME (Utf8String s) => s
        | SOME _ => GisError.fail (GisError.FormatError, "database_type must be Utf8String")
        | NONE => ""
      val langs =
        case opt "languages" of
          SOME (Array vs) =>
            List.map (fn Utf8String s => s
                       | _ => GisError.fail (GisError.FormatError, "languages element must be Utf8String")) vs
        | SOME _ => GisError.fail (GisError.FormatError, "languages must be Array")
        | NONE => []
      val epoch =
        case opt "build_epoch" of
          SOME v => valueToWord64 ("build_epoch", v)
        | NONE => 0w0
      val desc =
        case opt "description" of
          SOME (Map ds) =>
            List.map (fn (k, Utf8String s) => (k, s)
                       | _ => GisError.fail (GisError.FormatError, "description value must be Utf8String")) ds
        | SOME _ => GisError.fail (GisError.FormatError, "description must be Map")
        | NONE => []
      val _ =
        if nodeCount <= 0 then
          GisError.failDetail (GisError.FormatError, "invalid MMDB node_count", Int.toString nodeCount)
        else ()
      val _ =
        if recordSize <> 24 andalso recordSize <> 28 andalso recordSize <> 32 then
          GisError.failDetail (GisError.FormatError, "unsupported MMDB record_size", Int.toString recordSize)
        else ()
      val _ =
        if IntInf.>= (IntInf.fromInt nodeCount, IntInf.pow (IntInf.fromInt 2, recordSize)) then
          GisError.failDetail (GisError.FormatError,
            "MMDB node_count exceeds record_size capacity",
            Int.toString nodeCount ^ " >= 2^" ^ Int.toString recordSize)
        else ()
      val _ =
        if ipVersion <> 4 andalso ipVersion <> 6 then
          GisError.failDetail (GisError.FormatError, "unsupported MMDB ip_version", Int.toString ipVersion)
        else ()
      val _ =
        if majorVer <> 2 then
          GisError.failDetail (GisError.FormatError, "unsupported MMDB major version", Int.toString majorVer)
        else ()
    in
      {nodeCount = nodeCount,
       recordSize = recordSize,
       ipVersion = ipVersion,
       databaseType = dbType,
       languages = langs,
       binaryFormatMajorVersion = majorVer,
       binaryFormatMinorVersion = minorVer,
       buildEpoch = epoch,
       description = desc}
    end

  fun fromBytesWith (limits : GisLimits.limits) (bytes : Word8Vector.vector) : t =
    let
      val _ = GisLimits.validate limits
      val len = Word8Vector.length bytes
      val _ = GisLimits.checkInputBytes (limits, IntInf.fromInt len)
      val markerPos = findMetadataMarker bytes
      val metaStart = markerPos + markerLen
      val meta = parseMetadata (limits, bytes, metaStart, len)
      val nodeByteSize = (#recordSize meta * 2) div 8
      val treeSizeInf = IntInf.* (IntInf.fromInt (#nodeCount meta), IntInf.fromInt nodeByteSize)
      val dataStartInf = IntInf.+ (treeSizeInf, IntInf.fromInt separatorBytes)
      val _ =
        if IntInf.> (dataStartInf, IntInf.fromInt markerPos) then
          GisError.failDetail (GisError.FormatError,
            "MMDB search tree + separator exceeds file bounds",
            "needed=" ^ IntInf.toString dataStartInf ^ ", marker=" ^ Int.toString markerPos)
        else ()
      val treeSize = IntInf.toInt treeSizeInf
      fun checkSep i =
        if i >= separatorBytes then ()
        else if Word8Vector.sub (bytes, treeSize + i) <> 0wx00 then
          GisError.failDetail (GisError.FormatError,
            "non-zero byte in 16-byte MMDB data section separator",
            "offset " ^ Int.toString (treeSize + i))
        else checkSep (i + 1)
      val _ = checkSep 0
      val dataStart = IntInf.toInt dataStartInf
    in
      Db {bytes = bytes, meta = meta, dataStart = dataStart, dataEnd = markerPos, limits = limits}
    end

  fun fromBytes bytes = fromBytesWith GisLimits.defaults bytes

  fun fromFileWith (limits : GisLimits.limits) (path : string) : t =
    let
      val _ = GisLimits.validate limits
      val bytes =
        FileIo.readBytesBounded (#maxInputBytes limits, path)
        handle FileIo.FileTooLarge {limit, ...} =>
          GisError.failDetail (GisError.LimitExceeded, "MMDB file exceeds maxInputBytes",
            IntInf.toString limit)
    in
      fromBytesWith limits bytes
    end

  fun fromFile path = fromFileWith GisLimits.defaults path

  fun metadata (Db {meta, ...}) = meta

  (* ---- Search tree lookup ---- *)

  fun readNodeRecord (bytes : Word8Vector.vector, recordSize : int, nodeIdx : int, bit : int) : Word32.word =
    case recordSize of
      24 =>
        let val off = nodeIdx * 6 + (if bit = 0 then 0 else 3)
        in Word32.fromInt (Binary.getU24BE (bytes, off)) end
    | 28 =>
        let
          val off = nodeIdx * 7
          val mid = Binary.getU8 (bytes, off + 3)
        in
          if bit = 0 then
            let
              val lo = Binary.getU24BE (bytes, off)
              val hi = Word32.<< (Word32.fromInt (mid div 16), 0w24)
            in Word32.orb (hi, Word32.fromInt lo) end
          else
            let
              val lo = Binary.getU24BE (bytes, off + 4)
              val hi = Word32.<< (Word32.fromInt (mid mod 16), 0w24)
            in Word32.orb (hi, Word32.fromInt lo) end
        end
    | _ => (* 32 *)
        let val off = nodeIdx * 8 + (if bit = 0 then 0 else 4)
        in Binary.getU32BE (bytes, off) end

  fun bitAt4 (w : Word32.word, i : int) : int =
    if Word32.andb (Word32.>> (w, Word.fromInt (31 - i)), 0w1) = 0w1 then 1 else 0

  fun bitAt6 ((w0, w1, w2, w3) : Word32.word * Word32.word * Word32.word * Word32.word, i : int) : int =
    let
      val w = case i div 32 of 0 => w0 | 1 => w1 | 2 => w2 | _ => w3
      val shift = 31 - (i mod 32)
    in
      if Word32.andb (Word32.>> (w, Word.fromInt shift), 0w1) = 0w1 then 1 else 0
    end

  fun resolveRecord (Db {bytes, meta, dataStart, dataEnd, limits}, recW : Word32.word) : value =
    let
      val nodeCountW = Word32.fromInt (#nodeCount meta)
      val diffW = Word32.- (recW, nodeCountW)
      val _ =
        if Word32.< (diffW, Word32.fromInt separatorBytes) then
          GisError.failDetail (GisError.FormatError, "MMDB record points into 16-byte separator",
            Word32.toString recW)
        else ()
      val offInf = Word32.toLargeInt (Word32.- (diffW, Word32.fromInt separatorBytes))
      val dataLen = IntInf.fromInt (dataEnd - dataStart)
      val _ =
        if IntInf.>= (offInf, dataLen) then
          GisError.failDetail (GisError.FormatError, "MMDB record offset out of data section bounds",
            IntInf.toString offInf)
        else ()
      val pos = dataStart + IntInf.toInt offInf
      val (v, _) = decodeValueAt (limits, bytes, dataStart, dataEnd, pos)
    in
      v
    end

  fun traverseBits (db as Db {bytes, meta, ...}, bitFn : int -> int, maxBits : int) : (int * Word32.word) option =
    let
      val nodeCount = #nodeCount meta
      val nodeCountW = Word32.fromInt nodeCount
      val recSize = #recordSize meta
      fun step (nodeIdx, depth) =
        if depth >= maxBits then
          GisError.fail (GisError.FormatError, "MMDB search tree cycle or excessive depth")
        else
          let
            val b = bitFn depth
            val recW = readNodeRecord (bytes, recSize, nodeIdx, b)
          in
            if Word32.< (recW, nodeCountW) then
              step (Word32.toInt recW, depth + 1)
            else if recW = nodeCountW then
              NONE
            else
              SOME (depth + 1, recW)
          end
    in
      step (0, 0)
    end

  fun toV4Compatible (w0 : Word32.word, w1 : Word32.word, w2 : Word32.word, w3 : Word32.word) : Word32.word option =
    if w0 = 0w0 andalso w1 = 0w0 andalso w2 = 0w0 then SOME w3
    else NONE

  fun lookupWithDepth (db as Db {meta, ...}, addr : IpAddr.t) : (IpPrefix.t * value) option =
    case (#ipVersion meta, IpAddr.version addr) of
      (4, IpAddr.V4) =>
        let
          val w = valOf (IpAddr.toWord32 addr)
        in
          case traverseBits (db, fn i => bitAt4 (w, i), 32) of
            NONE => NONE
          | SOME (depth, recW) =>
              let val pfx = valOf (IpPrefix.make (addr, depth))
              in SOME (pfx, resolveRecord (db, recW)) end
        end
    | (4, IpAddr.V6) =>
        let
          val unmapped = IpAddr.unmap addr
          val v4Opt =
            case IpAddr.toWord32 unmapped of
              SOME w => SOME (unmapped, w)
            | NONE =>
                (case toV4Compatible (IpAddr.toWords addr) of
                   SOME w => SOME (IpAddr.fromWord32 w, w)
                 | NONE => NONE)
        in
          case v4Opt of
            NONE => NONE
          | SOME (v4Addr, w) =>
              (case traverseBits (db, fn i => bitAt4 (w, i), 32) of
                 NONE => NONE
               | SOME (depth, recW) =>
                   let
                     val net4 = IpPrefix.network (valOf (IpPrefix.make (v4Addr, depth)))
                     val pfx6 =
                       if IpAddr.version (IpAddr.unmap addr) = IpAddr.V4 then
                         valOf (IpPrefix.make (IpAddr.toMapped net4, 96 + depth))
                       else
                         let val wNet = valOf (IpAddr.toWord32 net4)
                         in valOf (IpPrefix.make (IpAddr.v6 (0w0, 0w0, 0w0, wNet), 96 + depth)) end
                   in
                     SOME (pfx6, resolveRecord (db, recW))
                   end)
        end
    | (6, IpAddr.V4) =>
        let
          val w = valOf (IpAddr.toWord32 addr)
          val compatWs = (0w0, 0w0, 0w0, w)
          val mappedWs = (0w0, 0w0, 0wxFFFF, w)
          fun mkPfx4 depth =
            let val len4 = if depth <= 96 then 0 else depth - 96
            in valOf (IpPrefix.make (addr, len4)) end
        in
          case traverseBits (db, fn i => bitAt6 (compatWs, i), 128) of
            SOME (depth1, recW1) =>
              if depth1 >= 96 then SOME (mkPfx4 depth1, resolveRecord (db, recW1))
              else
                (case traverseBits (db, fn i => bitAt6 (mappedWs, i), 128) of
                   SOME (depth2, recW2) =>
                     if depth2 >= 96 then SOME (mkPfx4 depth2, resolveRecord (db, recW2))
                     else SOME (mkPfx4 depth1, resolveRecord (db, recW1))
                 | NONE => SOME (mkPfx4 depth1, resolveRecord (db, recW1)))
          | NONE =>
              (case traverseBits (db, fn i => bitAt6 (mappedWs, i), 128) of
                 SOME (depth2, recW2) =>
                   if depth2 >= 96 then SOME (mkPfx4 depth2, resolveRecord (db, recW2))
                   else NONE
               | NONE => NONE)
        end
    | (6, IpAddr.V6) =>
        let
          val ws as (w0, w1, w2, w3) = IpAddr.toWords addr
          val isMapped = (w0 = 0w0 andalso w1 = 0w0 andalso w2 = 0wxFFFF)
          fun mkMappedFallbackPfx depth =
            if depth < 96 then valOf (IpPrefix.make (addr, 0))
            else
              let val v4Net = IpPrefix.network (valOf (IpPrefix.make (IpAddr.fromWord32 w3, depth - 96)))
              in valOf (IpPrefix.make (IpAddr.toMapped v4Net, depth)) end
          val res1 = traverseBits (db, fn i => bitAt6 (ws, i), 128)
        in
          case res1 of
            SOME (depth1, recW1) =>
              if not isMapped orelse depth1 >= 96 then
                SOME (valOf (IpPrefix.make (addr, depth1)), resolveRecord (db, recW1))
              else
                (case traverseBits (db, fn i => bitAt6 ((0w0, 0w0, 0w0, w3), i), 128) of
                   SOME (depth2, recW2) =>
                     if depth2 >= 96 then SOME (mkMappedFallbackPfx depth2, resolveRecord (db, recW2))
                     else SOME (valOf (IpPrefix.make (addr, depth1)), resolveRecord (db, recW1))
                 | NONE => SOME (valOf (IpPrefix.make (addr, depth1)), resolveRecord (db, recW1)))
          | NONE =>
              if isMapped then
                (case traverseBits (db, fn i => bitAt6 ((0w0, 0w0, 0w0, w3), i), 128) of
                   SOME (depth2, recW2) =>
                     if depth2 >= 96 then SOME (mkMappedFallbackPfx depth2, resolveRecord (db, recW2))
                     else NONE
                 | NONE => NONE)
              else NONE
        end
    | _ => NONE

  fun lookupPrefix (db, addr) = lookupWithDepth (db, addr)

  fun lookup (db, addr) = Option.map #2 (lookupWithDepth (db, addr))

  (* ---- Network traversal & IpTrie conversion ---- *)

  fun setBit4 (w : Word32.word, i : int) : Word32.word =
    Word32.orb (w, Word32.<< (0w1, Word.fromInt (31 - i)))

  fun setBit6 ((w0, w1, w2, w3) : Word32.word * Word32.word * Word32.word * Word32.word, i : int) =
    let
      val mask = Word32.<< (0w1, Word.fromInt (31 - (i mod 32)))
    in
      case i div 32 of
        0 => (Word32.orb (w0, mask), w1, w2, w3)
      | 1 => (w0, Word32.orb (w1, mask), w2, w3)
      | 2 => (w0, w1, Word32.orb (w2, mask), w3)
      | _ => (w0, w1, w2, Word32.orb (w3, mask))
    end

  fun foldNetworks f init (db as Db {bytes, meta, limits, ...}) =
    let
      val nodeCount = #nodeCount meta
      val nodeCountW = Word32.fromInt nodeCount
      val recSize = #recordSize meta
      val ipVer = #ipVersion meta
      val maxDepth = if ipVer = 4 then 32 else 128
      val maxStepsInf =
        IntInf.min (IntInf.fromInt (#maxCoords limits),
          IntInf.+ (IntInf.* (IntInf.fromInt 4, IntInf.fromInt nodeCount), IntInf.fromInt 1024))
      val maxSteps = Int.max (1, clampToInt maxStepsInf)
      val steps = ref 0

      fun checkStep () =
        let val s = !steps + 1
        in
          if s > maxSteps then
            GisError.failDetail (GisError.LimitExceeded,
              "MMDB network traversal exceeded step limit (possible DAG bomb)",
              Int.toString s)
          else steps := s
        end

      fun makePfx4 (w, depth) = valOf (IpPrefix.make (IpAddr.fromWord32 w, depth))

      fun makePfx6 ((w0, w1, w2, w3), depth) =
        if depth >= 96 andalso w0 = 0w0 andalso w1 = 0w0 andalso w2 = 0w0 then
          valOf (IpPrefix.make (IpAddr.fromWord32 w3, depth - 96))
        else
          valOf (IpPrefix.make (IpAddr.v6 (w0, w1, w2, w3), depth))

      fun walk4 (nodeIdx, depth, w, acc) =
        let
          val _ = checkStep ()
          val _ =
            if depth >= maxDepth then
              GisError.fail (GisError.FormatError, "MMDB search tree exceeds depth 32")
            else ()
          fun branch (recW, nextW, a) =
            if Word32.< (recW, nodeCountW) then
              walk4 (Word32.toInt recW, depth + 1, nextW, a)
            else if recW = nodeCountW then a
            else f (makePfx4 (nextW, depth + 1), resolveRecord (db, recW), a)
          val lRec = readNodeRecord (bytes, recSize, nodeIdx, 0)
          val rRec = readNodeRecord (bytes, recSize, nodeIdx, 1)
          val acc1 = branch (lRec, w, acc)
        in
          branch (rRec, setBit4 (w, depth), acc1)
        end

      fun walk6 (nodeIdx, depth, ws, acc) =
        let
          val _ = checkStep ()
          val _ =
            if depth >= maxDepth then
              GisError.fail (GisError.FormatError, "MMDB search tree exceeds depth 128")
            else ()
          fun branch (recW, nextWs, a) =
            if Word32.< (recW, nodeCountW) then
              walk6 (Word32.toInt recW, depth + 1, nextWs, a)
            else if recW = nodeCountW then a
            else f (makePfx6 (nextWs, depth + 1), resolveRecord (db, recW), a)
          val lRec = readNodeRecord (bytes, recSize, nodeIdx, 0)
          val rRec = readNodeRecord (bytes, recSize, nodeIdx, 1)
          val acc1 = branch (lRec, ws, acc)
        in
          branch (rRec, setBit6 (ws, depth), acc1)
        end
    in
      if ipVer = 4 then walk4 (0, 0, 0w0, init)
      else walk6 (0, 0, (0w0, 0w0, 0w0, 0w0), init)
    end

  fun toIpTrie db =
    foldNetworks (fn (pfx, v, trie) => IpTrie.insert (trie, pfx, v)) IpTrie.empty db

  (* ---- Data section encoder with pointer deduplication ---- *)

  fun pointerByteLen (offset : int) : int =
    if offset < 2048 then 2
    else if offset < 526336 then 3
    else if offset < 134744064 then 4
    else 5

  val maxU32Inf : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w32)

  fun pushPointer (buf : ByteBuf.t, offset : int) =
    if offset < 0 orelse IntInf.>= (IntInf.fromInt offset, maxU32Inf) then
      GisError.failDetail (GisError.LimitExceeded, "MMDB pointer offset out of 32-bit range",
        Int.toString offset)
    else if offset < 2048 then
      let
        val v = offset div 256
        val b0 = offset mod 256
      in
        ByteBuf.pushIntByte (buf, 32 + v);
        ByteBuf.pushIntByte (buf, b0)
      end
    else if offset < 526336 then
      let
        val adj = offset - 2048
        val v = adj div 65536
        val b0 = (adj div 256) mod 256
        val b1 = adj mod 256
      in
        ByteBuf.pushIntByte (buf, 40 + v);
        ByteBuf.pushIntByte (buf, b0);
        ByteBuf.pushIntByte (buf, b1)
      end
    else if offset < 134744064 then
      let
        val adj = offset - 526336
        val v = adj div 16777216
        val b0 = (adj div 65536) mod 256
        val b1 = (adj div 256) mod 256
        val b2 = adj mod 256
      in
        ByteBuf.pushIntByte (buf, 48 + v);
        ByteBuf.pushIntByte (buf, b0);
        ByteBuf.pushIntByte (buf, b1);
        ByteBuf.pushIntByte (buf, b2)
      end
    else
      (ByteBuf.pushIntByte (buf, 56);
       ByteBuf.pushU32BE (buf, Word32.fromInt offset))

  fun pushTypeAndSize (buf : ByteBuf.t, typ : int, size : int) =
    let
      val _ =
        if size < 0 orelse size >= 16843037 then
          GisError.failDetail (GisError.LimitExceeded, "MMDB field size out of 24-bit range",
            Int.toString size)
        else ()
      val (ctrlType, extOpt) =
        if typ <= 7 then (typ, NONE)
        else (0, SOME (typ - 7))
      val (sizeBits, extraLen) =
        if size < 29 then (size, 0)
        else if size < 285 then (29, 1)
        else if size < 65821 then (30, 2)
        else (31, 3)
      val _ = ByteBuf.pushIntByte (buf, ctrlType * 32 + sizeBits)
      val _ =
        case extOpt of
          SOME ext => ByteBuf.pushIntByte (buf, ext)
        | NONE => ()
    in
      case extraLen of
        0 => ()
      | 1 => ByteBuf.pushIntByte (buf, size - 29)
      | 2 => ByteBuf.pushU16BE (buf, size - 285)
      | _ => ByteBuf.pushU24BE (buf, size - 65821)
    end

  fun pushMinUint32 (buf : ByteBuf.t, typ : int, w : Word32.word) =
    if w = 0w0 then pushTypeAndSize (buf, typ, 0)
    else
      let
        fun bytesOf (v, acc) =
          if v = 0w0 then acc
          else bytesOf (Word32.>> (v, 0w8), Word8.fromInt (Word32.toInt (Word32.andb (v, 0wxFF))) :: acc)
        val bs = bytesOf (w, [])
      in
        pushTypeAndSize (buf, typ, List.length bs);
        List.app (fn b => ByteBuf.pushByte (buf, b)) bs
      end

  fun pushMinUint64 (buf : ByteBuf.t, typ : int, w : Word64.word) =
    if w = 0w0 then pushTypeAndSize (buf, typ, 0)
    else
      let
        fun bytesOf (v, acc) =
          if v = 0w0 then acc
          else bytesOf (Word64.>> (v, 0w8), Word8.fromInt (Word64.toInt (Word64.andb (v, 0wxFF))) :: acc)
        val bs = bytesOf (w, [])
      in
        pushTypeAndSize (buf, typ, List.length bs);
        List.app (fn b => ByteBuf.pushByte (buf, b)) bs
      end

  fun pushMinUint128 (buf : ByteBuf.t, n : IntInf.int) =
    let
      val max128 = IntInf.pow (IntInf.fromInt 2, 128)
      val _ =
        if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.>= (n, max128) then
          GisError.failDetail (GisError.FormatError, "Uint128 out of [0, 2^128) range", IntInf.toString n)
        else ()
    in
      if n = IntInf.fromInt 0 then pushTypeAndSize (buf, 10, 0)
      else
        let
          val base = IntInf.fromInt 256
          fun bytesOf (v, acc) =
            if v = IntInf.fromInt 0 then acc
            else
              let
                val q = IntInf.div (v, base)
                val r = IntInf.toInt (IntInf.mod (v, base))
              in
                bytesOf (q, Word8.fromInt r :: acc)
              end
          val bs = bytesOf (n, [])
        in
          pushTypeAndSize (buf, 10, List.length bs);
          List.app (fn b => ByteBuf.pushByte (buf, b)) bs
        end
    end

  fun hexOfBytes (v : Word8Vector.vector) : string = Hex.encode v

  fun canonKey (v : value) : string =
    let
      val cb = CharBuf.new 32
      fun emit s = CharBuf.pushString (cb, s)
      fun emitLen s = (emit (Int.toString (String.size s)); emit ":"; emit s)
      fun go node =
        case node of
          Utf8String s => (emit "S"; emitLen s)
        | Double d => (emit "D"; emit (hexOfBytes (BinaryFloat.encodeF64 (Binary.BigEndian, d))))
        | Bytes b => (emit "B"; emit (Int.toString (Word8Vector.length b)); emit ":"; emit (hexOfBytes b))
        | Uint16 n => (emit "u"; emit (Int.toString n))
        | Uint32 w => (emit "U"; emit (Word32.toString w))
        | Int32 i => (emit "i"; emit (Int32.toString i))
        | Uint64 w => (emit "Q"; emit (Word64.toString w))
        | Uint128 n => (emit "X"; emit (IntInf.toString n))
        | Boolean b => emit (if b then "b1" else "b0")
        | Float f => (emit "F"; emit (hexOfBytes (BinaryFloat.encodeF32 (Binary.BigEndian, f))))
        | DataCacheContainer => emit "C"
        | EndMarker => emit "E"
        | Array xs =>
            (emit "A[";
             List.app (fn x => (go x; emit ",")) xs;
             emit "]")
        | Map kvs =>
            (emit "M{";
             List.app (fn (k, x) => (emitLen k; emit "="; go x; emit ";")) kvs;
             emit "}")
    in
      go v;
      CharBuf.toString cb
    end

  fun minInlineEst (v : value) : int =
    case v of
      Boolean _ => 2
    | EndMarker => 2
    | DataCacheContainer => 2
    | Uint16 n => if n = 0 then 1 else if n < 256 then 2 else 3
    | Uint32 w => if w = 0w0 then 1 else 3
    | Int32 i => if i = Int32.fromInt 0 then 2 else 4
    | Uint64 _ => 4
    | Uint128 _ => 4
    | Float _ => 6
    | Double _ => 9
    | Utf8String s => 1 + String.size s
    | Bytes b => 1 + Word8Vector.length b
    | Array xs => 2 + 2 * List.length xs
    | Map kvs => 1 + 4 * List.length kvs

  fun encodeValueDedup (buf : ByteBuf.t, dedup : int StringTable.table option, v : value) : int =
    let
      val keyOpt = Option.map (fn _ => canonKey v) dedup
      fun writeInline () =
        let val startOff = ByteBuf.length buf
        in
          (case v of
             Utf8String s =>
               (pushTypeAndSize (buf, 2, String.size s);
                ByteBuf.pushString (buf, s))
           | Double d =>
               (pushTypeAndSize (buf, 3, 8);
                ByteBuf.pushF64BE (buf, d))
           | Bytes b =>
               (pushTypeAndSize (buf, 4, Word8Vector.length b);
                ByteBuf.pushBytes (buf, b))
           | Uint16 n =>
               if n < 0 orelse n > 65535 then
                 GisError.failDetail (GisError.FormatError, "Uint16 out of [0, 65535] range", Int.toString n)
               else
                 pushMinUint32 (buf, 5, Word32.fromInt n)
           | Uint32 w =>
               pushMinUint32 (buf, 6, w)
           | Map kvs =>
               (pushTypeAndSize (buf, 7, List.length kvs);
                List.app (fn (k, child) =>
                  (ignore (encodeValueDedup (buf, dedup, Utf8String k));
                   ignore (encodeValueDedup (buf, dedup, child)))) kvs)
           | Int32 i =>
               if i = Int32.fromInt 0 then pushTypeAndSize (buf, 8, 0)
               else pushMinUint32 (buf, 8, Binary.int32ToWord32 i)
           | Uint64 w =>
               pushMinUint64 (buf, 9, w)
           | Uint128 n =>
               pushMinUint128 (buf, n)
           | Array xs =>
               (pushTypeAndSize (buf, 11, List.length xs);
                List.app (fn child => ignore (encodeValueDedup (buf, dedup, child))) xs)
           | DataCacheContainer =>
               pushTypeAndSize (buf, 12, 0)
           | EndMarker =>
               pushTypeAndSize (buf, 13, 0)
           | Boolean b =>
               (ByteBuf.pushIntByte (buf, if b then 1 else 0);
                ByteBuf.pushIntByte (buf, 7))
           | Float f =>
               (pushTypeAndSize (buf, 15, 4);
                ByteBuf.pushF32BE (buf, f)));
          let val written = ByteBuf.length buf - startOff
          in
            (case (dedup, keyOpt) of
               (SOME tbl, SOME k) =>
                 if written >= 3 andalso not (StringTable.member (tbl, k)) then
                   StringTable.insert (tbl, k, startOff)
                 else ()
             | _ => ());
            startOff
          end
        end
    in
      case (dedup, keyOpt) of
        (SOME tbl, SOME k) =>
          (case StringTable.find (tbl, k) of
             SOME existingOff =>
               if pointerByteLen existingOff < minInlineEst v then
                 let val pOff = ByteBuf.length buf
                 in pushPointer (buf, existingOff); pOff end
               else
                 writeInline ()
           | NONE => writeInline ())
      | _ => writeInline ()
    end

  fun internTopLevelValue (buf : ByteBuf.t, tbl : int StringTable.table, v : value) : int =
    let
      val k = canonKey v
    in
      case StringTable.find (tbl, k) of
        SOME off => off
      | NONE => encodeValueDedup (buf, SOME tbl, v)
    end

  (* ---- Binary Search Tree Builder ---- *)

  datatype build_trie =
      TEmpty
    | TLeaf of int
    | TBranch of build_trie * build_trie

  fun collapse (TEmpty, TEmpty) = TEmpty
    | collapse (TLeaf a, TLeaf b) = if a = b then TLeaf a else TBranch (TLeaf a, TLeaf b)
    | collapse (l, r) = TBranch (l, r)

  fun insertTrie (t : build_trie, bitAt : int -> int, pfxLen : int, dataOff : int) : build_trie =
    let
      fun go (depth, node) =
        if depth = pfxLen then TLeaf dataOff
        else
          let
            val b = bitAt depth
            val (l, r) =
              case node of
                TEmpty => (TEmpty, TEmpty)
              | TLeaf oldId => (TLeaf oldId, TLeaf oldId)
              | TBranch (l0, r0) => (l0, r0)
          in
            if b = 0 then collapse (go (depth + 1, l), r)
            else collapse (l, go (depth + 1, r))
          end
    in
      go (0, t)
    end

  fun writeNode (buf : ByteBuf.t, recordSize : int, leftW : Word32.word, rightW : Word32.word) =
    case recordSize of
      24 =>
        (ByteBuf.pushU24BE (buf, Word32.toInt leftW);
         ByteBuf.pushU24BE (buf, Word32.toInt rightW))
    | 28 =>
        let
          val b0 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (leftW, 0w16), 0wxFF)))
          val b1 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (leftW, 0w8), 0wxFF)))
          val b2 = Word8.fromInt (Word32.toInt (Word32.andb (leftW, 0wxFF)))
          val hiL = Word32.toInt (Word32.andb (Word32.>> (leftW, 0w24), 0wxF))
          val hiR = Word32.toInt (Word32.andb (Word32.>> (rightW, 0w24), 0wxF))
          val b3 = Word8.fromInt (hiL * 16 + hiR)
          val b4 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (rightW, 0w16), 0wxFF)))
          val b5 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (rightW, 0w8), 0wxFF)))
          val b6 = Word8.fromInt (Word32.toInt (Word32.andb (rightW, 0wxFF)))
        in
          ByteBuf.pushByte (buf, b0);
          ByteBuf.pushByte (buf, b1);
          ByteBuf.pushByte (buf, b2);
          ByteBuf.pushByte (buf, b3);
          ByteBuf.pushByte (buf, b4);
          ByteBuf.pushByte (buf, b5);
          ByteBuf.pushByte (buf, b6)
        end
    | _ =>
        (ByteBuf.pushU32BE (buf, leftW);
         ByteBuf.pushU32BE (buf, rightW))

  fun build (spec : metadata_spec, entries : (IpPrefix.t * value) list) : t =
    let
      val ipVer = #ipVersion spec
      val _ =
        if ipVer <> 4 andalso ipVer <> 6 then
          GisError.failDetail (GisError.FormatError, "MMDB ipVersion must be 4 or 6", Int.toString ipVer)
        else ()
      val _ =
        case #recordSize spec of
          NONE => ()
        | SOME r =>
            if r <> 24 andalso r <> 28 andalso r <> 32 then
              GisError.failDetail (GisError.FormatError, "MMDB recordSize must be 24, 28, or 32", Int.toString r)
            else ()

      val dataBuf = ByteBuf.new 256
      val dedupTbl = StringTable.new 64

      (* Normalize prefixes to target version and sort stably by prefix length ascending *)
      fun normEntry (pfx : IpPrefix.t, v : value) =
        case (ipVer, IpPrefix.version pfx) of
          (4, IpAddr.V4) =>
            let val w = valOf (IpAddr.toWord32 (IpPrefix.network pfx))
            in (IpPrefix.length pfx, fn i => bitAt4 (w, i), v) end
        | (4, IpAddr.V6) =>
            GisError.failDetail (GisError.FormatError,
              "cannot insert IPv6 prefix into ipVersion=4 MMDB", IpPrefix.toString pfx)
        | (6, IpAddr.V4) =>
            let
              val w = valOf (IpAddr.toWord32 (IpPrefix.network pfx))
              val ws = (0w0, 0w0, 0w0, w)
            in (96 + IpPrefix.length pfx, fn i => bitAt6 (ws, i), v) end
        | (6, IpAddr.V6) =>
            let val ws = IpAddr.toWords (IpPrefix.network pfx)
            in (IpPrefix.length pfx, fn i => bitAt6 (ws, i), v) end
        | _ => GisError.fail (GisError.FormatError, "invalid IP version")

      val normalized = List.map normEntry entries
      val sorted = ListSort.sort (fn ((l1, _, _), (l2, _, _)) => Int.compare (l1, l2)) normalized

      val rootTrie =
        List.foldl (fn ((len, bitFn, v), tr) =>
          let val dataOff = internTopLevelValue (dataBuf, dedupTbl, v)
          in insertTrie (tr, bitFn, len, dataOff) end) TEmpty sorted

      (* Materialize nodes with BFS/DFS sequential IDs, root = 0 *)
      val nodePairs : (int * int) DynArray.t = DynArray.new (16, (0, 0))
      (* Encoded temporarily: >= 0 => internal node index, ~1 => empty, <= ~2 => ~(dataOff + 2) *)
      fun assignNodes (TBranch (l, r)) : int =
            let
              val id = DynArray.length nodePairs
              val _ = DynArray.push (nodePairs, (~1, ~1))
              val lCode = assignNodes l
              val rCode = assignNodes r
              val _ = DynArray.update (nodePairs, id, (lCode, rCode))
            in id end
        | assignNodes TEmpty = ~1
        | assignNodes (TLeaf off) = ~(off + 2)

      val _ =
        case rootTrie of
          TEmpty => ignore (DynArray.push (nodePairs, (~1, ~1)))
        | TLeaf off => ignore (DynArray.push (nodePairs, (~(off + 2), ~(off + 2))))
        | TBranch _ => ignore (assignNodes rootTrie)

      val nodeCount = DynArray.length nodePairs
      val dataVec = ByteBuf.toVector dataBuf
      val dataLen = Word8Vector.length dataVec
      val maxRecInf = IntInf.+ (IntInf.+ (IntInf.fromInt nodeCount, IntInf.fromInt separatorBytes),
                                IntInf.fromInt dataLen)
      val recSize =
        case #recordSize spec of
          NONE =>
            if IntInf.< (maxRecInf, IntInf.pow (IntInf.fromInt 2, 24)) then 24
            else if IntInf.< (maxRecInf, IntInf.pow (IntInf.fromInt 2, 28)) then 28
            else if IntInf.< (maxRecInf, IntInf.pow (IntInf.fromInt 2, 32)) then 32
            else
              GisError.failDetail (GisError.LimitExceeded,
                "MMDB records overflow 32-bit maximum recordSize",
                "maxRecord=" ^ IntInf.toString maxRecInf)
        | SOME r =>
            let val cap = IntInf.pow (IntInf.fromInt 2, r)
            in
              if IntInf.>= (maxRecInf, cap) then
                GisError.failDetail (GisError.LimitExceeded,
                  "MMDB records overflow requested recordSize",
                  "maxRecord=" ^ IntInf.toString maxRecInf ^ ", recordSize=" ^ Int.toString r)
              else r
            end

      val nodeCountW = Word32.fromInt nodeCount
      val sepW = Word32.fromInt separatorBytes
      fun codeToWord code =
        if code >= 0 then Word32.fromInt code
        else if code = ~1 then nodeCountW
        else
          let val off = ~code - 2
          in Word32.+ (nodeCountW, Word32.+ (sepW, Word32.fromInt off)) end

      val epoch = Option.getOpt (#buildEpoch spec, 0w0)
      val metaMap =
        Map [("binary_format_major_version", Uint16 2),
             ("binary_format_minor_version", Uint16 0),
             ("build_epoch", Uint64 epoch),
             ("database_type", Utf8String (#databaseType spec)),
             ("description", Map (List.map (fn (k, v) => (k, Utf8String v)) (#description spec))),
             ("ip_version", Uint16 ipVer),
             ("languages", Array (List.map Utf8String (#languages spec))),
             ("node_count", Uint32 nodeCountW),
             ("record_size", Uint16 recSize)]

      val metaBuf = ByteBuf.new 128
      val _ = encodeValueDedup (metaBuf, NONE, metaMap)
      val metaBytes = ByteBuf.toVector metaBuf
      val _ =
        if Word8Vector.length metaBytes + markerLen > maxMetadataScanBytes then
          GisError.failDetail (GisError.LimitExceeded,
            "MMDB metadata section exceeds 128 KiB spec limit",
            Int.toString (Word8Vector.length metaBytes + markerLen))
        else ()

      val nodeByteSize = (recSize * 2) div 8
      val totalCap = nodeCount * nodeByteSize + separatorBytes + dataLen + markerLen + Word8Vector.length metaBytes
      val outBuf = ByteBuf.new totalCap
      val _ =
        DynArray.app (fn (lc, rc) =>
          writeNode (outBuf, recSize, codeToWord lc, codeToWord rc)) nodePairs
      val dataStart = ByteBuf.length outBuf + separatorBytes
      val _ = ByteBuf.pushZeros (outBuf, separatorBytes)
      val _ = ByteBuf.pushBytes (outBuf, dataVec)
      val dataEnd = ByteBuf.length outBuf
      val _ = ByteBuf.pushBytes (outBuf, metadataMarker)
      val _ = ByteBuf.pushBytes (outBuf, metaBytes)
      val outBytes = ByteBuf.toVector outBuf
      val meta : metadata = {
        nodeCount = nodeCount,
        recordSize = recSize,
        ipVersion = ipVer,
        databaseType = #databaseType spec,
        languages = #languages spec,
        binaryFormatMajorVersion = 2,
        binaryFormatMinorVersion = 0,
        buildEpoch = epoch,
        description = #description spec
      }
    in
      Db {bytes = outBytes, meta = meta, dataStart = dataStart, dataEnd = dataEnd, limits = GisLimits.defaults}
    end

  fun fromIpTrie (spec : metadata_spec, trie : value IpTrie.t) : t =
    let
      val entries = IpTrie.foldl (fn (pfx, v, acc) => (pfx, v) :: acc) [] trie
    in
      build (spec, List.rev entries)
    end

  fun toBytes (Db {bytes, ...}) = bytes

  fun writeFile (path : string, db : t) =
    FileIo.writeBytesAtomic (path, toBytes db)
end
