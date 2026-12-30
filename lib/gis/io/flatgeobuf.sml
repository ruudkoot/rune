(* FlatGeobuf (.fgb) v3 streaming reader, writer, and O(log n + k) packed
   Hilbert R-tree spatial index query codec (docs/plans/lib/gis.md, M11).

   Implements: FLAT_GEOBUF *)
structure FlatGeobuf :> FLAT_GEOBUF =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom

  datatype geometry_type =
      Unknown
    | Point
    | LineString
    | Polygon
    | MultiPoint
    | MultiLineString
    | MultiPolygon
    | GeometryCollection
    | CircularString
    | CompoundCurve
    | CurvePolygon
    | MultiCurve
    | MultiSurface
    | Curve
    | Surface
    | PolyhedralSurface
    | TIN
    | Triangle

  datatype column_type =
      Byte
    | UByte
    | Bool
    | Short
    | UShort
    | Int
    | UInt
    | Long
    | ULong
    | Float
    | Double
    | String
    | Json
    | DateTime
    | Binary

  datatype prop_value =
      PropNull
    | PropByte of int
    | PropUByte of int
    | PropBool of bool
    | PropShort of int
    | PropUShort of int
    | PropInt of Int32.int
    | PropUInt of Word32.word
    | PropLong of IntInf.int
    | PropULong of IntInf.int
    | PropFloat of real
    | PropDouble of real
    | PropString of string
    | PropJson of string
    | PropDateTime of string
    | PropBinary of Word8Vector.vector

  type column = {
    name : string,
    colType : column_type,
    title : string option,
    description : string option,
    width : int,
    precision : int,
    scale : int,
    nullable : bool,
    unique : bool,
    primaryKey : bool,
    metadata : string option
  }

  type crs_info = {
    org : string option,
    code : int,
    name : string option,
    description : string option,
    wkt : string option,
    codeString : string option
  }

  type header = {
    name : string option,
    envelope : G.bbox option,
    geometryType : geometry_type,
    hasZ : bool,
    hasM : bool,
    hasT : bool,
    hasTm : bool,
    columns : column vector,
    featuresCount : IntInf.int,
    indexNodeSize : int,
    crs : crs_info option,
    title : string option,
    description : string option,
    metadata : string option
  }

  type feature = {
    geometry : G.t option,
    properties : (string * prop_value) list
  }

  type read_options = {
    limits : L.limits
  }

  type write_options = {
    name : string option,
    geometryType : geometry_type option,
    indexNodeSize : int,
    crs : Crs.t option,
    title : string option,
    description : string option,
    metadata : string option,
    columns : column vector option
  }

  val defaultReadOptions : read_options = {
    limits = L.defaults
  }

  val defaultWriteOptions : write_options = {
    name = NONE,
    geometryType = NONE,
    indexNodeSize = 16,
    crs = NONE,
    title = NONE,
    description = NONE,
    metadata = NONE,
    columns = NONE
  }

  fun makeColumn (name, colType) : column = {
    name = name,
    colType = colType,
    title = NONE,
    description = NONE,
    width = ~1,
    precision = ~1,
    scale = ~1,
    nullable = true,
    unique = false,
    primaryKey = false,
    metadata = NONE
  }

  fun propValueEqual (a : prop_value, b : prop_value) : bool =
    case (a, b) of
      (PropNull, PropNull) => true
    | (PropByte x, PropByte y) => x = y
    | (PropUByte x, PropUByte y) => x = y
    | (PropBool x, PropBool y) => x = y
    | (PropShort x, PropShort y) => x = y
    | (PropUShort x, PropUShort y) => x = y
    | (PropInt x, PropInt y) => x = y
    | (PropUInt x, PropUInt y) => x = y
    | (PropLong x, PropLong y) => x = y
    | (PropULong x, PropULong y) => x = y
    | (PropFloat x, PropFloat y) => Real.== (x, y)
    | (PropDouble x, PropDouble y) => Real.== (x, y)
    | (PropString x, PropString y) => x = y
    | (PropJson x, PropJson y) => x = y
    | (PropDateTime x, PropDateTime y) => x = y
    | (PropBinary x, PropBinary y) => x = y
    | _ => false

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failLim msg = E.fail (E.LimitExceeded, msg)
  fun failGeom msg = E.fail (E.InvalidGeometry, msg)

  val magicBytes = Word8Vector.fromList
    [0wx66, 0wx67, 0wx62, 0wx03, 0wx66, 0wx67, 0wx62, 0wx00]

  fun checkMagic (v : Word8Vector.vector) =
    if Word8Vector.length v < 8 then failFmt "truncated FlatGeobuf magic header"
    else if Word8Vector.sub (v, 0) <> 0wx66 orelse
            Word8Vector.sub (v, 1) <> 0wx67 orelse
            Word8Vector.sub (v, 2) <> 0wx62 orelse
            Word8Vector.sub (v, 3) <> 0wx03 orelse
            Word8Vector.sub (v, 4) <> 0wx66 orelse
            Word8Vector.sub (v, 5) <> 0wx67 orelse
            Word8Vector.sub (v, 6) <> 0wx62
    then failFmt "invalid FlatGeobuf v3 magic bytes"
    else ()

  fun geomTypeToCode gt =
    case gt of
      Unknown => 0 | Point => 1 | LineString => 2 | Polygon => 3
    | MultiPoint => 4 | MultiLineString => 5 | MultiPolygon => 6 | GeometryCollection => 7
    | CircularString => 8 | CompoundCurve => 9 | CurvePolygon => 10
    | MultiCurve => 11 | MultiSurface => 12 | Curve => 13 | Surface => 14
    | PolyhedralSurface => 15 | TIN => 16 | Triangle => 17

  fun geomTypeFromCode 0 = Unknown
    | geomTypeFromCode 1 = Point
    | geomTypeFromCode 2 = LineString
    | geomTypeFromCode 3 = Polygon
    | geomTypeFromCode 4 = MultiPoint
    | geomTypeFromCode 5 = MultiLineString
    | geomTypeFromCode 6 = MultiPolygon
    | geomTypeFromCode 7 = GeometryCollection
    | geomTypeFromCode 8 = CircularString
    | geomTypeFromCode 9 = CompoundCurve
    | geomTypeFromCode 10 = CurvePolygon
    | geomTypeFromCode 11 = MultiCurve
    | geomTypeFromCode 12 = MultiSurface
    | geomTypeFromCode 13 = Curve
    | geomTypeFromCode 14 = Surface
    | geomTypeFromCode 15 = PolyhedralSurface
    | geomTypeFromCode 16 = TIN
    | geomTypeFromCode 17 = Triangle
    | geomTypeFromCode c = failFmt ("unknown FlatGeobuf GeometryType: " ^ Int.toString c)

  fun colTypeToCode ct =
    case ct of
      Byte => 0 | UByte => 1 | Bool => 2 | Short => 3 | UShort => 4
    | Int => 5 | UInt => 6 | Long => 7 | ULong => 8 | Float => 9
    | Double => 10 | String => 11 | Json => 12 | DateTime => 13 | Binary => 14

  fun colTypeFromCode 0 = Byte
    | colTypeFromCode 1 = UByte
    | colTypeFromCode 2 = Bool
    | colTypeFromCode 3 = Short
    | colTypeFromCode 4 = UShort
    | colTypeFromCode 5 = Int
    | colTypeFromCode 6 = UInt
    | colTypeFromCode 7 = Long
    | colTypeFromCode 8 = ULong
    | colTypeFromCode 9 = Float
    | colTypeFromCode 10 = Double
    | colTypeFromCode 11 = String
    | colTypeFromCode 12 = Json
    | colTypeFromCode 13 = DateTime
    | colTypeFromCode 14 = Binary
    | colTypeFromCode c = failFmt ("unknown FlatGeobuf ColumnType: " ^ Int.toString c)

  (* ---- FlatBuffers Reader Helpers ---- *)

  type fb_table = {
    buf : Word8Vector.vector,
    len : int,
    tablePos : int,
    vtablePos : int,
    vtableSize : int,
    tableSize : int
  }

  val maxPlatIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun clampBytesInt (x : IntInf.int) : int =
    if IntInf.<= (x, IntInf.fromInt 0) then 0
    else if IntInf.> (x, maxPlatIntInf) then IntInf.toInt maxPlatIntInf
    else IntInf.toInt x

  fun openFbTable (buf : Word8Vector.vector, tablePos : int) : fb_table =
    let
      val len = Word8Vector.length buf
      val _ =
        if tablePos < 0 orelse tablePos > len - 4 then
          failFmt "FlatBuffers table offset out of bounds"
        else ()
      val soffInf = Int32.toLarge (Binary.getI32LE (buf, tablePos))
      val vtablePosInf = IntInf.fromInt tablePos - soffInf
      val _ =
        if vtablePosInf < IntInf.fromInt 0 orelse vtablePosInf > IntInf.fromInt (len - 4) then
          failFmt "FlatBuffers vtable offset out of bounds"
        else ()
      val vtablePos = IntInf.toInt vtablePosInf
      val vtableSize = Binary.getU16LE (buf, vtablePos)
      val tableSize = Binary.getU16LE (buf, vtablePos + 2)
      val _ =
        if vtableSize < 4 orelse vtableSize mod 2 <> 0 orelse vtableSize > len - vtablePos then
          failFmt "FlatBuffers invalid vtable size"
        else if tableSize < 4 orelse tableSize > len - tablePos then
          failFmt "FlatBuffers invalid table size"
        else ()
    in
      {buf = buf, len = len, tablePos = tablePos, vtablePos = vtablePos,
       vtableSize = vtableSize, tableSize = tableSize}
    end

  fun openFbRoot (buf : Word8Vector.vector) : fb_table =
    let
      val len = Word8Vector.length buf
      val _ = if len < 8 then failFmt "truncated FlatBuffers payload" else ()
      val rootOff =
        case Binary.u32ToInt (Binary.getU32LE (buf, 0)) of
          SOME n => n
        | NONE => failFmt "FlatBuffers root offset overflow"
    in
      openFbTable (buf, rootOff)
    end

  fun fbFieldOffsetSized (t : fb_table, slot : int, width : int) : int option =
    let
      val vOff = 4 + 2 * slot
    in
      if vOff + 2 > #vtableSize t then NONE
      else
        let val fOff = Binary.getU16LE (#buf t, #vtablePos t + vOff) in
          if fOff = 0 then NONE
          else if fOff + width > #tableSize t then failFmt "FlatBuffers field extends past table end"
          else SOME (#tablePos t + fOff)
        end
    end

  fun fbU8 (t : fb_table, slot : int, def : int) : int =
    case fbFieldOffsetSized (t, slot, 1) of
      NONE => def
    | SOME p => Binary.getU8 (#buf t, p)

  fun fbBool (t : fb_table, slot : int, def : bool) : bool =
    fbU8 (t, slot, if def then 1 else 0) <> 0

  fun fbU16 (t : fb_table, slot : int, def : int) : int =
    case fbFieldOffsetSized (t, slot, 2) of
      NONE => def
    | SOME p => Binary.getU16LE (#buf t, p)

  fun fbI32 (t : fb_table, slot : int, def : int) : int =
    case fbFieldOffsetSized (t, slot, 4) of
      NONE => def
    | SOME p =>
        (Int32.toInt (Binary.getI32LE (#buf t, p))
         handle Overflow => failFmt "FlatBuffers int32 overflow")

  fun fbU64 (t : fb_table, slot : int, def : IntInf.int) : IntInf.int =
    case fbFieldOffsetSized (t, slot, 8) of
      NONE => def
    | SOME p => Binary.getU64LE (#buf t, p)

  fun fbTarget (t : fb_table, p : int) : int =
    if p < 0 orelse p > #len t - 4 then failFmt "FlatBuffers offset out of bounds"
    else
      let
        val relInf = Word32.toLargeInt (Binary.getU32LE (#buf t, p))
        val targetInf = IntInf.fromInt p + relInf
      in
        if relInf <= IntInf.fromInt 0 orelse targetInf > IntInf.fromInt (#len t) then
          failFmt "FlatBuffers invalid relative offset"
        else IntInf.toInt targetInf
      end

  fun fbString (lim : L.limits, t : fb_table, slot : int) : string option =
    case fbFieldOffsetSized (t, slot, 4) of
      NONE => NONE
    | SOME p =>
        let
          val target = fbTarget (t, p)
          val _ = if target > #len t - 4 then failFmt "FlatBuffers string header truncated" else ()
          val slen =
            case Binary.u32ToInt (Binary.getU32LE (#buf t, target)) of
              SOME n => n
            | NONE => failLim "FlatBuffers string length overflow"
          val _ =
            if IntInf.fromInt slen > #maxInputBytes lim then failLim "FlatGeobuf string exceeds maxInputBytes"
            else if slen > #len t - (target + 4) then failFmt "FlatBuffers string payload truncated"
            else ()
        in
          SOME (Byte.unpackStringVec (Word8VectorSlice.slice (#buf t, target + 4, SOME slen)))
        end

  fun fbTableOpt (t : fb_table, slot : int) : fb_table option =
    case fbFieldOffsetSized (t, slot, 4) of
      NONE => NONE
    | SOME p => SOME (openFbTable (#buf t, fbTarget (t, p)))

  fun fbVectorHeader (lim : L.limits, t : fb_table, slot : int, elemSize : int, maxCount : int) :
      (int * int) option =
    case fbFieldOffsetSized (t, slot, 4) of
      NONE => NONE
    | SOME p =>
        let
          val target = fbTarget (t, p)
          val _ = if target > #len t - 4 then failFmt "FlatBuffers vector header truncated" else ()
          val cnt =
            case Binary.u32ToInt (Binary.getU32LE (#buf t, target)) of
              SOME n => n
            | NONE => failLim "FlatBuffers vector count overflow"
          val _ =
            if cnt < 0 orelse cnt > maxCount then
              failLim "FlatBuffers vector count exceeds limit"
            else if IntInf.fromInt (target + 4) + IntInf.fromInt cnt * IntInf.fromInt elemSize > IntInf.fromInt (#len t) then
              failFmt "FlatBuffers vector payload truncated"
            else ()
        in
          SOME (target + 4, cnt)
        end

  fun fbVectorDoubles (lim : L.limits, t : fb_table, slot : int, maxCount : int) : real vector option =
    case fbVectorHeader (lim, t, slot, 8, maxCount) of
      NONE => NONE
    | SOME (base, cnt) =>
        SOME (Vector.tabulate (cnt, fn i => BinaryFloat.getF64LE (#buf t, base + i * 8)))

  fun fbVectorU32s (lim : L.limits, t : fb_table, slot : int, maxCount : int) : int vector option =
    case fbVectorHeader (lim, t, slot, 4, maxCount) of
      NONE => NONE
    | SOME (base, cnt) =>
        SOME (Vector.tabulate (cnt, fn i =>
          case Binary.u32ToInt (Binary.getU32LE (#buf t, base + i * 4)) of
            SOME n => n
          | NONE => failLim "FlatBuffers uint32 element overflow"))

  fun fbVectorBytes (lim : L.limits, t : fb_table, slot : int) : Word8Vector.vector option =
    case fbVectorHeader (lim, t, slot, 1, clampBytesInt (#maxInputBytes lim)) of
      NONE => NONE
    | SOME (base, cnt) =>
        SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (#buf t, base, SOME cnt)))

  fun fbVectorTables (lim : L.limits, t : fb_table, slot : int, maxCount : int) : fb_table vector option =
    case fbVectorHeader (lim, t, slot, 4, maxCount) of
      NONE => NONE
    | SOME (base, cnt) =>
        SOME (Vector.tabulate (cnt, fn i =>
          let
            val elemPos = base + i * 4
            val target = fbTarget (t, elemPos)
          in
            openFbTable (#buf t, target)
          end))

  (* ---- FlatBuffers Backward Builder ---- *)

  type fb_builder = {
    buf : Word8Array.array ref,
    space : int ref
  }

  fun fbNewBuilder (initCap : int) : fb_builder =
    let val cap = Int.max (64, initCap) in
      {buf = ref (Word8Array.array (cap, 0w0)), space = ref cap}
    end

  fun fbOffset (b : fb_builder) : int =
    Word8Array.length (! (#buf b)) - ! (#space b)

  fun fbEnsure (b : fb_builder, need : int) : unit =
    if ! (#space b) >= need then ()
    else
      let
        val oldArr = ! (#buf b)
        val oldCap = Word8Array.length oldArr
        val used = oldCap - ! (#space b)
        val minNew = used + need
        fun grow c = if c >= minNew then c else grow (c * 2)
        val newCap = grow (oldCap * 2)
        val newArr = Word8Array.array (newCap, 0w0)
        val newSpace = newCap - used
        val () = Word8ArraySlice.copy {
          src = Word8ArraySlice.slice (oldArr, ! (#space b), SOME used),
          dst = newArr,
          di = newSpace
        }
      in
        #buf b := newArr;
        #space b := newSpace
      end

  fun fbPrep (b : fb_builder, align : int, extra : int) : unit =
    let
      val usedAfter = fbOffset b + extra
      val rem = usedAfter mod align
      val pad = if rem = 0 then 0 else align - rem
      val () = fbEnsure (b, pad + extra)
      fun zeroPad 0 = ()
        | zeroPad k =
            ( #space b := ! (#space b) - 1;
              Word8Array.update (! (#buf b), ! (#space b), 0w0);
              zeroPad (k - 1) )
    in
      zeroPad pad
    end

  fun fbPushU8 (b : fb_builder, v : int) =
    (fbPrep (b, 1, 1);
     #space b := ! (#space b) - 1;
     Binary.setU8 (! (#buf b), ! (#space b), v))

  fun fbPushU16 (b : fb_builder, v : int) =
    (fbPrep (b, 2, 2);
     #space b := ! (#space b) - 2;
     Binary.setU16LE (! (#buf b), ! (#space b), v))

  fun fbPushU32 (b : fb_builder, w : Word32.word) =
    (fbPrep (b, 4, 4);
     #space b := ! (#space b) - 4;
     Binary.setU32LE (! (#buf b), ! (#space b), w))

  fun fbPushI32 (b : fb_builder, v : int) =
    (fbPrep (b, 4, 4);
     #space b := ! (#space b) - 4;
     Binary.setI32LE (! (#buf b), ! (#space b), Int32.fromInt v))

  fun fbPushU64 (b : fb_builder, v : IntInf.int) =
    (fbPrep (b, 8, 8);
     #space b := ! (#space b) - 8;
     Binary.setU64LE (! (#buf b), ! (#space b), v))

  fun fbPushF64 (b : fb_builder, r : real) =
    (fbPrep (b, 8, 8);
     #space b := ! (#space b) - 8;
     BinaryFloat.setF64LE (! (#buf b), ! (#space b), r))

  fun fbPushOffset (b : fb_builder, targetOff : int) =
    (fbPrep (b, 4, 4);
     let
       val hereOff = fbOffset b + 4
       val rel = hereOff - targetOff
     in
       #space b := ! (#space b) - 4;
       Binary.setU32LE (! (#buf b), ! (#space b), Word32.fromInt rel)
     end)

  fun fbCreateString (b : fb_builder, s : string) : int =
    let
      val n = String.size s
      val () = fbPrep (b, 4, 4 + n + 1)
      val () = fbPushU8 (b, 0)
      val () = #space b := ! (#space b) - n
      val arr = ! (#buf b)
      val start = ! (#space b)
      fun copy i =
        if i >= n then ()
        else (Word8Array.update (arr, start + i, Byte.charToByte (String.sub (s, i))); copy (i + 1))
    in
      copy 0;
      fbPushU32 (b, Word32.fromInt n);
      fbOffset b
    end

  fun fbCreateBytes (b : fb_builder, v : Word8Vector.vector) : int =
    let
      val n = Word8Vector.length v
      val () = fbPrep (b, 4, 4 + n)
      val () = #space b := ! (#space b) - n
      val arr = ! (#buf b)
      val start = ! (#space b)
      fun copy i =
        if i >= n then ()
        else (Word8Array.update (arr, start + i, Word8Vector.sub (v, i)); copy (i + 1))
    in
      copy 0;
      fbPushU32 (b, Word32.fromInt n);
      fbOffset b
    end

  fun fbCreateDoubleVector (b : fb_builder, xs : real vector) : int =
    let
      val n = Vector.length xs
      val () = fbPrep (b, 8, n * 8)
      fun writeRev i =
        if i < 0 then ()
        else (fbPushF64 (b, Vector.sub (xs, i)); writeRev (i - 1))
    in
      writeRev (n - 1);
      fbPushU32 (b, Word32.fromInt n);
      fbOffset b
    end

  fun fbCreateU32Vector (b : fb_builder, xs : Word32.word vector) : int =
    let
      val n = Vector.length xs
      val () = fbPrep (b, 4, n * 4)
      fun writeRev i =
        if i < 0 then ()
        else (fbPushU32 (b, Vector.sub (xs, i)); writeRev (i - 1))
    in
      writeRev (n - 1);
      fbPushU32 (b, Word32.fromInt n);
      fbOffset b
    end

  fun fbCreateOffsetVector (b : fb_builder, offs : int vector) : int =
    let
      val n = Vector.length offs
      val () = fbPrep (b, 4, n * 4)
      fun writeRev i =
        if i < 0 then ()
        else (fbPushOffset (b, Vector.sub (offs, i)); writeRev (i - 1))
    in
      writeRev (n - 1);
      fbPushU32 (b, Word32.fromInt n);
      fbOffset b
    end

  type fb_table_builder = {
    b : fb_builder,
    tableEnd : int,
    slots : int Array.array
  }

  fun fbStartTable (b : fb_builder, numSlots : int) : fb_table_builder =
    {b = b, tableEnd = fbOffset b, slots = Array.array (numSlots, 0)}

  fun fbSlotRecord (tb : fb_table_builder, slot : int) =
    Array.update (#slots tb, slot, fbOffset (#b tb))

  fun fbAddU8 (tb, slot, v, def) =
    if v = def then () else (fbPushU8 (#b tb, v); fbSlotRecord (tb, slot))

  fun fbAddBool (tb, slot, v, def) =
    if v = def then () else (fbPushU8 (#b tb, if v then 1 else 0); fbSlotRecord (tb, slot))

  fun fbAddU16 (tb, slot, v, def) =
    if v = def then () else (fbPushU16 (#b tb, v); fbSlotRecord (tb, slot))

  fun fbAddI32 (tb, slot, v, def) =
    if v = def then () else (fbPushI32 (#b tb, v); fbSlotRecord (tb, slot))

  fun fbAddU64 (tb, slot, v, def) =
    if v = def then () else (fbPushU64 (#b tb, v); fbSlotRecord (tb, slot))

  fun fbAddOffset (tb, slot, offOpt) =
    case offOpt of
      NONE => ()
    | SOME off => (fbPushOffset (#b tb, off); fbSlotRecord (tb, slot))

  fun fbEndTable (tb : fb_table_builder) : int =
    let
      val b = #b tb
      val () = fbPrep (b, 4, 4)
      val tableStart = fbOffset b + 4
      val tableSize = tableStart - #tableEnd tb
      val () = fbPushI32 (b, 0)  (* placeholder soffset at tableStart *)
      val numSlots = Array.length (#slots tb)
      val vtableSize = 4 + 2 * numSlots
      fun writeSlots i =
        if i < 0 then ()
        else
          let
            val sOff = Array.sub (#slots tb, i)
            val rel = if sOff = 0 then 0 else tableStart - sOff
          in
            fbPushU16 (b, rel);
            writeSlots (i - 1)
          end
      val () = writeSlots (numSlots - 1)
      val () = fbPushU16 (b, tableSize)
      val () = fbPushU16 (b, vtableSize)
      val vtableOff = fbOffset b
      val arr = ! (#buf b)
      val soffIdx = Word8Array.length arr - tableStart
      val () = Binary.setI32LE (arr, soffIdx, Int32.fromInt (vtableOff - tableStart))
    in
      tableStart
    end

  fun fbFinishSizePrefixed (b : fb_builder, rootOff : int) : Word8Vector.vector =
    let
      val () = fbPrep (b, 4, 8)
      val () = fbPushOffset (b, rootOff)
      val payloadSize = fbOffset b
      val () = fbPushU32 (b, Word32.fromInt payloadSize)
      val arr = ! (#buf b)
      val start = ! (#space b)
    in
      Word8ArraySlice.vector (Word8ArraySlice.slice (arr, start, SOME (payloadSize + 4)))
    end

  (* ---- Decoding Header, Geometry, Feature ---- *)

  fun decodeColumn (lim : L.limits, t : fb_table) : column = {
    name = Option.getOpt (fbString (lim, t, 0), ""),
    colType = colTypeFromCode (fbU8 (t, 1, 0)),
    title = fbString (lim, t, 2),
    description = fbString (lim, t, 3),
    width = fbI32 (t, 4, ~1),
    precision = fbI32 (t, 5, ~1),
    scale = fbI32 (t, 6, ~1),
    nullable = fbBool (t, 7, true),
    unique = fbBool (t, 8, false),
    primaryKey = fbBool (t, 9, false),
    metadata = fbString (lim, t, 10)
  }

  fun decodeCrs (lim : L.limits, t : fb_table) : crs_info = {
    org = fbString (lim, t, 0),
    code = fbI32 (t, 1, 0),
    name = fbString (lim, t, 2),
    description = fbString (lim, t, 3),
    wkt = fbString (lim, t, 4),
    codeString = fbString (lim, t, 5)
  }

  fun decodeHeader (lim : L.limits, buf : Word8Vector.vector) : header =
    let
      val t = openFbRoot buf
      val name = fbString (lim, t, 0)
      val envOpt =
        case fbVectorDoubles (lim, t, 1, 16) of
          NONE => NONE
        | SOME v =>
            if Vector.length v >= 4 then
              let
                val minX = Vector.sub (v, 0)
                val minY = Vector.sub (v, 1)
                val maxX = Vector.sub (v, 2)
                val maxY = Vector.sub (v, 3)
              in
                if Real.isFinite minX andalso Real.isFinite minY
                   andalso Real.isFinite maxX andalso Real.isFinite maxY
                then SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
                else failFmt "FlatGeobuf header envelope contains non-finite values"
              end
            else NONE
      val gt = geomTypeFromCode (fbU8 (t, 2, 0))
      val hasZ = fbBool (t, 3, false)
      val hasM = fbBool (t, 4, false)
      val hasT = fbBool (t, 5, false)
      val hasTm = fbBool (t, 6, false)
      val maxCols = Int.min (65535, Int.max (#maxParts lim, 256))
      val cols =
        case fbVectorTables (lim, t, 7, maxCols) of
          NONE => Vector.fromList []
        | SOME ts => Vector.map (fn ct => decodeColumn (lim, ct)) ts
      val fcnt = fbU64 (t, 8, IntInf.fromInt 0)
      val nodeSz = fbU16 (t, 9, 16)
      val _ =
        if nodeSz < 0 orelse nodeSz = 1 orelse nodeSz > 4096 then
          failFmt ("FlatGeobuf index_node_size must be 0 or in 2..4096, got " ^ Int.toString nodeSz)
        else ()
      val crsOpt = Option.map (fn ct => decodeCrs (lim, ct)) (fbTableOpt (t, 10))
      val title = fbString (lim, t, 11)
      val desc = fbString (lim, t, 12)
      val meta = fbString (lim, t, 13)
    in
      {name = name, envelope = envOpt, geometryType = gt,
       hasZ = hasZ, hasM = hasM, hasT = hasT, hasTm = hasTm,
       columns = cols, featuresCount = fcnt, indexNodeSize = nodeSz,
       crs = crsOpt, title = title, description = desc, metadata = meta}
    end

  type geom_acc = {
    coords : int ref,
    rings : int ref,
    parts : int ref
  }

  fun decodeGeometryAcc (lim : L.limits, acc : geom_acc, hdr : header, depth : int, t : fb_table) : G.t =
    let
      val _ = L.checkDepth (lim, depth)
      val sridOpt =
        case #crs hdr of
          SOME {code, ...} => if code > 0 then SOME code else NONE
        | NONE => NONE
      val maxC = #maxCoords lim
      val maxXy = clampBytesInt (IntInf.fromInt maxC * IntInf.fromInt 2)
      val xy = Option.getOpt (fbVectorDoubles (lim, t, 1, maxXy), Vector.fromList [])
      val _ = if Vector.length xy mod 2 <> 0 then failFmt "FlatGeobuf Geometry.xy length must be even" else ()
      val nPts = Vector.length xy div 2
      val _ = (#coords acc := !(#coords acc) + nPts; L.checkCoords (lim, !(#coords acc)))
      val zOpt = fbVectorDoubles (lim, t, 2, maxC)
      val mOpt = fbVectorDoubles (lim, t, 3, maxC)
      val _ =
        case zOpt of
          SOME zv =>
            if Vector.length zv > 0 andalso Vector.length zv <> nPts then
              failFmt "FlatGeobuf Geometry.z length mismatches xy point count"
            else ()
        | NONE => ()
      val _ =
        case mOpt of
          SOME mv =>
            if Vector.length mv > 0 andalso Vector.length mv <> nPts then
              failFmt "FlatGeobuf Geometry.m length mismatches xy point count"
            else ()
        | NONE => ()
      val endsOpt = fbVectorU32s (lim, t, 0, Int.max (#maxRings lim, #maxParts lim))
      val gtField = geomTypeFromCode (fbU8 (t, 6, geomTypeToCode (#geometryType hdr)))
      val gt = case gtField of Unknown => #geometryType hdr | other => other
      val hasZ = #hasZ hdr orelse (case zOpt of SOME zv => Vector.length zv > 0 | NONE => false)
      val hasM = #hasM hdr orelse (case mOpt of SOME mv => Vector.length mv > 0 | NONE => false)
      val dim =
        case (hasZ, hasM) of
          (false, false) => G.XY
        | (true, false) => G.XYZ
        | (false, true) => G.XYM
        | (true, true) => G.XYZM
      fun checkFin (v, label) =
        if Real.isFinite v then v else failFmt ("FlatGeobuf non-finite " ^ label ^ " coordinate")
      fun coordAt i : G.coord = {
        x = checkFin (Vector.sub (xy, i * 2), "x"),
        y = checkFin (Vector.sub (xy, i * 2 + 1), "y"),
        z = (case zOpt of SOME zv => if i < Vector.length zv then SOME (checkFin (Vector.sub (zv, i), "z")) else NONE | NONE => NONE),
        m = (case mOpt of SOME mv => if i < Vector.length mv then SOME (checkFin (Vector.sub (mv, i), "m")) else NONE | NONE => NONE)
      }
      fun sliceCoords (s, e) : G.coord vector =
        if s < 0 orelse e < s orelse e > nPts then
          failFmt "FlatGeobuf Geometry ends index out of bounds"
        else Vector.tabulate (e - s, fn i => coordAt (s + i))
      fun splitByEnds (isRings : bool) (ends : int vector) : G.coord vector list =
        let
          val m = Vector.length ends
          val _ =
            if isRings then
              (#rings acc := !(#rings acc) + Int.max (1, m); L.checkRings (lim, !(#rings acc)))
            else
              (#parts acc := !(#parts acc) + Int.max (1, m); L.checkParts (lim, !(#parts acc)))
          fun loop (i, prev, out) =
            if i >= m then
              if prev <> nPts then
                failFmt "FlatGeobuf Geometry ends last entry does not equal point count"
              else List.rev out
            else
              let val e = Vector.sub (ends, i)
              in loop (i + 1, e, sliceCoords (prev, e) :: out) end
        in
          if m = 0 then (if nPts = 0 then [] else [sliceCoords (0, nPts)])
          else loop (0, 0, [])
        end
      val payload =
        case gt of
          Point =>
            if nPts = 0 then G.Point NONE
            else G.Point (SOME (coordAt 0))
        | MultiPoint =>
            G.MultiPoint (sliceCoords (0, nPts))
        | LineString =>
            G.LineString (sliceCoords (0, nPts))
        | MultiLineString =>
            let val ls = splitByEnds false (Option.getOpt (endsOpt, Vector.fromList []))
            in G.MultiLineString (Vector.fromList ls) end
        | Polygon =>
            let val rings = splitByEnds true (Option.getOpt (endsOpt, Vector.fromList [])) in
              case rings of
                [] => G.Polygon NONE
              | ext :: holes => G.Polygon (SOME {exterior = ext, holes = Vector.fromList holes})
            end
        | MultiPolygon =>
            (case fbVectorTables (lim, t, 7, #maxParts lim) of
               SOME parts =>
                 let
                   val _ = (#parts acc := !(#parts acc) + Vector.length parts; L.checkParts (lim, !(#parts acc)))
                   val polys = Vector.foldr (fn (pt, out) =>
                     let val pg = decodeGeometryAcc (lim, acc, hdr, depth + 1, pt) in
                       case #geom pg of
                         G.Polygon (SOME p) => p :: out
                       | _ => out
                     end) [] parts
                 in
                   G.MultiPolygon (Vector.fromList polys)
                 end
             | NONE =>
                 let val rings = splitByEnds true (Option.getOpt (endsOpt, Vector.fromList [])) in
                   case rings of
                     [] => G.MultiPolygon (Vector.fromList [])
                   | ext :: holes =>
                       G.MultiPolygon (Vector.fromList [{exterior = ext, holes = Vector.fromList holes}])
                 end)
        | GeometryCollection =>
            (case fbVectorTables (lim, t, 7, #maxParts lim) of
               SOME parts =>
                 let
                   val _ = (#parts acc := !(#parts acc) + Vector.length parts; L.checkParts (lim, !(#parts acc)))
                 in
                   G.GeometryCollection (Vector.map (fn pt =>
                     #geom (decodeGeometryAcc (lim, acc, hdr, depth + 1, pt))) parts)
                 end
             | NONE => G.GeometryCollection (Vector.fromList []))
        | _ => failFmt "unsupported FlatGeobuf curved/surface geometry type"
    in
      G.make sridOpt dim payload
    end

  fun decodeProperties (lim : L.limits, cols : column vector, raw : Word8Vector.vector) :
      (string * prop_value) list =
    let
      val len = Word8Vector.length raw
      val nCols = Vector.length cols
      fun loop (pos, acc) =
        if pos >= len then List.rev acc
        else if pos + 2 > len then failFmt "truncated FlatGeobuf property column index"
        else
          let
            val colIdx = Binary.getU16LE (raw, pos)
            val _ =
              if colIdx >= nCols then
                failFmt ("FlatGeobuf property column index out of bounds: " ^ Int.toString colIdx)
              else ()
            val col = Vector.sub (cols, colIdx)
            val p = pos + 2
            fun need k =
              if k > len - p then failFmt "truncated FlatGeobuf property value" else ()
            fun readVarLen (label : string) : int =
              (need 4;
               let
                 val slen =
                   case Binary.u32ToInt (Binary.getU32LE (raw, p)) of
                     SOME n => n
                   | NONE => failLim ("FlatGeobuf " ^ label ^ " property length overflow")
                 val _ =
                   if IntInf.fromInt slen > #maxInputBytes lim then
                     failLim ("FlatGeobuf property " ^ label ^ " exceeds limit")
                   else if slen > len - (p + 4) then
                     failFmt ("truncated FlatGeobuf " ^ label ^ " property")
                   else ()
               in
                 slen
               end)
            val (pv, nextPos) =
              case #colType col of
                Byte => (need 1; (PropByte (Binary.getI8 (raw, p)), p + 1))
              | UByte => (need 1; (PropUByte (Binary.getU8 (raw, p)), p + 1))
              | Bool => (need 1; (PropBool (Binary.getU8 (raw, p) <> 0), p + 1))
              | Short => (need 2; (PropShort (Binary.getI16LE (raw, p)), p + 2))
              | UShort => (need 2; (PropUShort (Binary.getU16LE (raw, p)), p + 2))
              | Int => (need 4; (PropInt (Binary.getI32LE (raw, p)), p + 4))
              | UInt => (need 4; (PropUInt (Binary.getU32LE (raw, p)), p + 4))
              | Long => (need 8; (PropLong (Binary.getI64LE (raw, p)), p + 8))
              | ULong => (need 8; (PropULong (Binary.getU64LE (raw, p)), p + 8))
              | Float => (need 4; (PropFloat (BinaryFloat.getF32LE (raw, p)), p + 4))
              | Double => (need 8; (PropDouble (BinaryFloat.getF64LE (raw, p)), p + 8))
              | String =>
                  let
                    val slen = readVarLen "string"
                    val s = Byte.unpackStringVec (Word8VectorSlice.slice (raw, p + 4, SOME slen))
                  in (PropString s, p + 4 + slen) end
              | Json =>
                  let
                    val slen = readVarLen "json"
                    val s = Byte.unpackStringVec (Word8VectorSlice.slice (raw, p + 4, SOME slen))
                  in (PropJson s, p + 4 + slen) end
              | DateTime =>
                  let
                    val slen = readVarLen "datetime"
                    val s = Byte.unpackStringVec (Word8VectorSlice.slice (raw, p + 4, SOME slen))
                  in (PropDateTime s, p + 4 + slen) end
              | Binary =>
                  let
                    val blen = readVarLen "binary"
                    val v = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, p + 4, SOME blen))
                  in (PropBinary v, p + 4 + blen) end
          in
            loop (nextPos, (#name col, pv) :: acc)
          end
    in
      loop (0, [])
    end

  fun decodeFeature (lim : L.limits, hdr : header, buf : Word8Vector.vector) : feature =
    let
      val t = openFbRoot buf
      val acc : geom_acc = {coords = ref 0, rings = ref 0, parts = ref 0}
      val geomOpt = Option.map (fn gt => decodeGeometryAcc (lim, acc, hdr, 1, gt)) (fbTableOpt (t, 0))
      val maxCols = Int.min (65535, Int.max (#maxParts lim, 256))
      val featCols =
        case fbVectorTables (lim, t, 2, maxCols) of
          SOME ts => Vector.map (fn ct => decodeColumn (lim, ct)) ts
        | NONE => #columns hdr
      val props =
        case fbVectorBytes (lim, t, 1) of
          NONE => []
        | SOME raw => decodeProperties (lim, featCols, raw)
    in
      {geometry = geomOpt, properties = props}
    end

  (* ---- Packed Hilbert R-Tree Math ---- *)

  fun computeLevelBounds (numItems : int, nodeSize : int) : (int * int) vector =
    if numItems <= 0 then Vector.fromList []
    else
      let
        fun buildCounts (n, acc) =
          if n <= 1 then acc
          else
            let val next = (n + nodeSize - 1) div nodeSize
            in buildCounts (next, next :: acc) end
        val counts = buildCounts (numItems, [numItems])  (* root-first: [1, ..., numItems] *)
        fun toBounds ([], _, acc) = Vector.fromList (List.rev acc)
          | toBounds (c :: rest, startIdx, acc) =
              toBounds (rest, startIdx + c, (startIdx, startIdx + c) :: acc)
      in
        toBounds (counts, 0, [])
      end

  fun treeTotalNodes (bounds : (int * int) vector) : int =
    let val n = Vector.length bounds in
      if n = 0 then 0 else #2 (Vector.sub (bounds, n - 1))
    end

  val nodeItemBytes = 40

  fun encodeNodeItem (b : G.bbox, off : IntInf.int) : Word8Vector.vector =
    let
      val arr = Word8Array.array (nodeItemBytes, 0w0)
    in
      BinaryFloat.setF64LE (arr, 0, #minX b);
      BinaryFloat.setF64LE (arr, 8, #minY b);
      BinaryFloat.setF64LE (arr, 16, #maxX b);
      BinaryFloat.setF64LE (arr, 24, #maxY b);
      Binary.setU64LE (arr, 32, off);
      Word8Array.vector arr
    end

  fun decodeNodeItem (v : Word8Vector.vector, pos : int) : G.bbox * IntInf.int =
    let
      val minX = BinaryFloat.getF64LE (v, pos)
      val minY = BinaryFloat.getF64LE (v, pos + 8)
      val maxX = BinaryFloat.getF64LE (v, pos + 16)
      val maxY = BinaryFloat.getF64LE (v, pos + 24)
      val off = Binary.getU64LE (v, pos + 32)
    in
      ({minX = minX, minY = minY, maxX = maxX, maxY = maxY}, off)
    end

  (* ---- Encoding Header, Geometry, Feature, Packed R-Tree ---- *)

  fun inferPropColType (pv : prop_value) : column_type =
    case pv of
      PropNull => String
    | PropByte _ => Byte
    | PropUByte _ => UByte
    | PropBool _ => Bool
    | PropShort _ => Short
    | PropUShort _ => UShort
    | PropInt _ => Int
    | PropUInt _ => UInt
    | PropLong _ => Long
    | PropULong _ => ULong
    | PropFloat _ => Float
    | PropDouble _ => Double
    | PropString _ => String
    | PropJson _ => Json
    | PropDateTime _ => DateTime
    | PropBinary _ => Binary

  fun inferColumns (opts : write_options, fs : feature list) : column vector =
    case #columns opts of
      SOME cs => cs
    | NONE =>
        let
          val seen : column_type StringMap.map ref = ref StringMap.empty
          val orderRev : string list ref = ref []
          val () = List.app (fn f =>
            List.app (fn (k, v) =>
              case StringMap.find (!seen, k) of
                SOME _ => ()
              | NONE =>
                  (seen := StringMap.insert (!seen, k, inferPropColType v);
                   orderRev := k :: !orderRev)) (#properties f)) fs
          val names = List.rev (!orderRev)
        in
          Vector.fromList (List.map (fn k =>
            makeColumn (k, Option.getOpt (StringMap.find (!seen, k), String))) names)
        end

  fun inferGeomType (opts : write_options, fs : feature list) : geometry_type * bool * bool =
    let
      fun payloadType g =
        case g of
          G.Point _ => Point
        | G.LineString _ => LineString
        | G.Polygon _ => Polygon
        | G.MultiPoint _ => MultiPoint
        | G.MultiLineString _ => MultiLineString
        | G.MultiPolygon _ => MultiPolygon
        | G.GeometryCollection _ => GeometryCollection
      val (gtOpt, hasZ, hasM) =
        List.foldl (fn (f, (gtAcc, zAcc, mAcc)) =>
          case #geometry f of
            NONE => (gtAcc, zAcc, mAcc)
          | SOME g =>
              let
                val gt = payloadType (#geom g)
                val gt' =
                  case gtAcc of
                    NONE => SOME gt
                  | SOME prev => if prev = gt then SOME prev else SOME Unknown
                val z' = zAcc orelse G.hasZ (#dim g)
                val m' = mAcc orelse G.hasM (#dim g)
              in
                (gt', z', m')
              end) (NONE, false, false) fs
      val finalGt =
        case #geometryType opts of
          SOME g => g
        | NONE => Option.getOpt (gtOpt, Unknown)
    in
      (finalGt, hasZ, hasM)
    end

  fun encodeColumn (b : fb_builder, col : column) : int =
    let
      val nOff = SOME (fbCreateString (b, #name col))
      val tOff = Option.map (fn s => fbCreateString (b, s)) (#title col)
      val dOff = Option.map (fn s => fbCreateString (b, s)) (#description col)
      val mOff = Option.map (fn s => fbCreateString (b, s)) (#metadata col)
      val tb = fbStartTable (b, 11)
    in
      fbAddOffset (tb, 0, nOff);
      fbAddU8 (tb, 1, colTypeToCode (#colType col), 0);
      fbAddOffset (tb, 2, tOff);
      fbAddOffset (tb, 3, dOff);
      fbAddI32 (tb, 4, #width col, ~1);
      fbAddI32 (tb, 5, #precision col, ~1);
      fbAddI32 (tb, 6, #scale col, ~1);
      fbAddBool (tb, 7, #nullable col, true);
      fbAddBool (tb, 8, #unique col, false);
      fbAddBool (tb, 9, #primaryKey col, false);
      fbAddOffset (tb, 10, mOff);
      fbEndTable tb
    end

  fun encodeHeader (hdr : header) : Word8Vector.vector =
    let
      val b = fbNewBuilder 512
      val nameOff = Option.map (fn s => fbCreateString (b, s)) (#name hdr)
      val envOff =
        Option.map (fn bb =>
          fbCreateDoubleVector (b, Vector.fromList [#minX bb, #minY bb, #maxX bb, #maxY bb])) (#envelope hdr)
      val colOffs = Vector.map (fn c => encodeColumn (b, c)) (#columns hdr)
      val colsVecOff =
        if Vector.length colOffs = 0 then NONE
        else SOME (fbCreateOffsetVector (b, colOffs))
      val crsOff =
        Option.map (fn c =>
          let
            val orgOff = Option.map (fn s => fbCreateString (b, s)) (#org c)
            val nmOff = Option.map (fn s => fbCreateString (b, s)) (#name c)
            val dsOff = Option.map (fn s => fbCreateString (b, s)) (#description c)
            val wkOff = Option.map (fn s => fbCreateString (b, s)) (#wkt c)
            val csOff = Option.map (fn s => fbCreateString (b, s)) (#codeString c)
            val tb = fbStartTable (b, 6)
          in
            fbAddOffset (tb, 0, orgOff);
            fbAddI32 (tb, 1, #code c, 0);
            fbAddOffset (tb, 2, nmOff);
            fbAddOffset (tb, 3, dsOff);
            fbAddOffset (tb, 4, wkOff);
            fbAddOffset (tb, 5, csOff);
            fbEndTable tb
          end) (#crs hdr)
      val titleOff = Option.map (fn s => fbCreateString (b, s)) (#title hdr)
      val descOff = Option.map (fn s => fbCreateString (b, s)) (#description hdr)
      val metaOff = Option.map (fn s => fbCreateString (b, s)) (#metadata hdr)
      val tb = fbStartTable (b, 14)
    in
      fbAddOffset (tb, 0, nameOff);
      fbAddOffset (tb, 1, envOff);
      fbAddU8 (tb, 2, geomTypeToCode (#geometryType hdr), 0);
      fbAddBool (tb, 3, #hasZ hdr, false);
      fbAddBool (tb, 4, #hasM hdr, false);
      fbAddBool (tb, 5, #hasT hdr, false);
      fbAddBool (tb, 6, #hasTm hdr, false);
      fbAddOffset (tb, 7, colsVecOff);
      fbAddU64 (tb, 8, #featuresCount hdr, IntInf.fromInt 0);
      fbAddU16 (tb, 9, #indexNodeSize hdr, 16);
      fbAddOffset (tb, 10, crsOff);
      fbAddOffset (tb, 11, titleOff);
      fbAddOffset (tb, 12, descOff);
      fbAddOffset (tb, 13, metaOff);
      fbFinishSizePrefixed (b, fbEndTable tb)
    end

  fun encodeGeometryTable (b : fb_builder, hasZ : bool, hasM : bool, g : G.t) : int =
    let
      fun checkCoords cs =
        Vector.app (fn c =>
          if not (G.isFiniteCoord c) then failGeom "FlatGeobuf geometry contains non-finite coordinate"
          else ()) cs
      fun packCoords (csList : G.coord vector list) :
          Word32.word vector * real vector * real vector option * real vector option =
        let
          val (_, endsRev) =
            List.foldl (fn (cs, (acc, rs)) =>
              let val next = acc + Vector.length cs
              in (next, Word32.fromInt next :: rs) end) (0, []) csList
          val all = Vector.concat csList
          val _ = checkCoords all
          val n = Vector.length all
          val xy = Vector.tabulate (n * 2, fn idx =>
            let val c = Vector.sub (all, idx div 2)
            in if idx mod 2 = 0 then #x c else #y c end)
          val zv = if hasZ then SOME (Vector.map (fn c => Option.getOpt (#z c, 0.0)) all) else NONE
          val mv = if hasM then SOME (Vector.map (fn c => Option.getOpt (#m c, 0.0)) all) else NONE
        in
          (Vector.fromList (List.rev endsRev), xy, zv, mv)
        end
      fun buildSimple (gt : geometry_type, emitEnds : bool, csList : G.coord vector list) : int =
        let
          val (ends, xy, zv, mv) = packCoords csList
          val endsOff =
            if emitEnds andalso Vector.length ends > 0 then SOME (fbCreateU32Vector (b, ends)) else NONE
          val xyOff = if Vector.length xy > 0 then SOME (fbCreateDoubleVector (b, xy)) else NONE
          val zOff = Option.map (fn v => fbCreateDoubleVector (b, v)) zv
          val mOff = Option.map (fn v => fbCreateDoubleVector (b, v)) mv
          val tb = fbStartTable (b, 8)
        in
          fbAddOffset (tb, 0, endsOff);
          fbAddOffset (tb, 1, xyOff);
          fbAddOffset (tb, 2, zOff);
          fbAddOffset (tb, 3, mOff);
          fbAddU8 (tb, 6, geomTypeToCode gt, 0);
          fbEndTable tb
        end
      fun encPayload p =
        case p of
          G.Point NONE => buildSimple (Point, false, [])
        | G.Point (SOME c) => buildSimple (Point, false, [Vector.fromList [c]])
        | G.MultiPoint cs => buildSimple (MultiPoint, false, [cs])
        | G.LineString cs => buildSimple (LineString, false, [cs])
        | G.MultiLineString ls =>
            let val csList = Vector.foldr (op ::) [] ls
            in buildSimple (MultiLineString, true, csList) end
        | G.Polygon NONE => buildSimple (Polygon, true, [])
        | G.Polygon (SOME {exterior, holes}) =>
            let val csList = exterior :: Vector.foldr (op ::) [] holes
            in buildSimple (Polygon, Vector.length holes > 0, csList) end
        | G.MultiPolygon ps =>
            let
              val partOffs = Vector.map (fn poly => encPayload (G.Polygon (SOME poly))) ps
              val partsVecOff =
                if Vector.length partOffs = 0 then NONE
                else SOME (fbCreateOffsetVector (b, partOffs))
              val tb = fbStartTable (b, 8)
            in
              fbAddU8 (tb, 6, geomTypeToCode MultiPolygon, 0);
              fbAddOffset (tb, 7, partsVecOff);
              fbEndTable tb
            end
        | G.GeometryCollection gs =>
            let
              val partOffs = Vector.map encPayload gs
              val partsVecOff =
                if Vector.length partOffs = 0 then NONE
                else SOME (fbCreateOffsetVector (b, partOffs))
              val tb = fbStartTable (b, 8)
            in
              fbAddU8 (tb, 6, geomTypeToCode GeometryCollection, 0);
              fbAddOffset (tb, 7, partsVecOff);
              fbEndTable tb
            end
    in
      encPayload (#geom g)
    end

  val minI64Inf : IntInf.int = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w63))
  val maxI64Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w63), IntInf.fromInt 1)
  val maxU64Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 1)

  fun encodeProperties (cols : column vector, props : (string * prop_value) list) : Word8Vector.vector =
    let
      val _ =
        if Vector.length cols > 65535 then
          failFmt "FlatGeobuf schema exceeds maximum 65535 columns"
        else ()
      val colMap =
        Vector.foldli (fn (i, c, m) => StringMap.insert (m, #name c, (i, #colType c)))
          StringMap.empty cols
      val buf = ByteBuf.new 64
      fun pushStr (s : string) =
        (ByteBuf.pushU32LE (buf, Word32.fromInt (String.size s));
         ByteBuf.pushString (buf, s))
      val () = List.app (fn (k, v) =>
        case (v, StringMap.find (colMap, k)) of
          (PropNull, _) => ()
        | (_, NONE) => failFmt ("FlatGeobuf property column missing from schema: " ^ k)
        | (_, SOME (colIdx, expectedCt)) =>
            let
              val _ = ByteBuf.pushU16LE (buf, colIdx)
              fun mismatch () = failFmt ("FlatGeobuf property type mismatch for column: " ^ k)
              fun rangeErr () = failFmt ("FlatGeobuf integer property out of range for column: " ^ k)
            in
              case (expectedCt, v) of
                (Byte, PropByte x) =>
                  if x < ~128 orelse x > 127 then rangeErr () else ByteBuf.pushIntByte (buf, x)
              | (UByte, PropUByte x) =>
                  if x < 0 orelse x > 255 then rangeErr () else ByteBuf.pushIntByte (buf, x)
              | (Bool, PropBool bv) => ByteBuf.pushIntByte (buf, if bv then 1 else 0)
              | (Short, PropShort x) =>
                  if x < ~32768 orelse x > 32767 then rangeErr () else ByteBuf.pushU16LE (buf, x)
              | (UShort, PropUShort x) =>
                  if x < 0 orelse x > 65535 then rangeErr () else ByteBuf.pushU16LE (buf, x)
              | (Int, PropInt x) => ByteBuf.pushU32LE (buf, Binary.int32ToWord32 x)
              | (UInt, PropUInt x) => ByteBuf.pushU32LE (buf, x)
              | (Long, PropLong x) =>
                  if x < minI64Inf orelse x > maxI64Inf then rangeErr () else ByteBuf.pushU64LE (buf, x)
              | (ULong, PropULong x) =>
                  if x < IntInf.fromInt 0 orelse x > maxU64Inf then rangeErr () else ByteBuf.pushU64LE (buf, x)
              | (Float, PropFloat x) =>
                  if Real.isFinite x then ByteBuf.pushF32LE (buf, x)
                  else failFmt "FlatGeobuf Float property must be finite"
              | (Double, PropDouble x) =>
                  if Real.isFinite x then ByteBuf.pushF64LE (buf, x)
                  else failFmt "FlatGeobuf Double property must be finite"
              | (String, PropString s) => pushStr s
              | (Json, PropJson s) => pushStr s
              | (DateTime, PropDateTime s) => pushStr s
              | (Binary, PropBinary bv) =>
                  (ByteBuf.pushU32LE (buf, Word32.fromInt (Word8Vector.length bv));
                   ByteBuf.pushBytes (buf, bv))
              | _ => mismatch ()
            end) props
    in
      ByteBuf.toVector buf
    end

  fun encodeFeature (hasZ : bool, hasM : bool, cols : column vector, f : feature) : Word8Vector.vector =
    let
      val b = fbNewBuilder 128
      val geomOff = Option.map (fn g => encodeGeometryTable (b, hasZ, hasM, g)) (#geometry f)
      val propBytes = encodeProperties (cols, #properties f)
      val propOff =
        if Word8Vector.length propBytes = 0 then NONE
        else SOME (fbCreateBytes (b, propBytes))
      val tb = fbStartTable (b, 3)
    in
      fbAddOffset (tb, 0, geomOff);
      fbAddOffset (tb, 1, propOff);
      fbFinishSizePrefixed (b, fbEndTable tb)
    end

  fun crsToInfo (crs : Crs.t) : crs_info =
    let
      val (orgOpt, code, codeStrOpt) =
        case Crs.authority crs of
          SOME {authority, code} => (SOME authority, code, SOME (Int.toString code))
        | NONE => (NONE, 0, NONE)
    in
      {org = orgOpt,
       code = code,
       name = SOME (Crs.name crs),
       description = NONE,
       wkt = SOME (Crs.toWkt2 crs),
       codeString = codeStrOpt}
    end

  fun featureBbox (f : feature) : G.bbox =
    case #geometry f of
      NONE => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
    | SOME g =>
        (case G.envelope g of
           SOME b => b
         | NONE => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0})

  fun unionAllBbox (fs : feature list) : G.bbox option =
    List.foldl (fn (f, acc) =>
      case #geometry f of
        NONE => acc
      | SOME g =>
          (case (acc, G.envelope g) of
             (NONE, x) => x
           | (x, NONE) => x
           | (SOME a, SOME b) => SOME (G.bboxUnion (a, b)))) NONE fs

  fun writeToSink (opts : write_options) (sink : ByteSink.sink) (features : feature list) : unit =
    let
      val nodeSz = #indexNodeSize opts
      val _ =
        if nodeSz < 0 orelse nodeSz = 1 orelse nodeSz > 4096 then
          failFmt ("FlatGeobuf indexNodeSize must be 0 or in 2..4096, got " ^ Int.toString nodeSz)
        else ()
      val cols = inferColumns (opts, features)
      val (gt, hasZ, hasM) = inferGeomType (opts, features)
      val envOpt = unionAllBbox features
      val fcnt = length features
      val crsInfoOpt = Option.map crsToInfo (#crs opts)
      val hdr : header = {
        name = #name opts,
        envelope = envOpt,
        geometryType = gt,
        hasZ = hasZ,
        hasM = hasM,
        hasT = false,
        hasTm = false,
        columns = cols,
        featuresCount = IntInf.fromInt fcnt,
        indexNodeSize = nodeSz,
        crs = crsInfoOpt,
        title = #title opts,
        description = #description opts,
        metadata = #metadata opts
      }
      val hdrBytes = encodeHeader hdr
      val () = ByteSink.writeBytes (sink, magicBytes)
      val () = ByteSink.writeBytes (sink, hdrBytes)
    in
      if fcnt = 0 then ()
      else if nodeSz = 0 then
        List.app (fn f => ByteSink.writeBytes (sink, encodeFeature (hasZ, hasM, cols, f))) features
      else
        let
          val env = Option.getOpt (envOpt, {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0})
          val keyed =
            List.map (fn f =>
              let
                val b = featureBbox f
                val cx = 0.5 * (#minX b + #maxX b)
                val cy = 0.5 * (#minY b + #maxY b)
                val hk = GeoIndex.hilbertEncodePoint env (cx, cy)
              in
                (hk, b, encodeFeature (hasZ, hasM, cols, f))
              end) features
          val sorted =
            ListSort.sort (fn ((k1, _, _), (k2, _, _)) => Word64.compare (k1, k2)) keyed
          val bounds = computeLevelBounds (fcnt, nodeSz)
          val totalNodes = treeTotalNodes bounds
          val arr = Array.array (totalNodes, ({minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}, IntInf.fromInt 0))
          val numLevels = Vector.length bounds
          val (leafStart, _) = Vector.sub (bounds, numLevels - 1)
          fun fillLeaves ([], _, _) = ()
            | fillLeaves ((_, b, bytes) :: rest, i, relOff) =
                (Array.update (arr, leafStart + i, (b, relOff));
                 fillLeaves (rest, i + 1, relOff + IntInf.fromInt (Word8Vector.length bytes)))
          val () = fillLeaves (sorted, 0, IntInf.fromInt 0)
          fun buildLevel lvl =
            if lvl < 0 then ()
            else
              let
                val (pStart, pEnd) = Vector.sub (bounds, lvl)
                val (cStart, cEnd) = Vector.sub (bounds, lvl + 1)
                fun fillParents idx =
                  if idx >= pEnd then ()
                  else
                    let
                      val localIdx = idx - pStart
                      val firstChild = cStart + localIdx * nodeSz
                      val lastChild = Int.min (cEnd, firstChild + nodeSz)
                      fun unionChildren (j, bAcc) =
                        if j >= lastChild then bAcc
                        else
                          let val (cb, _) = Array.sub (arr, j)
                          in unionChildren (j + 1, G.bboxUnion (bAcc, cb)) end
                      val (b0, _) = Array.sub (arr, firstChild)
                      val parentBox = unionChildren (firstChild + 1, b0)
                    in
                      Array.update (arr, idx, (parentBox, IntInf.fromInt firstChild));
                      fillParents (idx + 1)
                    end
              in
                fillParents pStart;
                buildLevel (lvl - 1)
              end
          val () = buildLevel (numLevels - 2)
          val treeBuf = ByteBuf.new (totalNodes * nodeItemBytes)
          val () = Array.app (fn (b, off) => ByteBuf.pushBytes (treeBuf, encodeNodeItem (b, off))) arr
          val () = ByteSink.writeSlice (sink, ByteBuf.toSlice treeBuf)
          val () = List.app (fn (_, _, bytes) => ByteSink.writeBytes (sink, bytes)) sorted
        in
          ()
        end
    end

  fun encode opts features =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = writeToSink opts sink features
    in
      finish ()
    end

  fun writeFile opts path features =
    FileIo.withAtomicFile path (fn sink => writeToSink opts sink features)

  (* ---- Random-Access & Streaming Reader ---- *)

  datatype reader = Reader of {
    lim : L.limits,
    src : ByteSource.source,
    total : IntInf.int,
    hdr : header,
    indexOffset : IntInf.int,
    featuresOffset : IntInf.int,
    cursorOffset : IntInf.int ref,
    closed : bool ref
  }

  fun openReader (opts : read_options) (src : ByteSource.source) : reader =
    let
      val lim = #limits opts
      val _ = L.validate lim
      val total = ByteSource.size src
      val _ = if total < IntInf.fromInt 12 then failFmt "truncated FlatGeobuf file" else ()
      val magic = ByteSource.readExact (src, IntInf.fromInt 0, 8)
      val _ = checkMagic magic
      val hdrSizeBytes = ByteSource.readExact (src, IntInf.fromInt 8, 4)
      val hdrSize =
        case Binary.u32ToInt (Binary.getU32LE (hdrSizeBytes, 0)) of
          SOME n => n
        | NONE => failLim "FlatGeobuf header size overflow"
      val _ =
        if hdrSize < 4 then
          failFmt ("FlatGeobuf header size too small: " ^ Int.toString hdrSize)
        else if IntInf.fromInt hdrSize > #maxInputBytes lim then
          failLim ("FlatGeobuf header size out of bounds: " ^ Int.toString hdrSize)
        else if IntInf.fromInt 12 + IntInf.fromInt hdrSize > total then
          failFmt "truncated FlatGeobuf header payload"
        else ()
      val hdrBuf = ByteSource.readExact (src, IntInf.fromInt 12, hdrSize)
      val hdr = decodeHeader (lim, hdrBuf)
      val indexOffset = IntInf.fromInt 12 + IntInf.fromInt hdrSize
      val featuresOffset =
        if #indexNodeSize hdr = 0 orelse #featuresCount hdr <= IntInf.fromInt 0 then
          indexOffset
        else
          let
            val maxFeatInf = IntInf.fromInt (Int.max (#maxCoords lim, #maxParts lim)) * IntInf.fromInt 4
            val _ =
              if #featuresCount hdr > maxFeatInf then
                failLim "FlatGeobuf featuresCount exceeds limit"
              else ()
            val fcntInt =
              IntInf.toInt (#featuresCount hdr)
              handle Overflow => failLim "FlatGeobuf featuresCount exceeds int range"
            val bounds = computeLevelBounds (fcntInt, #indexNodeSize hdr)
            val treeBytes = IntInf.fromInt (treeTotalNodes bounds) * IntInf.fromInt nodeItemBytes
          in
            if indexOffset + treeBytes > total then
              failFmt "FlatGeobuf packed R-tree extends past EOF"
            else
              indexOffset + treeBytes
          end
    in
      Reader {
        lim = lim,
        src = src,
        total = total,
        hdr = hdr,
        indexOffset = indexOffset,
        featuresOffset = featuresOffset,
        cursorOffset = ref featuresOffset,
        closed = ref false
      }
    end

  fun openFile opts path =
    openReader opts (ByteSource.fromFile path)

  fun readerHeader (Reader {hdr, ...}) = hdr

  fun closeReader (Reader {src, closed, ...}) =
    if !closed then () else (closed := true; ByteSource.close src)

  fun readFeatureAt (lim : L.limits, src : ByteSource.source, total : IntInf.int, hdr : header, absOff : IntInf.int) :
      feature * IntInf.int =
    if absOff + IntInf.fromInt 4 > total then
      failFmt "truncated FlatGeobuf feature size prefix"
    else
      let
        val szBytes = ByteSource.readExact (src, absOff, 4)
        val sz =
          case Binary.u32ToInt (Binary.getU32LE (szBytes, 0)) of
            SOME n => n
          | NONE => failLim "FlatGeobuf feature size overflow"
        val _ =
          if sz < 4 then
            failFmt ("FlatGeobuf feature size too small: " ^ Int.toString sz)
          else if IntInf.fromInt sz > #maxInputBytes lim then
            failLim ("FlatGeobuf feature size out of bounds: " ^ Int.toString sz)
          else if absOff + IntInf.fromInt 4 + IntInf.fromInt sz > total then
            failFmt "truncated FlatGeobuf feature payload"
          else ()
        val buf = ByteSource.readExact (src, absOff + IntInf.fromInt 4, sz)
        val feat = decodeFeature (lim, hdr, buf)
      in
        (feat, absOff + IntInf.fromInt 4 + IntInf.fromInt sz)
      end

  fun nextFeature (Reader {lim, src, total, hdr, cursorOffset, closed, ...}) : feature option =
    if !closed then failFmt "FlatGeobuf reader is closed"
    else if !cursorOffset >= total then NONE
    else
      let val (feat, nextOff) = readFeatureAt (lim, src, total, hdr, !cursorOffset) in
        cursorOffset := nextOff;
        SOME feat
      end

  fun readAllFeatures (r as Reader {lim, closed, ...}) : feature list =
    if !closed then failFmt "FlatGeobuf reader is closed"
    else
      let
        val totalFeats = ref 0
        val totalCoords = ref 0
        fun loop acc =
          case nextFeature r of
            NONE => List.rev acc
          | SOME f =>
              let
                val _ = totalFeats := !totalFeats + 1
                val _ = L.checkParts (lim, !totalFeats)
                val fc = case #geometry f of SOME g => G.coordCount g | NONE => 0
                val _ = totalCoords := !totalCoords + fc
                val _ = L.checkCoords (lim, !totalCoords)
              in
                loop (f :: acc)
              end
      in
        loop []
      end

  fun foldBbox (r as Reader {lim, src, total, hdr, indexOffset, featuresOffset, closed, ...})
               (queryBox : G.bbox) (f : feature * 'a -> 'a) (init : 'a) : 'a =
    let
      val _ = if !closed then failFmt "FlatGeobuf reader is closed" else ()
      val _ =
        if not (Real.isFinite (#minX queryBox) andalso Real.isFinite (#minY queryBox)
                andalso Real.isFinite (#maxX queryBox) andalso Real.isFinite (#maxY queryBox))
           orelse #minX queryBox > #maxX queryBox orelse #minY queryBox > #maxY queryBox
        then failGeom "invalid query bounding box in FlatGeobuf.queryBbox"
        else ()
    in
      if #indexNodeSize hdr = 0 orelse #featuresCount hdr <= IntInf.fromInt 0 then
        let
          fun scan (off, acc) =
            if off >= total then acc
            else
              let
                val (feat, nextOff) = readFeatureAt (lim, src, total, hdr, off)
                val matches =
                  case #geometry feat of
                    NONE => false
                  | SOME g =>
                      (case G.envelope g of
                         SOME eb => G.bboxIntersects (eb, queryBox)
                       | NONE => false)
              in
                scan (nextOff, if matches then f (feat, acc) else acc)
              end
        in
          scan (featuresOffset, init)
        end
      else
        let
          val nodeSz = #indexNodeSize hdr
          val fcntInt = IntInf.toInt (#featuresCount hdr)
          val bounds = computeLevelBounds (fcntInt, nodeSz)
          val numLevels = Vector.length bounds
          val totalNodes = treeTotalNodes bounds
          val visitedRef : unit IntMap.map ref = ref IntMap.empty
          val visitedCount = ref 0
          fun markNode (idx : int) =
            case IntMap.find (!visitedRef, idx) of
              SOME () => failFmt "FlatGeobuf R-tree contains cyclic or aliased node reference"
            | NONE =>
                let val nextV = !visitedCount + 1 in
                  if nextV > totalNodes then failFmt "FlatGeobuf R-tree traversal exceeded node count"
                  else (visitedCount := nextV; visitedRef := IntMap.insert (!visitedRef, idx, ()))
                end
          fun search (lvl : int, startIdx : int, count : int, acc : IntInf.int list) : IntInf.int list =
            let
              val (_, lvlEnd) = Vector.sub (bounds, lvl)
              val nRead = Int.min (count, lvlEnd - startIdx)
            in
              if nRead <= 0 then acc
              else
                let
                  val byteOff = indexOffset + IntInf.fromInt startIdx * IntInf.fromInt nodeItemBytes
                  val bytes = ByteSource.readExact (src, byteOff, nRead * nodeItemBytes)
                  val isLeaf = (lvl = numLevels - 1)
                  fun visit (i, a) =
                    if i >= nRead then a
                    else
                      let
                        val () = markNode (startIdx + i)
                        val (itemBox, itemOff) = decodeNodeItem (bytes, i * nodeItemBytes)
                      in
                        if G.bboxIntersects (itemBox, queryBox) then
                          if isLeaf then visit (i + 1, itemOff :: a)
                          else
                            let
                              val childIdx =
                                IntInf.toInt itemOff
                                handle Overflow => failFmt "FlatGeobuf R-tree child index overflow"
                              val (cStart, cEnd) = Vector.sub (bounds, lvl + 1)
                              val _ =
                                if childIdx < cStart orelse childIdx >= cEnd then
                                  failFmt "FlatGeobuf R-tree child index out of bounds"
                                else ()
                            in
                              visit (i + 1, search (lvl + 1, childIdx, nodeSz, a))
                            end
                        else visit (i + 1, a)
                      end
                in
                  visit (0, acc)
                end
            end
          val offsets = search (0, 0, 1, [])
          fun dedupSorted [] = []
            | dedupSorted [x] = [x]
            | dedupSorted (x :: (rest as y :: _)) =
                if x = y then dedupSorted rest else x :: dedupSorted rest
          val sortedOffs = dedupSorted (ListSort.sort IntInf.compare offsets)
        in
          List.foldl (fn (relOff, acc) =>
            let
              val absOff = featuresOffset + relOff
              val _ =
                if absOff < featuresOffset orelse absOff >= total then
                  failFmt "FlatGeobuf leaf feature offset out of bounds"
                else ()
              val (feat, _) = readFeatureAt (lim, src, total, hdr, absOff)
            in
              f (feat, acc)
            end) init sortedOffs
        end
    end

  fun queryBbox r bbox =
    List.rev (foldBbox r bbox (op ::) [])

  fun decodeWith opts bytes =
    let
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (Word8Vector.length bytes))
      val r = openReader opts (ByteSource.fromBytes bytes)
    in
      (let
         val hdr = readerHeader r
         val fs = readAllFeatures r
       in
         closeReader r;
         (hdr, fs)
       end
       handle ex => (closeReader r; raise ex))
    end

  fun decode bytes = decodeWith defaultReadOptions bytes

  fun readFileWith opts path =
    let
      val r = openFile opts path
    in
      (let
         val hdr = readerHeader r
         val fs = readAllFeatures r
       in
         closeReader r;
         (hdr, fs)
       end
       handle ex => (closeReader r; raise ex))
    end

  fun readFile path = readFileWith defaultReadOptions path
end
