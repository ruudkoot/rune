(* Bounded pure-SML Protobuf v2/v3 wire-format codec over ByteBuf,
   BinaryFloat, Leb128, and ByteSource.

   Implements: PROTO_WIRE *)
structure ProtoWire :> PROTO_WIRE =
struct
  datatype wire_type =
      Varint
    | Fixed64
    | Bytes
    | StartGroup
    | EndGroup
    | Fixed32

  datatype error_code =
      InvalidVarint
    | InvalidTag
    | InvalidWireType
    | TruncatedInput
    | TrailingBytes
    | IntRangeOverflow
    | UnsupportedGroup
    | LimitExceeded

  type info = {code : error_code, message : string}

  exception Error of info

  type limits = {
    maxBytes : IntInf.int,
    maxDepth : int,
    maxFieldBytes : IntInf.int,
    maxRepeated : int,
    allowGroups : bool
  }

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val two : IntInf.int = IntInf.fromInt 2
  val eight : IntInf.int = IntInf.fromInt 8
  val oneMiB : IntInf.int = IntInf.<< (one, 0w20)

  val twoPow29 : IntInf.int = IntInf.<< (one, 0w29)
  val twoPow32 : IntInf.int = IntInf.<< (one, 0w32)
  val twoPow63 : IntInf.int = IntInf.<< (one, 0w63)
  val twoPow64 : IntInf.int = IntInf.<< (one, 0w64)

  val minI32Inf : IntInf.int = IntInf.~ (IntInf.<< (one, 0w31))
  val maxI32Inf : IntInf.int = IntInf.- (IntInf.<< (one, 0w31), one)

  val maxPlatformInt : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (one, 0w30), one)

  val maxVectorLen : IntInf.int =
    IntInf.min (maxPlatformInt, IntInf.fromInt Word8Vector.maxLen)

  val emptyVec : Word8Vector.vector = Word8Vector.fromList []

  val defaultLimits : limits = {
    maxBytes = IntInf.<< (one, 0w31),
    maxDepth = 64,
    maxFieldBytes = IntInf.* (IntInf.fromInt 64, oneMiB),
    maxRepeated = 10000000,
    allowGroups = false
  }

  val strictLimits : limits = {
    maxBytes = IntInf.* (IntInf.fromInt 4, oneMiB),
    maxDepth = 16,
    maxFieldBytes = oneMiB,
    maxRepeated = 65536,
    allowGroups = false
  }

  fun codeToString (c : error_code) : string =
    case c of
      InvalidVarint => "InvalidVarint"
    | InvalidTag => "InvalidTag"
    | InvalidWireType => "InvalidWireType"
    | TruncatedInput => "TruncatedInput"
    | TrailingBytes => "TrailingBytes"
    | IntRangeOverflow => "IntRangeOverflow"
    | UnsupportedGroup => "UnsupportedGroup"
    | LimitExceeded => "LimitExceeded"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, msg : string) : 'a =
    raise Error {code = code, message = msg}

  fun validateLimits (lim : limits) : unit =
    if IntInf.<= (#maxBytes lim, zero) then
      fail (LimitExceeded, "maxBytes must be positive")
    else if #maxDepth lim <= 0 then
      fail (LimitExceeded, "maxDepth must be positive")
    else if IntInf.<= (#maxFieldBytes lim, zero) then
      fail (LimitExceeded, "maxFieldBytes must be positive")
    else if #maxRepeated lim <= 0 then
      fail (LimitExceeded, "maxRepeated must be positive")
    else
      ()

  fun checkDepth (lim : limits, depth : int) : unit =
    if depth < 0 then
      fail (LimitExceeded, "negative Protobuf nesting depth")
    else if depth > #maxDepth lim then
      fail (LimitExceeded,
        "Protobuf nesting depth " ^ Int.toString depth
        ^ " exceeds maxDepth " ^ Int.toString (#maxDepth lim))
    else
      ()

  fun decodeWireType (lim : limits) (wtInt : int) : wire_type =
    case wtInt of
      0 => Varint
    | 1 => Fixed64
    | 2 => Bytes
    | 3 =>
        if #allowGroups lim then StartGroup
        else fail (UnsupportedGroup, "Protobuf group wire type (3) is disallowed")
    | 4 =>
        if #allowGroups lim then EndGroup
        else fail (UnsupportedGroup, "Protobuf group wire type (4) is disallowed")
    | 5 => Fixed32
    | n =>
        fail (InvalidWireType, "invalid Protobuf wire type: " ^ Int.toString n)

  fun decodeTagVal (lim : limits) (tagVal : IntInf.int) : IntInf.int * wire_type =
    if IntInf.<= (tagVal, zero) orelse IntInf.>= (tagVal, twoPow32) then
      fail (InvalidTag, "Protobuf tag out of valid 32-bit range")
    else
      let
        val (fieldNum, wtInf) = IntInf.quotRem (tagVal, eight)
        val () =
          if IntInf.<= (fieldNum, zero) then
            fail (InvalidTag, "Protobuf field number must be positive")
          else
            ()
      in
        (fieldNum, decodeWireType lim (IntInf.toInt wtInf))
      end

  fun wireTypeToInt (wt : wire_type) : int =
    case wt of
      Varint => 0
    | Fixed64 => 1
    | Bytes => 2
    | StartGroup => 3
    | EndGroup => 4
    | Fixed32 => 5

  (* ---- ZigZag and signed integer conversions ---- *)

  fun zigzagEncode (n : IntInf.int) : IntInf.int =
    if IntInf.>= (n, zero) then IntInf.* (n, two)
    else IntInf.- (IntInf.* (IntInf.~ n, two), one)

  fun zigzagDecode (u : IntInf.int) : IntInf.int =
    if IntInf.< (u, zero) then
      fail (IntRangeOverflow, "ZigZag unsigned input must be non-negative")
    else
      let
        val (q, r) = IntInf.quotRem (u, two)
      in
        if r = zero then q
        else IntInf.~ (IntInf.+ (q, one))
      end

  (* ---- In-memory slice cursor ---- *)

  type cursor = {
    vec : Word8Vector.vector,
    pos : int,
    endPos : int
  }

  fun fromVector (lim : limits) (v : Word8Vector.vector) : cursor =
    let
      val () = validateLimits lim
      val n = Word8Vector.length v
    in
      if IntInf.> (IntInf.fromInt n, #maxBytes lim) then
        fail (LimitExceeded,
          "input length " ^ Int.toString n ^ " exceeds maxBytes " ^ IntInf.toString (#maxBytes lim))
      else
        {vec = v, pos = 0, endPos = n}
    end

  fun fromSlice (lim : limits) (sl : Word8VectorSlice.slice) : cursor =
    let
      val () = validateLimits lim
      val (v, startOff, len) = Word8VectorSlice.base sl
    in
      if IntInf.> (IntInf.fromInt len, #maxBytes lim) then
        fail (LimitExceeded,
          "slice length " ^ Int.toString len ^ " exceeds maxBytes " ^ IntInf.toString (#maxBytes lim))
      else
        {vec = v, pos = startOff, endPos = startOff + len}
    end

  fun remaining ({pos, endPos, ...} : cursor) : int = endPos - pos

  fun isEmpty (c : cursor) : bool = remaining c <= 0

  val highBit64 : Word64.word = Word64.<< (0w1, 0w63)

  fun readVarint ({vec, pos, endPos} : cursor) : IntInf.int * cursor =
    if pos >= endPos then
      fail (TruncatedInput, "truncated Protobuf varint")
    else
      let
        val b0 = Word8.toInt (Word8Vector.sub (vec, pos))
      in
        if b0 < 128 then
          (IntInf.fromInt b0, {vec = vec, pos = pos + 1, endPos = endPos})
        else
          let
            fun loop (i : int, shift : word, acc : Word64.word, count : int) : IntInf.int * cursor =
              if i >= endPos then
                fail (TruncatedInput, "truncated Protobuf varint")
              else
                let
                  val b = Word8.toInt (Word8Vector.sub (vec, i))
                in
                  if count = 9 then
                    if b >= 128 then
                      fail (InvalidVarint, "Protobuf varint exceeds 10 bytes")
                    else if b > 1 then
                      fail (InvalidVarint, "Protobuf 64-bit varint overflow")
                    else
                      let
                        val acc' =
                          if b = 1 then Word64.orb (acc, highBit64) else acc
                      in
                        (IntInf.fromLarge (Word64.toLargeInt acc'),
                         {vec = vec, pos = i + 1, endPos = endPos})
                      end
                  else
                    let
                      val low = Word64.fromInt (b mod 128)
                      val acc' = Word64.orb (acc, Word64.<< (low, shift))
                    in
                      if b < 128 then
                        (IntInf.fromLarge (Word64.toLargeInt acc'),
                         {vec = vec, pos = i + 1, endPos = endPos})
                      else
                        loop (i + 1, shift + 0w7, acc', count + 1)
                    end
                end
          in
            loop (pos + 1, 0w7, Word64.fromInt (b0 mod 128), 1)
          end
      end

  fun readTag (lim : limits) (c as {vec, pos, endPos} : cursor) : (IntInf.int * wire_type * cursor) option =
    if pos >= endPos then NONE
    else
      let
        val b0 = Word8.toInt (Word8Vector.sub (vec, pos))
      in
        if b0 < 128 then
          if b0 = 0 then
            fail (InvalidTag, "Protobuf tag out of valid 32-bit range")
          else
            let
              val fieldNum = b0 div 8
              val wtInt = b0 mod 8
            in
              if fieldNum <= 0 then
                fail (InvalidTag, "Protobuf field number must be positive")
              else
                SOME (IntInf.fromInt fieldNum, decodeWireType lim wtInt,
                      {vec = vec, pos = pos + 1, endPos = endPos})
            end
        else
          let
            val (tagVal, c') = readVarint c
            val (fieldNum, wt) = decodeTagVal lim tagVal
          in
            SOME (fieldNum, wt, c')
          end
      end

  fun readSigned64 (c : cursor) : IntInf.int * cursor =
    let
      val (u, c') = readVarint c
    in
      if IntInf.>= (u, twoPow63) then (IntInf.- (u, twoPow64), c')
      else (u, c')
    end

  fun readSint64 (c : cursor) : IntInf.int * cursor =
    let
      val (u, c') = readVarint c
    in
      (zigzagDecode u, c')
    end

  fun readSigned32 (c : cursor) : Int32.int * cursor =
    let
      val (s, c') = readSigned64 c
    in
      if IntInf.< (s, minI32Inf) orelse IntInf.> (s, maxI32Inf) then
        fail (IntRangeOverflow, "Protobuf int32 out of 32-bit range")
      else
        (Int32.fromLarge s, c')
    end

  fun readBool (c : cursor) : bool * cursor =
    let
      val (u, c') = readVarint c
    in
      (u <> zero, c')
    end

  fun readFixed32 ({vec, pos, endPos} : cursor) : Word32.word * cursor =
    if endPos - pos < 4 then
      fail (TruncatedInput, "truncated Protobuf fixed32")
    else
      (Binary.getU32LE (vec, pos), {vec = vec, pos = pos + 4, endPos = endPos})

  fun readFixed64 ({vec, pos, endPos} : cursor) : Word64.word * cursor =
    if endPos - pos < 8 then
      fail (TruncatedInput, "truncated Protobuf fixed64")
    else
      (Binary.getU64LEW (vec, pos), {vec = vec, pos = pos + 8, endPos = endPos})

  fun readFloat32 ({vec, pos, endPos} : cursor) : real * cursor =
    if endPos - pos < 4 then
      fail (TruncatedInput, "truncated Protobuf float32")
    else
      (BinaryFloat.getF32LE (vec, pos), {vec = vec, pos = pos + 4, endPos = endPos})

  fun readFloat64 ({vec, pos, endPos} : cursor) : real * cursor =
    if endPos - pos < 8 then
      fail (TruncatedInput, "truncated Protobuf float64")
    else
      (BinaryFloat.getF64LE (vec, pos), {vec = vec, pos = pos + 8, endPos = endPos})

  fun readBytesSlice (lim : limits) (c : cursor) : Word8VectorSlice.slice * cursor =
    let
      val () = validateLimits lim
      val (lenInf, {vec, pos, endPos}) = readVarint c
      val rem = endPos - pos
    in
      if IntInf.> (lenInf, #maxFieldBytes lim) then
        fail (LimitExceeded,
          "field length " ^ IntInf.toString lenInf
          ^ " exceeds maxFieldBytes " ^ IntInf.toString (#maxFieldBytes lim))
      else if IntInf.> (lenInf, IntInf.fromInt rem) then
        fail (TruncatedInput, "truncated Protobuf length-delimited field")
      else
        let
          val len = IntInf.toInt lenInf
        in
          (Word8VectorSlice.slice (vec, pos, SOME len),
           {vec = vec, pos = pos + len, endPos = endPos})
        end
    end

  fun readString (lim : limits) (c : cursor) : string * cursor =
    let
      val (sl, rest) = readBytesSlice lim c
    in
      (Byte.unpackStringVec sl, rest)
    end

  fun readPackedVarints (lim : limits) (c : cursor) : IntInf.int vector * cursor =
    let
      val (sl, rest) = readBytesSlice lim c
      val (vec, startOff, len) = Word8VectorSlice.base sl
      val sub0 : cursor = {vec = vec, pos = startOff, endPos = startOff + len}
      val cap = #maxRepeated lim
      fun loop (cur, count, acc) =
        if isEmpty cur then (Vector.fromList (List.rev acc), rest)
        else if count >= cap then
          fail (LimitExceeded,
            "packed varint count exceeds maxRepeated " ^ Int.toString cap)
        else
          let
            val (v, cur') = readVarint cur
          in
            loop (cur', count + 1, v :: acc)
          end
    in
      loop (sub0, 0, [])
    end

  fun readPackedFloat32 (lim : limits) (c : cursor) : real vector * cursor =
    let
      val (sl, rest) = readBytesSlice lim c
      val (vec, startOff, len) = Word8VectorSlice.base sl
    in
      if len mod 4 <> 0 then
        fail (TruncatedInput, "packed float32 byte length is not a multiple of 4")
      else
        let
          val count = len div 4
          val cap = #maxRepeated lim
        in
          if count > cap then
            fail (LimitExceeded,
              "packed float32 count " ^ Int.toString count
              ^ " exceeds maxRepeated " ^ Int.toString cap)
          else
            (Vector.tabulate (count, fn i => BinaryFloat.getF32LE (vec, startOff + i * 4)),
             rest)
        end
    end

  fun readPackedFloat64 (lim : limits) (c : cursor) : real vector * cursor =
    let
      val (sl, rest) = readBytesSlice lim c
      val (vec, startOff, len) = Word8VectorSlice.base sl
    in
      if len mod 8 <> 0 then
        fail (TruncatedInput, "packed float64 byte length is not a multiple of 8")
      else
        let
          val count = len div 8
          val cap = #maxRepeated lim
        in
          if count > cap then
            fail (LimitExceeded,
              "packed float64 count " ^ Int.toString count
              ^ " exceeds maxRepeated " ^ Int.toString cap)
          else
            (Vector.tabulate (count, fn i => BinaryFloat.getF64LE (vec, startOff + i * 8)),
             rest)
        end
    end

  fun skipBytes ({vec, pos, endPos} : cursor, n : int) : cursor =
    if endPos - pos < n then
      fail (TruncatedInput, "truncated Protobuf fixed field")
    else
      {vec = vec, pos = pos + n, endPos = endPos}

  fun skipFieldFlat (wt : wire_type, c : cursor) : cursor =
    case wt of
      Varint => #2 (readVarint c)
    | Fixed64 => skipBytes (c, 8)
    | Fixed32 => skipBytes (c, 4)
    | Bytes =>
        let
          val (lenInf, {vec, pos, endPos}) = readVarint c
          val rem = IntInf.fromInt (endPos - pos)
        in
          if IntInf.> (lenInf, rem) then
            fail (TruncatedInput, "truncated Protobuf length-delimited field")
          else
            {vec = vec, pos = pos + IntInf.toInt lenInf, endPos = endPos}
        end
    | StartGroup => fail (InvalidTag, "unexpected Protobuf StartGroup in flat skip")
    | EndGroup => fail (InvalidTag, "unexpected Protobuf EndGroup wire type")

  fun skipGroupInternal (lim : limits, depth : int, expectedFieldOpt : IntInf.int option, c : cursor) : cursor =
    let
      val () = checkDepth (lim, depth)
      val () =
        if not (#allowGroups lim) then
          fail (UnsupportedGroup, "Protobuf group wire type (3) is disallowed")
        else
          ()
      fun loop cur =
        case readTag lim cur of
          NONE => fail (TruncatedInput, "unterminated Protobuf group")
        | SOME (fnNum, EndGroup, cur') =>
            (case expectedFieldOpt of
               SOME exp =>
                 if fnNum = exp then cur'
                 else fail (InvalidTag,
                   "mismatched Protobuf EndGroup field number " ^ IntInf.toString fnNum
                   ^ " (expected " ^ IntInf.toString exp ^ ")")
             | NONE => cur')
        | SOME (fnNum, StartGroup, cur') =>
            loop (skipGroupInternal (lim, depth + 1, SOME fnNum, cur'))
        | SOME (_, wt', cur') =>
            loop (skipFieldFlat (wt', cur'))
    in
      loop c
    end

  fun skipGroup (lim : limits, depth : int, fieldNum : IntInf.int, c : cursor) : cursor =
    let
      val () = validateLimits lim
      val () =
        if IntInf.<= (fieldNum, zero) orelse IntInf.>= (fieldNum, twoPow29) then
          fail (InvalidTag,
            "Protobuf field number " ^ IntInf.toString fieldNum ^ " out of [1, 2^29 - 1]")
        else
          ()
    in
      skipGroupInternal (lim, depth, SOME fieldNum, c)
    end

  fun skipField (lim : limits, depth : int, wt : wire_type, c : cursor) : cursor =
    let
      val () = validateLimits lim
      val () = checkDepth (lim, depth)
    in
      case wt of
        StartGroup => skipGroupInternal (lim, depth, NONE, c)
      | EndGroup =>
          if not (#allowGroups lim) then
            fail (UnsupportedGroup, "Protobuf group wire type (4) is disallowed")
          else
            fail (InvalidTag, "unexpected Protobuf EndGroup wire type")
      | _ => skipFieldFlat (wt, c)
    end

  (* ---- O(1)-memory streaming cursor over ByteSource ---- *)

  val streamChunkSize = 4096

  type stream_cursor = {
    lim : limits,
    src : ByteSource.source,
    pos : IntInf.int ref,
    endPos : IntInf.int,
    bufBase : IntInf.int ref,
    buf : Word8Vector.vector ref
  }

  fun openStream (lim : limits, src : ByteSource.source) : stream_cursor =
    let
      val () = validateLimits lim
    in
      {
        lim = lim,
        src = src,
        pos = ref zero,
        endPos = ByteSource.size src,
        bufBase = ref zero,
        buf = ref emptyVec
      }
    end

  fun streamAtEnd (sc : stream_cursor) : bool =
    IntInf.>= (!(#pos sc), #endPos sc)

  fun checkStreamAdvance (sc : stream_cursor, nBytes : IntInf.int) : IntInf.int =
    let
      val curPos = !(#pos sc)
      val nextPos = IntInf.+ (curPos, nBytes)
    in
      if IntInf.> (nextPos, #maxBytes (#lim sc)) then
        fail (LimitExceeded,
          "stream position " ^ IntInf.toString nextPos
          ^ " exceeds maxBytes " ^ IntInf.toString (#maxBytes (#lim sc)))
      else if IntInf.> (nextPos, #endPos sc) then
        fail (TruncatedInput, "truncated Protobuf stream")
      else
        nextPos
    end

  fun streamReadByte (sc : stream_cursor) : Word8.word =
    let
      val curPos = !(#pos sc)
      val endPos = #endPos sc
    in
      if IntInf.>= (curPos, endPos) then
        fail (TruncatedInput, "unexpected end of Protobuf stream")
      else
        let
          val nextPos = IntInf.+ (curPos, one)
          val maxBytes = #maxBytes (#lim sc)
        in
          if IntInf.> (nextPos, maxBytes) then
            fail (LimitExceeded,
              "stream position " ^ IntInf.toString nextPos
              ^ " exceeds maxBytes " ^ IntInf.toString maxBytes)
          else
            let
              val bufBase = !(#bufBase sc)
              val buf = !(#buf sc)
              val bufLen = IntInf.fromInt (Word8Vector.length buf)
              val bufEnd = IntInf.+ (bufBase, bufLen)
            in
              if IntInf.>= (curPos, bufBase) andalso IntInf.< (curPos, bufEnd) then
                let
                  val idx = IntInf.toInt (IntInf.- (curPos, bufBase))
                in
                  #pos sc := nextPos;
                  Word8Vector.sub (buf, idx)
                end
              else
                let
                  val rem = IntInf.- (endPos, curPos)
                  val maxLeft = IntInf.- (maxBytes, curPos)
                  val bound = IntInf.min (rem, maxLeft)
                  val want =
                    if IntInf.< (bound, IntInf.fromInt streamChunkSize) then
                      IntInf.toInt bound
                    else
                      streamChunkSize
                  val chunk =
                    ByteSource.readAt (#src sc, curPos, want)
                    handle IO.Io _ =>
                      fail (TruncatedInput, "I/O failure reading Protobuf stream")
                in
                  if Word8Vector.length chunk <= 0 then
                    fail (TruncatedInput, "truncated Protobuf stream")
                  else (
                    #bufBase sc := curPos;
                    #buf sc := chunk;
                    #pos sc := nextPos;
                    Word8Vector.sub (chunk, 0)
                  )
                end
            end
        end
    end

  fun streamReadExact (sc : stream_cursor, n : int) : Word8Vector.vector =
    let
      val curPos = !(#pos sc)
      val nextPos = checkStreamAdvance (sc, IntInf.fromInt n)
    in
      if n = 0 then (
        #pos sc := nextPos;
        emptyVec
      ) else
        let
          val bufBase = !(#bufBase sc)
          val buf = !(#buf sc)
          val bufLen = IntInf.fromInt (Word8Vector.length buf)
          val bufEnd = IntInf.+ (bufBase, bufLen)
        in
          if IntInf.>= (curPos, bufBase) andalso IntInf.<= (nextPos, bufEnd) then
            let
              val idx = IntInf.toInt (IntInf.- (curPos, bufBase))
            in
              #pos sc := nextPos;
              Word8VectorSlice.vector (Word8VectorSlice.slice (buf, idx, SOME n))
            end
          else
            let
              val vec =
                ByteSource.readExact (#src sc, curPos, n)
                handle IO.Io _ =>
                  fail (TruncatedInput, "truncated Protobuf stream field")
            in
              #pos sc := nextPos;
              vec
            end
        end
    end

  fun streamReadVarint (sc : stream_cursor) : IntInf.int =
    if streamAtEnd sc then
      fail (TruncatedInput, "truncated Protobuf varint")
    else
      let
        val b0 = Word8.toInt (streamReadByte sc)
      in
        if b0 < 128 then IntInf.fromInt b0
        else
          let
            fun loop (shift : word, acc : Word64.word, count : int) : IntInf.int =
              if streamAtEnd sc then
                fail (TruncatedInput, "truncated Protobuf varint")
              else
                let
                  val b = Word8.toInt (streamReadByte sc)
                in
                  if count = 9 then
                    if b >= 128 then
                      fail (InvalidVarint, "Protobuf varint exceeds 10 bytes")
                    else if b > 1 then
                      fail (InvalidVarint, "Protobuf 64-bit varint overflow")
                    else
                      let
                        val acc' =
                          if b = 1 then Word64.orb (acc, highBit64) else acc
                      in
                        IntInf.fromLarge (Word64.toLargeInt acc')
                      end
                  else
                    let
                      val low = Word64.fromInt (b mod 128)
                      val acc' = Word64.orb (acc, Word64.<< (low, shift))
                    in
                      if b < 128 then
                        IntInf.fromLarge (Word64.toLargeInt acc')
                      else
                        loop (shift + 0w7, acc', count + 1)
                    end
                end
          in
            loop (0w7, Word64.fromInt (b0 mod 128), 1)
          end
      end

  fun streamReadTag (sc : stream_cursor) : (IntInf.int * wire_type) option =
    if streamAtEnd sc then NONE
    else
      let
        val tagVal = streamReadVarint sc
      in
        SOME (decodeTagVal (#lim sc) tagVal)
      end

  fun streamReadBytes (sc : stream_cursor) : Word8Vector.vector =
    let
      val lim = #lim sc
      val lenInf = streamReadVarint sc
      val curPos = !(#pos sc)
    in
      if IntInf.> (lenInf, #maxFieldBytes lim) then
        fail (LimitExceeded,
          "field length " ^ IntInf.toString lenInf
          ^ " exceeds maxFieldBytes " ^ IntInf.toString (#maxFieldBytes lim))
      else if IntInf.> (IntInf.+ (curPos, lenInf), #maxBytes lim) then
        fail (LimitExceeded,
          "stream position exceeds maxBytes " ^ IntInf.toString (#maxBytes lim))
      else if IntInf.> (lenInf, IntInf.- (#endPos sc, curPos)) then
        fail (TruncatedInput, "truncated Protobuf length-delimited stream field")
      else if IntInf.> (lenInf, maxVectorLen) then
        fail (LimitExceeded, "Protobuf field length exceeds platform vector capacity")
      else
        streamReadExact (sc, IntInf.toInt lenInf)
    end

  fun streamSkipFieldFlat (sc : stream_cursor, wt : wire_type) : unit =
    case wt of
      Varint => ignore (streamReadVarint sc)
    | Fixed64 => #pos sc := checkStreamAdvance (sc, eight)
    | Fixed32 => #pos sc := checkStreamAdvance (sc, IntInf.fromInt 4)
    | Bytes =>
        let
          val lenInf = streamReadVarint sc
        in
          #pos sc := checkStreamAdvance (sc, lenInf)
        end
    | StartGroup => fail (InvalidTag, "unexpected Protobuf StartGroup in flat stream skip")
    | EndGroup => fail (InvalidTag, "unexpected Protobuf EndGroup wire type")

  fun streamSkipGroupInternal (sc : stream_cursor, depth : int, expectedFieldOpt : IntInf.int option) : unit =
    let
      val lim = #lim sc
      val () = checkDepth (lim, depth)
      val () =
        if not (#allowGroups lim) then
          fail (UnsupportedGroup, "Protobuf group wire type (3) is disallowed")
        else
          ()
      fun loop () =
        case streamReadTag sc of
          NONE => fail (TruncatedInput, "unterminated Protobuf group")
        | SOME (fnNum, EndGroup) =>
            (case expectedFieldOpt of
               SOME exp =>
                 if fnNum = exp then ()
                 else fail (InvalidTag,
                   "mismatched Protobuf EndGroup field number " ^ IntInf.toString fnNum
                   ^ " (expected " ^ IntInf.toString exp ^ ")")
             | NONE => ())
        | SOME (fnNum, StartGroup) =>
            (streamSkipGroupInternal (sc, depth + 1, SOME fnNum); loop ())
        | SOME (_, wt') =>
            (streamSkipFieldFlat (sc, wt'); loop ())
    in
      loop ()
    end

  fun streamSkipGroup (sc : stream_cursor, depth : int, fieldNum : IntInf.int) : unit =
    let
      val () =
        if IntInf.<= (fieldNum, zero) orelse IntInf.>= (fieldNum, twoPow29) then
          fail (InvalidTag,
            "Protobuf field number " ^ IntInf.toString fieldNum ^ " out of [1, 2^29 - 1]")
        else
          ()
    in
      streamSkipGroupInternal (sc, depth, SOME fieldNum)
    end

  fun streamSkipField (sc : stream_cursor, depth : int, wt : wire_type) : unit =
    let
      val lim = #lim sc
      val () = checkDepth (lim, depth)
    in
      case wt of
        StartGroup => streamSkipGroupInternal (sc, depth, NONE)
      | EndGroup =>
          if not (#allowGroups lim) then
            fail (UnsupportedGroup, "Protobuf group wire type (4) is disallowed")
          else
            fail (InvalidTag, "unexpected Protobuf EndGroup wire type")
      | _ => streamSkipFieldFlat (sc, wt)
    end

  (* ---- Wire encoding into ByteBuf ---- *)

  fun validateTag (fieldNum : IntInf.int) : unit =
    if IntInf.<= (fieldNum, zero) orelse IntInf.>= (fieldNum, twoPow29) then
      fail (InvalidTag,
        "Protobuf field number " ^ IntInf.toString fieldNum ^ " out of [1, 2^29 - 1]")
    else
      ()

  fun pushTag (buf : ByteBuf.t, fieldNum : IntInf.int, wt : wire_type) : unit =
    let
      val () = validateTag fieldNum
      val tagVal = IntInf.+ (IntInf.* (fieldNum, eight), IntInf.fromInt (wireTypeToInt wt))
    in
      Leb128.pushUnsigned (buf, tagVal)
    end

  fun pushVarint (buf : ByteBuf.t, u : IntInf.int) : unit =
    if IntInf.< (u, zero) orelse IntInf.>= (u, twoPow64) then
      fail (IntRangeOverflow, "Protobuf unsigned varint out of 64-bit range")
    else
      Leb128.pushUnsigned (buf, u)

  fun pushFieldVarint (buf : ByteBuf.t, fieldNum : IntInf.int, u : IntInf.int) : unit =
    if IntInf.< (u, zero) orelse IntInf.>= (u, twoPow64) then
      fail (IntRangeOverflow, "Protobuf unsigned varint out of 64-bit range")
    else (
      pushTag (buf, fieldNum, Varint);
      Leb128.pushUnsigned (buf, u)
    )

  fun pushFieldSint64 (buf : ByteBuf.t, fieldNum : IntInf.int, n : IntInf.int) : unit =
    let
      val u = zigzagEncode n
    in
      if IntInf.< (u, zero) orelse IntInf.>= (u, twoPow64) then
        fail (IntRangeOverflow, "Protobuf sint64 out of 64-bit range")
      else (
        pushTag (buf, fieldNum, Varint);
        Leb128.pushUnsigned (buf, u)
      )
    end

  fun pushFieldBool (buf : ByteBuf.t, fieldNum : IntInf.int, b : bool) : unit =
    (pushTag (buf, fieldNum, Varint);
     ByteBuf.pushIntByte (buf, if b then 1 else 0))

  fun pushFieldFixed32 (buf : ByteBuf.t, fieldNum : IntInf.int, w : Word32.word) : unit =
    (pushTag (buf, fieldNum, Fixed32);
     ByteBuf.pushU32LE (buf, w))

  fun pushFieldFixed64 (buf : ByteBuf.t, fieldNum : IntInf.int, w : Word64.word) : unit =
    (pushTag (buf, fieldNum, Fixed64);
     ByteBuf.pushU64LEW (buf, w))

  fun pushFieldFloat32 (buf : ByteBuf.t, fieldNum : IntInf.int, x : real) : unit =
    (pushTag (buf, fieldNum, Fixed32);
     ByteBuf.pushF32LE (buf, x))

  fun pushFieldFloat64 (buf : ByteBuf.t, fieldNum : IntInf.int, x : real) : unit =
    (pushTag (buf, fieldNum, Fixed64);
     ByteBuf.pushF64LE (buf, x))

  fun pushFieldBytes (buf : ByteBuf.t, fieldNum : IntInf.int, bytes : Word8Vector.vector) : unit =
    (pushTag (buf, fieldNum, Bytes);
     Leb128.pushUnsigned (buf, IntInf.fromInt (Word8Vector.length bytes));
     ByteBuf.pushBytes (buf, bytes))

  fun pushFieldString (buf : ByteBuf.t, fieldNum : IntInf.int, s : string) : unit =
    (pushTag (buf, fieldNum, Bytes);
     Leb128.pushUnsigned (buf, IntInf.fromInt (String.size s));
     ByteBuf.pushString (buf, s))
end
