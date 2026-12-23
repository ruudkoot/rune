(* Internal bounded Protobuf v2/v3 wire-format codec over Leb128, BinaryFloat,
   ByteBuf, and ByteSource for `lib/nn/onnx`. Not exported from `lib/nn/onnx`. *)
structure NnProtoWire =
struct
  structure E = NnError
  structure L = NnLimits

  val wireVarint = 0
  val wireFixed64 = 1
  val wireBytes = 2
  val wireStartGroup = 3
  val wireEndGroup = 4
  val wireFixed32 = 5

  val twoPow32 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w32)
  val twoPow63 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w63)
  val twoPow64 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)

  val minI32Inf : IntInf.int = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w31))
  val maxI32Inf : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w31) - IntInf.fromInt 1

  val maxPlatformInt : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun failFmt (opName : string, msg : string) : 'a =
    E.formatError (opName, msg)

  fun failLim (opName : string, msg : string) : 'a =
    E.limitError (opName, msg)

  fun checkDepth (lim : L.limits, depth : int) : unit =
    if depth < 0 then
      failFmt ("NnProtoWire", "negative protobuf nesting depth")
    else if depth > #maxProtoDepth lim then
      failLim ("NnProtoWire",
        "protobuf nesting depth " ^ Int.toString depth
        ^ " exceeds maxProtoDepth " ^ Int.toString (#maxProtoDepth lim))
    else ()

  fun checkWireType (wireType : int) : unit =
    if wireType = wireStartGroup orelse wireType = wireEndGroup then
      failFmt ("NnProtoWire", "Protobuf group wire types (3/4) are not supported")
    else if wireType <> wireVarint
         andalso wireType <> wireFixed64
         andalso wireType <> wireBytes
         andalso wireType <> wireFixed32 then
      failFmt ("NnProtoWire", "unsupported Protobuf wire type: " ^ Int.toString wireType)
    else ()

  fun checkIntRange (opName : string, n : IntInf.int, maxCap : IntInf.int) : int =
    if IntInf.< (n, IntInf.fromInt 0) then
      failFmt (opName, "negative Protobuf length")
    else if IntInf.> (n, maxCap) then
      failLim (opName,
        "Protobuf length " ^ IntInf.toString n ^ " exceeds limit " ^ IntInf.toString maxCap)
    else if IntInf.> (n, maxPlatformInt) then
      failLim (opName, "Protobuf length exceeds platform int range")
    else
      IntInf.toInt n

  (* ======================================================================== *)
  (* In-memory vector cursor                                                   *)
  (* ======================================================================== *)

  type cursor = {
    vec : Word8Vector.vector,
    pos : int,
    endPos : int
  }

  fun fromVector (v : Word8Vector.vector) : cursor =
    {vec = v, pos = 0, endPos = Word8Vector.length v}

  fun fromSlice (sl : Word8VectorSlice.slice) : cursor =
    let
      val (v, startOff, len) = Word8VectorSlice.base sl
    in
      {vec = v, pos = startOff, endPos = startOff + len}
    end

  fun remaining ({pos, endPos, ...} : cursor) : int = endPos - pos

  fun isEmpty (c : cursor) : bool = remaining c <= 0

  fun readVarint ({vec, pos, endPos} : cursor) : IntInf.int * cursor =
    let
      fun loop (i, shift, acc, count) =
        if count >= 10 then
          failFmt ("NnProtoWire.readVarint", "Protobuf varint exceeds 10 bytes")
        else if i >= endPos then
          failFmt ("NnProtoWire.readVarint", "truncated Protobuf varint")
        else
          let
            val b = Word8.toInt (Word8Vector.sub (vec, i))
            val low = IntInf.fromInt (b mod 128)
            val acc' = acc + IntInf.<< (low, shift)
          in
            if b < 128 then
              if count = 9 andalso b > 1 then
                failFmt ("NnProtoWire.readVarint", "Protobuf 64-bit varint overflow")
              else
                (acc', {vec = vec, pos = i + 1, endPos = endPos})
            else
              loop (i + 1, shift + 0w7, acc', count + 1)
          end
    in
      loop (pos, 0w0, IntInf.fromInt 0, 0)
    end

  fun readSigned64 (c : cursor) : IntInf.int * cursor =
    let
      val (u, c') = readVarint c
    in
      if u >= twoPow63 then (u - twoPow64, c') else (u, c')
    end

  fun readSigned32Int (c : cursor) : int * cursor =
    let
      val (s, c') = readSigned64 c
      val () =
        if s < minI32Inf orelse s > maxI32Inf then
          failFmt ("NnProtoWire.readSigned32Int", "Protobuf int32 out of 32-bit range")
        else ()
      val n =
        IntInf.toInt s
        handle Overflow => failFmt ("NnProtoWire.readSigned32Int", "Protobuf int32 exceeds platform int range")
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
        val () =
          if tagVal <= IntInf.fromInt 0 orelse tagVal >= twoPow32 then
            failFmt ("NnProtoWire.readTag", "invalid Protobuf field tag")
          else ()
        val tagInt =
          IntInf.toInt tagVal
          handle Overflow => failFmt ("NnProtoWire.readTag", "Protobuf field tag overflow")
        val wireType = tagInt mod 8
        val fieldNum = tagInt div 8
        val () =
          if fieldNum <= 0 then
            failFmt ("NnProtoWire.readTag", "Protobuf field number must be positive")
          else
            checkWireType wireType
      in
        SOME (fieldNum, wireType, c')
      end

  fun readFixed32 ({vec, pos, endPos} : cursor) : Word32.word * cursor =
    if endPos - pos < 4 then
      failFmt ("NnProtoWire.readFixed32", "truncated Protobuf fixed32")
    else
      (Binary.getU32LE (vec, pos), {vec = vec, pos = pos + 4, endPos = endPos})

  fun readFixed64 ({vec, pos, endPos} : cursor) : Word64.word * cursor =
    if endPos - pos < 8 then
      failFmt ("NnProtoWire.readFixed64", "truncated Protobuf fixed64")
    else
      (Binary.getU64LEW (vec, pos), {vec = vec, pos = pos + 8, endPos = endPos})

  fun readFloat32 ({vec, pos, endPos} : cursor) : real * cursor =
    if endPos - pos < 4 then
      failFmt ("NnProtoWire.readFloat32", "truncated Protobuf float")
    else
      (BinaryFloat.getF32LE (vec, pos), {vec = vec, pos = pos + 4, endPos = endPos})

  fun readFloat64 ({vec, pos, endPos} : cursor) : real * cursor =
    if endPos - pos < 8 then
      failFmt ("NnProtoWire.readFloat64", "truncated Protobuf double")
    else
      (BinaryFloat.getF64LE (vec, pos), {vec = vec, pos = pos + 8, endPos = endPos})

  fun readSubCursorBounded (maxBytes : IntInf.int) (c : cursor) : cursor * cursor =
    let
      val (lenInf, {vec, pos, endPos}) = readVarint c
      val len = checkIntRange ("NnProtoWire.readSubCursor", lenInf, maxBytes)
      val rem = endPos - pos
    in
      if len > rem then
        failFmt ("NnProtoWire.readSubCursor", "truncated Protobuf length-delimited field")
      else
        ({vec = vec, pos = pos, endPos = pos + len},
         {vec = vec, pos = pos + len, endPos = endPos})
    end

  fun readBytesBounded (maxBytes : IntInf.int) (c : cursor) : Word8Vector.vector * cursor =
    let
      val (sub, rest) = readSubCursorBounded maxBytes c
      val len = remaining sub
      val bytes = Word8VectorSlice.vector (Word8VectorSlice.slice (#vec sub, #pos sub, SOME len))
    in
      (bytes, rest)
    end

  fun readString (lim : L.limits) (c : cursor) : string * cursor =
    let
      val (sub, rest) = readSubCursorBounded (IntInf.fromInt (#maxStringBytes lim)) c
      val len = remaining sub
      val s = Byte.unpackStringVec (Word8VectorSlice.slice (#vec sub, #pos sub, SOME len))
    in
      (s, rest)
    end

  fun skipBytes ({vec, pos, endPos} : cursor, n : int) : cursor =
    if n < 0 then failFmt ("NnProtoWire.skipBytes", "negative skip length")
    else if endPos - pos < n then failFmt ("NnProtoWire.skipBytes", "truncated Protobuf field")
    else {vec = vec, pos = pos + n, endPos = endPos}

  fun skipField (lim : L.limits, depth : int, wireType : int, c : cursor) : cursor =
    let
      val () = checkDepth (lim, depth)
      val () = checkWireType wireType
    in
      if wireType = wireVarint then #2 (readVarint c)
      else if wireType = wireFixed64 then skipBytes (c, 8)
      else if wireType = wireBytes then
        let
          val (lenInf, {vec, pos, endPos}) = readVarint c
          val rem = IntInf.fromInt (endPos - pos)
        in
          if IntInf.< (lenInf, IntInf.fromInt 0) then
            failFmt ("NnProtoWire.skipField", "negative Protobuf length")
          else if IntInf.> (lenInf, rem) then
            failFmt ("NnProtoWire.skipField", "truncated Protobuf length-delimited field")
          else
            {vec = vec, pos = pos + IntInf.toInt lenInf, endPos = endPos}
        end
      else skipBytes (c, 4)
    end

  fun readPackedFloat32 (lim : L.limits, c : cursor) : real list * cursor =
    let
      val maxBytes =
        IntInf.min (#maxTensorBytes lim, IntInf.* (#maxElements lim, IntInf.fromInt 4))
      val (sub, rest) = readSubCursorBounded maxBytes c
      val len = remaining sub
      val () =
        if len mod 4 <> 0 then
          failFmt ("NnProtoWire.readPackedFloat32", "packed float length not divisible by 4")
        else ()
      fun loop (cur, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else
          let val (v, cur') = readFloat32 cur
          in loop (cur', v :: acc) end
    in
      loop (sub, [])
    end

  fun readPackedFloat64 (lim : L.limits, c : cursor) : real list * cursor =
    let
      val maxBytes =
        IntInf.min (#maxTensorBytes lim, IntInf.* (#maxElements lim, IntInf.fromInt 8))
      val (sub, rest) = readSubCursorBounded maxBytes c
      val len = remaining sub
      val () =
        if len mod 8 <> 0 then
          failFmt ("NnProtoWire.readPackedFloat64", "packed double length not divisible by 8")
        else ()
      fun loop (cur, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else
          let val (v, cur') = readFloat64 cur
          in loop (cur', v :: acc) end
    in
      loop (sub, [])
    end

  fun readPackedSigned32 (lim : L.limits, c : cursor) : int list * cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (#maxElements lim, IntInf.fromInt 10))
      val (sub, rest) = readSubCursorBounded maxBytes c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if IntInf.>= (IntInf.fromInt count, #maxElements lim) then
          failLim ("NnProtoWire.readPackedSigned32", "packed int32 count exceeds maxElements")
        else
          let val (v, cur') = readSigned32Int cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  fun readPackedSigned64 (lim : L.limits, c : cursor) : IntInf.int list * cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (#maxElements lim, IntInf.fromInt 10))
      val (sub, rest) = readSubCursorBounded maxBytes c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if IntInf.>= (IntInf.fromInt count, #maxElements lim) then
          failLim ("NnProtoWire.readPackedSigned64", "packed int64 count exceeds maxElements")
        else
          let val (v, cur') = readSigned64 cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  fun readPackedUnsigned64 (lim : L.limits, c : cursor) : IntInf.int list * cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (#maxElements lim, IntInf.fromInt 10))
      val (sub, rest) = readSubCursorBounded maxBytes c
      fun loop (cur, count, acc) =
        if isEmpty cur then (List.rev acc, rest)
        else if IntInf.>= (IntInf.fromInt count, #maxElements lim) then
          failLim ("NnProtoWire.readPackedUnsigned64", "packed uint64 count exceeds maxElements")
        else
          let val (v, cur') = readVarint cur
          in loop (cur', count + 1, v :: acc) end
    in
      loop (sub, 0, [])
    end

  (* ======================================================================== *)
  (* Bounded streaming cursor over ByteSource.source                           *)
  (* Uses a tiny 4 KiB read-ahead chunk and jumps past skipped fields in O(1) *)
  (* without loading payload bytes into heap memory.                           *)
  (* ======================================================================== *)

  val streamChunkSize = 4096

  type stream_cursor = {
    src : ByteSource.source,
    pos : IntInf.int,
    endPos : IntInf.int,
    bufBase : IntInf.int,
    buf : Word8Vector.vector
  }

  fun streamFromSource (src : ByteSource.source) : stream_cursor =
    {
      src = src,
      pos = IntInf.fromInt 0,
      endPos = ByteSource.size src,
      bufBase = IntInf.fromInt 0,
      buf = Word8Vector.fromList []
    }

  fun streamPos ({pos, ...} : stream_cursor) : IntInf.int = pos

  fun streamEndPos ({endPos, ...} : stream_cursor) : IntInf.int = endPos

  fun streamRemaining ({pos, endPos, ...} : stream_cursor) : IntInf.int =
    IntInf.- (endPos, pos)

  fun streamIsEmpty (sc : stream_cursor) : bool =
    IntInf.<= (streamRemaining sc, IntInf.fromInt 0)

  fun streamSeek (sc : stream_cursor, newPos : IntInf.int) : stream_cursor =
    let
      val endPos = #endPos sc
      val () =
        if IntInf.< (newPos, #pos sc) orelse IntInf.> (newPos, endPos) then
          failFmt ("NnProtoWire.streamSeek", "invalid stream seek position")
        else ()
    in
      {
        src = #src sc,
        pos = newPos,
        endPos = endPos,
        bufBase = #bufBase sc,
        buf = #buf sc
      }
    end

  fun streamEnsureByte (sc as {src, pos, endPos, bufBase, buf} : stream_cursor)
    : Word8.word * stream_cursor =
    if IntInf.>= (pos, endPos) then
      failFmt ("NnProtoWire.streamReadByte", "unexpected end of Protobuf stream")
    else
      let
        val bufLen = IntInf.fromInt (Word8Vector.length buf)
        val bufEnd = IntInf.+ (bufBase, bufLen)
      in
        if IntInf.>= (pos, bufBase) andalso IntInf.< (pos, bufEnd) then
          let
            val idx = IntInf.toInt (IntInf.- (pos, bufBase))
            val b = Word8Vector.sub (buf, idx)
          in
            (b, {src = src, pos = IntInf.+ (pos, IntInf.fromInt 1), endPos = endPos,
                 bufBase = bufBase, buf = buf})
          end
        else
          let
            val rem = IntInf.- (endPos, pos)
            val want =
              if IntInf.< (rem, IntInf.fromInt streamChunkSize) then IntInf.toInt rem
              else streamChunkSize
            val chunk =
              ByteSource.readAt (src, pos, want)
              handle IO.Io {cause, ...} =>
                E.ioError ("NnProtoWire.streamReadByte", "failed reading stream: " ^ exnMessage cause)
            val got = Word8Vector.length chunk
            val () =
              if got <= 0 then
                failFmt ("NnProtoWire.streamReadByte", "truncated Protobuf stream")
              else ()
            val b = Word8Vector.sub (chunk, 0)
          in
            (b, {src = src, pos = IntInf.+ (pos, IntInf.fromInt 1), endPos = endPos,
                 bufBase = pos, buf = chunk})
          end
      end

  fun streamReadExact (sc as {src, pos, endPos, bufBase, buf} : stream_cursor, n : int)
    : Word8Vector.vector * stream_cursor =
    if n < 0 then failFmt ("NnProtoWire.streamReadExact", "negative read length")
    else if n = 0 then (Word8Vector.fromList [], sc)
    else
      let
        val nInf = IntInf.fromInt n
        val () =
          if IntInf.> (nInf, IntInf.- (endPos, pos)) then
            failFmt ("NnProtoWire.streamReadExact", "truncated Protobuf stream field")
          else ()
        val bufLen = IntInf.fromInt (Word8Vector.length buf)
        val bufEnd = IntInf.+ (bufBase, bufLen)
      in
        if IntInf.>= (pos, bufBase) andalso IntInf.<= (IntInf.+ (pos, nInf), bufEnd) then
          let
            val idx = IntInf.toInt (IntInf.- (pos, bufBase))
            val slice = Word8VectorSlice.vector (Word8VectorSlice.slice (buf, idx, SOME n))
          in
            (slice, {src = src, pos = IntInf.+ (pos, nInf), endPos = endPos,
                     bufBase = bufBase, buf = buf})
          end
        else
          let
            val vec =
              ByteSource.readExact (src, pos, n)
              handle IO.Io _ =>
                failFmt ("NnProtoWire.streamReadExact", "truncated Protobuf stream field")
          in
            (vec, {src = src, pos = IntInf.+ (pos, nInf), endPos = endPos,
                   bufBase = bufBase, buf = buf})
          end
      end

  fun streamReadVarint (sc : stream_cursor) : IntInf.int * stream_cursor =
    let
      fun loop (cur, shift, acc, count) =
        if count >= 10 then
          failFmt ("NnProtoWire.streamReadVarint", "Protobuf varint exceeds 10 bytes")
        else if streamIsEmpty cur then
          failFmt ("NnProtoWire.streamReadVarint", "truncated Protobuf varint")
        else
          let
            val (bw, cur') = streamEnsureByte cur
            val b = Word8.toInt bw
            val low = IntInf.fromInt (b mod 128)
            val acc' = acc + IntInf.<< (low, shift)
          in
            if b < 128 then
              if count = 9 andalso b > 1 then
                failFmt ("NnProtoWire.streamReadVarint", "Protobuf 64-bit varint overflow")
              else
                (acc', cur')
            else
              loop (cur', shift + 0w7, acc', count + 1)
          end
    in
      loop (sc, 0w0, IntInf.fromInt 0, 0)
    end

  fun streamReadSigned64 (sc : stream_cursor) : IntInf.int * stream_cursor =
    let val (u, sc') = streamReadVarint sc
    in if u >= twoPow63 then (u - twoPow64, sc') else (u, sc') end

  fun streamReadSigned32Int (sc : stream_cursor) : int * stream_cursor =
    let
      val (s, sc') = streamReadSigned64 sc
      val () =
        if s < minI32Inf orelse s > maxI32Inf then
          failFmt ("NnProtoWire.streamReadSigned32Int", "Protobuf int32 out of 32-bit range")
        else ()
      val n =
        IntInf.toInt s
        handle Overflow => failFmt ("NnProtoWire.streamReadSigned32Int", "Protobuf int32 exceeds platform int range")
    in
      (n, sc')
    end

  fun streamReadTag (sc : stream_cursor) : (int * int * stream_cursor) option =
    if streamIsEmpty sc then NONE
    else
      let
        val (tagVal, sc') = streamReadVarint sc
        val () =
          if tagVal <= IntInf.fromInt 0 orelse tagVal >= twoPow32 then
            failFmt ("NnProtoWire.streamReadTag", "invalid Protobuf field tag")
          else ()
        val tagInt =
          IntInf.toInt tagVal
          handle Overflow => failFmt ("NnProtoWire.streamReadTag", "Protobuf field tag overflow")
        val wireType = tagInt mod 8
        val fieldNum = tagInt div 8
        val () =
          if fieldNum <= 0 then
            failFmt ("NnProtoWire.streamReadTag", "Protobuf field number must be positive")
          else
            checkWireType wireType
      in
        SOME (fieldNum, wireType, sc')
      end

  fun streamReadFixed32 (sc : stream_cursor) : Word32.word * stream_cursor =
    let val (v, sc') = streamReadExact (sc, 4)
    in (Binary.getU32LE (v, 0), sc') end

  fun streamReadFixed64 (sc : stream_cursor) : Word64.word * stream_cursor =
    let val (v, sc') = streamReadExact (sc, 8)
    in (Binary.getU64LEW (v, 0), sc') end

  fun streamReadFloat32 (sc : stream_cursor) : real * stream_cursor =
    let val (v, sc') = streamReadExact (sc, 4)
    in (BinaryFloat.getF32LE (v, 0), sc') end

  fun streamReadFloat64 (sc : stream_cursor) : real * stream_cursor =
    let val (v, sc') = streamReadExact (sc, 8)
    in (BinaryFloat.getF64LE (v, 0), sc') end

  fun streamSkipBytes (sc : stream_cursor, n : IntInf.int) : stream_cursor =
    if IntInf.< (n, IntInf.fromInt 0) then
      failFmt ("NnProtoWire.streamSkipBytes", "negative skip length")
    else if IntInf.> (n, streamRemaining sc) then
      failFmt ("NnProtoWire.streamSkipBytes", "truncated Protobuf stream field")
    else
      streamSeek (sc, IntInf.+ (#pos sc, n))

  fun streamSubCursor (lim : L.limits, depth : int, sc : stream_cursor)
    : stream_cursor * stream_cursor =
    let
      val () = checkDepth (lim, depth)
      val (lenInf, sc') = streamReadVarint sc
      val () =
        if IntInf.< (lenInf, IntInf.fromInt 0) then
          failFmt ("NnProtoWire.streamSubCursor", "negative Protobuf submessage length")
        else if IntInf.> (lenInf, streamRemaining sc') then
          failFmt ("NnProtoWire.streamSubCursor", "truncated Protobuf submessage")
        else ()
      val subEnd = IntInf.+ (#pos sc', lenInf)
      val sub = {
        src = #src sc',
        pos = #pos sc',
        endPos = subEnd,
        bufBase = #bufBase sc',
        buf = #buf sc'
      }
      val rest = streamSeek (sc', subEnd)
    in
      (sub, rest)
    end

  fun streamReadBytesBounded (maxBytes : IntInf.int) (sc : stream_cursor)
    : Word8Vector.vector * stream_cursor =
    let
      val (lenInf, sc') = streamReadVarint sc
      val len = checkIntRange ("NnProtoWire.streamReadBytes", lenInf, maxBytes)
    in
      streamReadExact (sc', len)
    end

  fun streamReadString (lim : L.limits) (sc : stream_cursor) : string * stream_cursor =
    let
      val (bytes, sc') = streamReadBytesBounded (IntInf.fromInt (#maxStringBytes lim)) sc
    in
      (Byte.bytesToString bytes, sc')
    end

  fun streamSkipField (lim : L.limits, depth : int, wireType : int, sc : stream_cursor)
    : stream_cursor =
    let
      val () = checkDepth (lim, depth)
      val () = checkWireType wireType
    in
      if wireType = wireVarint then #2 (streamReadVarint sc)
      else if wireType = wireFixed64 then streamSkipBytes (sc, IntInf.fromInt 8)
      else if wireType = wireBytes then
        let
          val (lenInf, sc') = streamReadVarint sc
        in
          streamSkipBytes (sc', lenInf)
        end
      else streamSkipBytes (sc, IntInf.fromInt 4)
    end

  (* ======================================================================== *)
  (* Encoding helpers                                                          *)
  (* ======================================================================== *)

  fun writeVarint (buf : ByteBuf.t, u : IntInf.int) : unit =
    if IntInf.< (u, IntInf.fromInt 0) orelse IntInf.>= (u, twoPow64) then
      failFmt ("NnProtoWire.writeVarint", "Protobuf unsigned varint out of 64-bit range")
    else
      Leb128.pushUnsigned (buf, u)

  fun writeVarintInt (buf : ByteBuf.t, n : int) : unit =
    if n >= 0 then Leb128.pushUnsigned (buf, IntInf.fromInt n)
    else Leb128.pushUnsigned (buf, IntInf.+ (IntInf.fromInt n, twoPow64))

  fun writeSigned64 (buf : ByteBuf.t, n : IntInf.int) : unit =
    if IntInf.>= (n, IntInf.fromInt 0) then writeVarint (buf, n)
    else writeVarint (buf, IntInf.+ (n, twoPow64))

  fun writeTag (buf : ByteBuf.t, fieldNum : int, wireType : int) : unit =
    Leb128.pushUnsigned (buf, IntInf.fromInt (fieldNum * 8 + wireType))

  fun writeFieldVarint (buf : ByteBuf.t, fieldNum : int, u : IntInf.int) : unit =
    (writeTag (buf, fieldNum, wireVarint); writeVarint (buf, u))

  fun writeFieldInt (buf : ByteBuf.t, fieldNum : int, n : int) : unit =
    (writeTag (buf, fieldNum, wireVarint); writeVarintInt (buf, n))

  fun writeFieldSigned64 (buf : ByteBuf.t, fieldNum : int, n : IntInf.int) : unit =
    (writeTag (buf, fieldNum, wireVarint); writeSigned64 (buf, n))

  fun writeFieldFloat32 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
    (writeTag (buf, fieldNum, wireFixed32); ByteBuf.pushF32LE (buf, r))

  fun writeFieldFloat64 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
    (writeTag (buf, fieldNum, wireFixed64); ByteBuf.pushF64LE (buf, r))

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
