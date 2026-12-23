(* Internal Protobuf v2/v3 wire-format codec over Leb128 and BinaryFloat
   for `lib/gis/io` (Osm and Mvt). Not exported from `lib/gis/io`. *)
structure GisProtoWire =
struct
  structure E = GisError
  structure L = GisLimits

  val wireVarint = 0
  val wireFixed64 = 1
  val wireBytes = 2
  val wireStartGroup = 3
  val wireEndGroup = 4
  val wireFixed32 = 5

  val twoPow32 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w32)
  val twoPow63 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w63)
  val twoPow64 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)

  type cursor = {
    vec : Word8Vector.vector,
    pos : int,
    endPos : int
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun fromVector (lim : L.limits) (v : Word8Vector.vector) : cursor =
    let
      val n = Word8Vector.length v
      val _ = L.checkInputBytes (lim, n)
    in
      {vec = v, pos = 0, endPos = n}
    end

  fun fromSlice (lim : L.limits) (sl : Word8VectorSlice.slice) : cursor =
    let
      val (v, startOff, len) = Word8VectorSlice.base sl
      val _ = L.checkInputBytes (lim, len)
    in
      {vec = v, pos = startOff, endPos = startOff + len}
    end

  fun remaining ({pos, endPos, ...} : cursor) : int = endPos - pos

  fun isEmpty (c : cursor) : bool = remaining c <= 0

  fun toSlice ({vec, pos, endPos} : cursor) : Word8VectorSlice.slice =
    Word8VectorSlice.slice (vec, pos, SOME (endPos - pos))

  (* Decode unsigned Protobuf varint capped at 10 bytes (64-bit). *)
  fun readVarint ({vec, pos, endPos} : cursor) : IntInf.int * cursor =
    let
      fun loop (i, shift, acc, count) =
        if count >= 10 then
          failFmt "Protobuf varint exceeds 10 bytes"
        else if i >= endPos then
          failFmt "truncated Protobuf varint"
        else
          let
            val b = Word8.toInt (Word8Vector.sub (vec, i))
            val low = IntInf.fromInt (b mod 128)
            val acc' = acc + IntInf.<< (low, shift)
          in
            if b < 128 then
              if count = 9 andalso b > 1 then
                failFmt "Protobuf 64-bit varint overflow"
              else
                (acc', {vec = vec, pos = i + 1, endPos = endPos})
            else
              loop (i + 1, shift + 0w7, acc', count + 1)
          end
    in
      loop (pos, 0w0, IntInf.fromInt 0, 0)
    end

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
    let
      val (u, c') = readVarint c
    in
      if u >= twoPow63 then (u - twoPow64, c') else (u, c')
    end

  val minI32Inf : IntInf.int = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w31))
  val maxI32Inf : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w31) - IntInf.fromInt 1

  fun readSigned32Int (c : cursor) : int * cursor =
    let
      val (s, c') = readSigned64 c
      val _ =
        if s < minI32Inf orelse s > maxI32Inf then
          failFmt "Protobuf int32 out of 32-bit range"
        else ()
      val n =
        IntInf.toInt s
        handle Overflow => failFmt "Protobuf int32 exceeds platform int range"
    in
      (n, c')
    end

  fun zigzagDecode (u : IntInf.int) : IntInf.int =
    if IntInf.rem (u, IntInf.fromInt 2) = IntInf.fromInt 0 then
      IntInf.quot (u, IntInf.fromInt 2)
    else
      ~(IntInf.quot (u + IntInf.fromInt 1, IntInf.fromInt 2))

  fun zigzagEncode (n : IntInf.int) : IntInf.int =
    if n >= IntInf.fromInt 0 then n * IntInf.fromInt 2
    else (~n) * IntInf.fromInt 2 - IntInf.fromInt 1

  fun readSint64 (c : cursor) : IntInf.int * cursor =
    let val (u, c') = readVarint c
    in (zigzagDecode u, c') end

  fun readSint32Int (c : cursor) : int * cursor =
    let
      val (s, c') = readSint64 c
      val n =
        IntInf.toInt s
        handle Overflow => failFmt "Protobuf sint32 exceeds platform int range"
    in
      (n, c')
    end

  fun readBool (c : cursor) : bool * cursor =
    let val (u, c') = readVarint c
    in (u <> IntInf.fromInt 0, c') end

  fun readTag (c : cursor) : (int * int * cursor) option =
    if isEmpty c then NONE
    else
      let
        val (tagVal, c') = readVarint c
        val _ =
          if tagVal <= IntInf.fromInt 0 orelse tagVal >= twoPow32 then
            failFmt "invalid Protobuf field tag"
          else ()
        val tagInt = IntInf.toInt tagVal
                     handle Overflow => failFmt "Protobuf field tag overflow"
        val wireType = tagInt mod 8
        val fieldNum = tagInt div 8
      in
        if fieldNum <= 0 then failFmt "Protobuf field number must be positive"
        else SOME (fieldNum, wireType, c')
      end

  fun readFixed32 ({vec, pos, endPos} : cursor) : Word32.word * cursor =
    if endPos - pos < 4 then failFmt "truncated Protobuf fixed32"
    else (Binary.getU32LE (vec, pos), {vec = vec, pos = pos + 4, endPos = endPos})

  fun readFixed64 ({vec, pos, endPos} : cursor) : Word64.word * cursor =
    if endPos - pos < 8 then failFmt "truncated Protobuf fixed64"
    else (Binary.getU64LEW (vec, pos), {vec = vec, pos = pos + 8, endPos = endPos})

  fun readFloat32 ({vec, pos, endPos} : cursor) : real * cursor =
    if endPos - pos < 4 then failFmt "truncated Protobuf float"
    else (BinaryFloat.getF32LE (vec, pos), {vec = vec, pos = pos + 4, endPos = endPos})

  fun readFloat64 ({vec, pos, endPos} : cursor) : real * cursor =
    if endPos - pos < 8 then failFmt "truncated Protobuf double"
    else (BinaryFloat.getF64LE (vec, pos), {vec = vec, pos = pos + 8, endPos = endPos})

  fun readSubCursor (lim : L.limits) (c : cursor) : cursor * cursor =
    let
      val (lenInf, {vec, pos, endPos}) = readVarint c
      val len =
        IntInf.toInt lenInf
        handle Overflow => failLim "Protobuf length-delimited field exceeds int range"
      val rem = endPos - pos
    in
      if len < 0 then failFmt "negative Protobuf length"
      else if len > #maxInputBytes lim then failLim "Protobuf field exceeds maxInputBytes"
      else if len > rem then failFmt "truncated Protobuf length-delimited field"
      else ({vec = vec, pos = pos, endPos = pos + len},
            {vec = vec, pos = pos + len, endPos = endPos})
    end

  fun readBytes (lim : L.limits) (c : cursor) : Word8Vector.vector * cursor =
    let
      val (sub, rest) = readSubCursor lim c
      val len = remaining sub
      val bytes = Word8VectorSlice.vector (Word8VectorSlice.slice (#vec sub, #pos sub, SOME len))
    in
      (bytes, rest)
    end

  fun readString (lim : L.limits) (c : cursor) : string * cursor =
    let
      val (sub, rest) = readSubCursor lim c
      val len = remaining sub
      val s = Byte.unpackStringVec (Word8VectorSlice.slice (#vec sub, #pos sub, SOME len))
    in
      (s, rest)
    end

  fun skipBytes ({vec, pos, endPos} : cursor, n : int) : cursor =
    if n < 0 then failFmt "negative skip length"
    else if endPos - pos < n then failFmt "truncated Protobuf field"
    else {vec = vec, pos = pos + n, endPos = endPos}

  fun skipField (lim : L.limits, depth : int, wireType : int, c : cursor) : cursor =
    let
      val _ = L.checkDepth (lim, depth)
    in
      if wireType = wireVarint then #2 (readVarint c)
      else if wireType = wireFixed64 then skipBytes (c, 8)
      else if wireType = wireBytes then #2 (readSubCursor lim c)
      else if wireType = wireFixed32 then skipBytes (c, 4)
      else if wireType = wireStartGroup then
        let
          fun skipGroup cur =
            case readTag cur of
              NONE => failFmt "unterminated Protobuf group"
            | SOME (_, wt, cur') =>
                if wt = wireEndGroup then cur'
                else skipGroup (skipField (lim, depth + 1, wt, cur'))
        in
          skipGroup c
        end
      else failFmt ("unsupported or unexpected Protobuf wire type: " ^ Int.toString wireType)
    end

  (* Read packed repeated unsigned varints with strict element cap. *)
  fun readPackedVarints (lim : L.limits, maxCount : int, c : cursor) : IntInf.int list * cursor =
    let
      val (sub, rest) = readSubCursor lim c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if count >= maxCount then failLim "Protobuf packed field count exceeds limit"
        else
          let val (v, cur') = readVarint cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  fun readPackedU32Ints (lim : L.limits, maxCount : int, c : cursor) : int list * cursor =
    let
      val (sub, rest) = readSubCursor lim c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if count >= maxCount then failLim "Protobuf packed uint32 count exceeds limit"
        else
          let val (v, cur') = readVarintInt cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  fun readPackedSignedInts (lim : L.limits, maxCount : int, c : cursor) : int list * cursor =
    let
      val (sub, rest) = readSubCursor lim c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if count >= maxCount then failLim "Protobuf packed int32 count exceeds limit"
        else
          let val (v, cur') = readSigned32Int cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  fun readPackedSints (lim : L.limits, maxCount : int, c : cursor) : IntInf.int list * cursor =
    let
      val (sub, rest) = readSubCursor lim c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if count >= maxCount then failLim "Protobuf packed sint count exceeds limit"
        else
          let val (v, cur') = readSint64 cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  fun readPackedBools (lim : L.limits, maxCount : int, c : cursor) : bool list * cursor =
    let
      val (sub, rest) = readSubCursor lim c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if count >= maxCount then failLim "Protobuf packed bool count exceeds limit"
        else
          let val (v, cur') = readBool cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  (* ---- Encoding helpers ---- *)

  fun writeVarint (buf : ByteBuf.t, u : IntInf.int) : unit =
    if u < IntInf.fromInt 0 orelse u >= twoPow64 then
      failFmt "Protobuf unsigned varint out of 64-bit range"
    else
      Leb128.pushUnsigned (buf, u)

  fun writeVarintInt (buf : ByteBuf.t, n : int) : unit =
    if n >= 0 then Leb128.pushUnsigned (buf, IntInf.fromInt n)
    else Leb128.pushUnsigned (buf, IntInf.fromInt n + twoPow64)

  fun writeSigned64 (buf : ByteBuf.t, n : IntInf.int) : unit =
    if n >= IntInf.fromInt 0 then writeVarint (buf, n)
    else writeVarint (buf, n + twoPow64)

  fun writeSint64 (buf : ByteBuf.t, n : IntInf.int) : unit =
    writeVarint (buf, zigzagEncode n)

  fun writeTag (buf : ByteBuf.t, fieldNum : int, wireType : int) : unit =
    Leb128.pushUnsigned (buf, IntInf.fromInt (fieldNum * 8 + wireType))

  fun writeFieldVarint (buf : ByteBuf.t, fieldNum : int, u : IntInf.int) : unit =
    (writeTag (buf, fieldNum, wireVarint); writeVarint (buf, u))

  fun writeFieldInt (buf : ByteBuf.t, fieldNum : int, n : int) : unit =
    (writeTag (buf, fieldNum, wireVarint); writeVarintInt (buf, n))

  fun writeFieldSigned64 (buf : ByteBuf.t, fieldNum : int, n : IntInf.int) : unit =
    (writeTag (buf, fieldNum, wireVarint); writeSigned64 (buf, n))

  fun writeFieldSint64 (buf : ByteBuf.t, fieldNum : int, n : IntInf.int) : unit =
    (writeTag (buf, fieldNum, wireVarint); writeSint64 (buf, n))

  fun writeFieldBool (buf : ByteBuf.t, fieldNum : int, b : bool) : unit =
    (writeTag (buf, fieldNum, wireVarint);
     ByteBuf.pushIntByte (buf, if b then 1 else 0))

  fun writeFieldFloat32 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
    (writeTag (buf, fieldNum, wireFixed32); ByteBuf.pushF32LE (buf, r))

  fun writeFieldFloat64 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
    (writeTag (buf, fieldNum, wireFixed64); ByteBuf.pushF64LE (buf, r))

  fun writeFieldFixed32 (buf : ByteBuf.t, fieldNum : int, w : Word32.word) : unit =
    (writeTag (buf, fieldNum, wireFixed32); ByteBuf.pushU32LE (buf, w))

  fun writeFieldFixed64 (buf : ByteBuf.t, fieldNum : int, w : Word64.word) : unit =
    (writeTag (buf, fieldNum, wireFixed64); ByteBuf.pushU64LEW (buf, w))

  fun writeFieldBytes (buf : ByteBuf.t, fieldNum : int, v : Word8Vector.vector) : unit =
    (writeTag (buf, fieldNum, wireBytes);
     Leb128.pushUnsigned (buf, IntInf.fromInt (Word8Vector.length v));
     ByteBuf.pushBytes (buf, v))

  fun writeFieldString (buf : ByteBuf.t, fieldNum : int, s : string) : unit =
    (writeTag (buf, fieldNum, wireBytes);
     Leb128.pushUnsigned (buf, IntInf.fromInt (String.size s));
     ByteBuf.pushString (buf, s))

  fun writeFieldBuf (buf : ByteBuf.t, fieldNum : int, sub : ByteBuf.t) : unit =
    (writeTag (buf, fieldNum, wireBytes);
     Leb128.pushUnsigned (buf, IntInf.fromInt (ByteBuf.length sub));
     ByteBuf.pushSlice (buf, ByteBuf.toSlice sub))
end
