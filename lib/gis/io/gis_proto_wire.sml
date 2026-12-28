(* Internal Protobuf v2/v3 wire-format adapter delegating to `ProtoWire`
   (`lib/protobuf`) for `lib/gis/io` (`Osm` and `Mvt`). Not exported. *)
structure GisProtoWire =
struct
  structure E = GisError
  structure L = GisLimits
  structure P = ProtoWire

  val wireVarint = P.Varint
  val wireFixed64 = P.Fixed64
  val wireBytes = P.Bytes
  val wireStartGroup = P.StartGroup
  val wireEndGroup = P.EndGroup
  val wireFixed32 = P.Fixed32

  val zero : IntInf.int = IntInf.fromInt 0
  val twoPow63 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w63)
  val twoPow64 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)
  val minI32Inf : IntInf.int = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w31))
  val maxI32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w31), IntInf.fromInt 1)
  val maxU32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)
  val minI64Inf : IntInf.int = IntInf.~ twoPow63
  val maxI64Inf : IntInf.int = IntInf.- (twoPow63, IntInf.fromInt 1)

  type cursor = P.cursor

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun mapProtoErr (P.Error {code = P.LimitExceeded, message}) = failLim message
    | mapProtoErr (P.Error {message, ...}) = failFmt message
    | mapProtoErr ex = raise ex

  fun toProtoLimits (lim : L.limits, maxRepeated : int) : P.limits = {
    maxBytes = #maxInputBytes lim,
    maxDepth = #maxNestingDepth lim,
    maxFieldBytes = #maxInputBytes lim,
    maxRepeated = Int.max (1, maxRepeated),
    allowGroups = false
  }

  fun fromVector (lim : L.limits) (v : Word8Vector.vector) : cursor =
    (L.validate lim;
     P.fromVector (toProtoLimits (lim, #maxCoords lim)) v
     handle ex => mapProtoErr ex)

  fun fromSlice (lim : L.limits) (sl : Word8VectorSlice.slice) : cursor =
    (L.validate lim;
     P.fromSlice (toProtoLimits (lim, #maxCoords lim)) sl
     handle ex => mapProtoErr ex)

  fun remaining (c : cursor) : int = P.remaining c
  fun isEmpty (c : cursor) : bool = P.isEmpty c

  fun readVarint (c : cursor) : IntInf.int * cursor =
    P.readVarint c handle ex => mapProtoErr ex

  fun readVarintInt (c : cursor) : int * cursor =
    let
      val (u, c') = readVarint c
      val n =
        IntInf.toInt u
        handle Overflow => failFmt "Protobuf integer exceeds platform int range"
    in
      (n, c')
    end

  fun readSigned64 (c : cursor) : IntInf.int * cursor =
    P.readSigned64 c handle ex => mapProtoErr ex

  fun readSigned32Int (c : cursor) : int * cursor =
    let
      val (s, c') = P.readSigned32 c handle ex => mapProtoErr ex
      val n =
        Int32.toInt s
        handle Overflow => failFmt "Protobuf int32 exceeds platform int range"
    in
      (n, c')
    end

  fun zigzagDecode (u : IntInf.int) : IntInf.int = P.zigzagDecode u
  fun zigzagEncode (n : IntInf.int) : IntInf.int = P.zigzagEncode n

  fun readSint64 (c : cursor) : IntInf.int * cursor =
    P.readSint64 c handle ex => mapProtoErr ex

  fun readBool (c : cursor) : bool * cursor =
    P.readBool c handle ex => mapProtoErr ex

  fun readTag (lim : L.limits) (c : cursor) : (int * P.wire_type * cursor) option =
    (case P.readTag (toProtoLimits (lim, 1)) c of
       NONE => NONE
     | SOME (fieldNum, wt, c') =>
         let
           val fnInt =
             IntInf.toInt fieldNum
             handle Overflow => failFmt "Protobuf field number exceeds platform int range"
         in
           SOME (fnInt, wt, c')
         end)
    handle ex => mapProtoErr ex

  fun readFixed32 (c : cursor) : Word32.word * cursor =
    P.readFixed32 c handle ex => mapProtoErr ex

  fun readFixed64 (c : cursor) : Word64.word * cursor =
    P.readFixed64 c handle ex => mapProtoErr ex

  fun readFloat32 (c : cursor) : real * cursor =
    P.readFloat32 c handle ex => mapProtoErr ex

  fun readFloat64 (c : cursor) : real * cursor =
    P.readFloat64 c handle ex => mapProtoErr ex

  fun readSubCursor (lim : L.limits) (c : cursor) : cursor * cursor =
    let
      val plim = toProtoLimits (lim, 1)
      val (sl, rest) = P.readBytesSlice plim c handle ex => mapProtoErr ex
      val sub = P.fromSlice plim sl handle ex => mapProtoErr ex
    in
      (sub, rest)
    end

  fun readBytes (lim : L.limits) (c : cursor) : Word8Vector.vector * cursor =
    let
      val (sl, rest) = P.readBytesSlice (toProtoLimits (lim, 1)) c handle ex => mapProtoErr ex
    in
      (Word8VectorSlice.vector sl, rest)
    end

  fun readString (lim : L.limits) (c : cursor) : string * cursor =
    P.readString (toProtoLimits (lim, 1)) c handle ex => mapProtoErr ex

  fun skipField (lim : L.limits, depth : int, wt : P.wire_type, c : cursor) : cursor =
    P.skipField (toProtoLimits (lim, 1), depth, wt, c) handle ex => mapProtoErr ex

  fun readPackedU32Ints (lim : L.limits, maxCount : int, c : cursor) : int list * cursor =
    let
      val (vec, rest) = P.readPackedVarints (toProtoLimits (lim, maxCount)) c handle ex => mapProtoErr ex
      val xs = Vector.foldr (fn (u, acc) =>
        let
          val _ =
            if IntInf.< (u, zero) orelse IntInf.> (u, maxU32Inf) then
              failFmt "Protobuf uint32 out of 32-bit range"
            else ()
          val n =
            IntInf.toInt u
            handle Overflow => failFmt "Protobuf uint32 exceeds platform int range"
        in
          n :: acc
        end) [] vec
    in
      (xs, rest)
    end

  fun readPackedSignedInts (lim : L.limits, maxCount : int, c : cursor) : int list * cursor =
    let
      val (vec, rest) = P.readPackedVarints (toProtoLimits (lim, maxCount)) c handle ex => mapProtoErr ex
      val xs = Vector.foldr (fn (u, acc) =>
        let
          val s = if IntInf.>= (u, twoPow63) then IntInf.- (u, twoPow64) else u
          val _ =
            if IntInf.< (s, minI32Inf) orelse IntInf.> (s, maxI32Inf) then
              failFmt "Protobuf int32 out of 32-bit range"
            else ()
          val n =
            IntInf.toInt s
            handle Overflow => failFmt "Protobuf int32 exceeds platform int range"
        in
          n :: acc
        end) [] vec
    in
      (xs, rest)
    end

  fun readPackedSints (lim : L.limits, maxCount : int, c : cursor) : IntInf.int list * cursor =
    let
      val (vec, rest) = P.readPackedVarints (toProtoLimits (lim, maxCount)) c handle ex => mapProtoErr ex
    in
      (Vector.foldr (fn (u, acc) => P.zigzagDecode u :: acc) [] vec, rest)
    end

  fun readPackedBools (lim : L.limits, maxCount : int, c : cursor) : bool list * cursor =
    let
      val (vec, rest) = P.readPackedVarints (toProtoLimits (lim, maxCount)) c handle ex => mapProtoErr ex
    in
      (Vector.foldr (fn (u, acc) => (u <> zero) :: acc) [] vec, rest)
    end

  (* ---- Encoding helpers delegating to ProtoWire ---- *)

  fun writeVarint (buf : ByteBuf.t, u : IntInf.int) : unit =
    P.pushVarint (buf, u) handle ex => mapProtoErr ex

  fun writeVarintInt (buf : ByteBuf.t, n : int) : unit =
    let
      val u = if n >= 0 then IntInf.fromInt n else IntInf.+ (IntInf.fromInt n, twoPow64)
    in
      writeVarint (buf, u)
    end

  fun writeSigned64 (buf : ByteBuf.t, n : IntInf.int) : unit =
    if IntInf.< (n, minI64Inf) orelse IntInf.> (n, maxI64Inf) then
      failFmt "Protobuf int64 out of 64-bit signed range"
    else
      let
        val u = if IntInf.>= (n, zero) then n else IntInf.+ (n, twoPow64)
      in
        writeVarint (buf, u)
      end

  fun writeSint64 (buf : ByteBuf.t, n : IntInf.int) : unit =
    writeVarint (buf, P.zigzagEncode n)

  fun writeFieldVarint (buf : ByteBuf.t, fieldNum : int, u : IntInf.int) : unit =
    P.pushFieldVarint (buf, IntInf.fromInt fieldNum, u) handle ex => mapProtoErr ex

  fun writeFieldInt (buf : ByteBuf.t, fieldNum : int, n : int) : unit =
    (P.pushTag (buf, IntInf.fromInt fieldNum, P.Varint) handle ex => mapProtoErr ex;
     writeVarintInt (buf, n))

  fun writeFieldSigned64 (buf : ByteBuf.t, fieldNum : int, n : IntInf.int) : unit =
    (P.pushTag (buf, IntInf.fromInt fieldNum, P.Varint) handle ex => mapProtoErr ex;
     writeSigned64 (buf, n))

  fun writeFieldSint64 (buf : ByteBuf.t, fieldNum : int, n : IntInf.int) : unit =
    P.pushFieldSint64 (buf, IntInf.fromInt fieldNum, n) handle ex => mapProtoErr ex

  fun writeFieldBool (buf : ByteBuf.t, fieldNum : int, b : bool) : unit =
    P.pushFieldBool (buf, IntInf.fromInt fieldNum, b) handle ex => mapProtoErr ex

  fun writeFieldFloat32 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
    P.pushFieldFloat32 (buf, IntInf.fromInt fieldNum, r) handle ex => mapProtoErr ex

  fun writeFieldFloat64 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
    P.pushFieldFloat64 (buf, IntInf.fromInt fieldNum, r) handle ex => mapProtoErr ex

  fun writeFieldFixed32 (buf : ByteBuf.t, fieldNum : int, w : Word32.word) : unit =
    P.pushFieldFixed32 (buf, IntInf.fromInt fieldNum, w) handle ex => mapProtoErr ex

  fun writeFieldFixed64 (buf : ByteBuf.t, fieldNum : int, w : Word64.word) : unit =
    P.pushFieldFixed64 (buf, IntInf.fromInt fieldNum, w) handle ex => mapProtoErr ex

  fun writeFieldBytes (buf : ByteBuf.t, fieldNum : int, v : Word8Vector.vector) : unit =
    P.pushFieldBytes (buf, IntInf.fromInt fieldNum, v) handle ex => mapProtoErr ex

  fun writeFieldString (buf : ByteBuf.t, fieldNum : int, s : string) : unit =
    P.pushFieldString (buf, IntInf.fromInt fieldNum, s) handle ex => mapProtoErr ex

  fun writeFieldBuf (buf : ByteBuf.t, fieldNum : int, sub : ByteBuf.t) : unit =
    (P.pushTag (buf, IntInf.fromInt fieldNum, P.Bytes) handle ex => mapProtoErr ex;
     writeVarint (buf, IntInf.fromInt (ByteBuf.length sub));
     ByteBuf.pushSlice (buf, ByteBuf.toSlice sub))
end
