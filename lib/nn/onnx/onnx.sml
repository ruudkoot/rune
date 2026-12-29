(* Pure Standard ML ONNX IR v3-v10 protobuf codec, bounded streaming inspector,
   canonical external-data resolver, graph validator, and `DynTensor.t` bridge.

   Implements: ONNX *)
structure Onnx :> ONNX =
struct
  structure E = NnError
  structure L = NnLimits

  (* Protobuf wire adapter backed by `ProtoWire` (`lib/protobuf`) with
     O(1)-memory rolling-window `ByteSource` sub-message streaming and
     `NnError` / `NnLimits` mapping. *)
  structure W =
  struct
    structure P = ProtoWire

    val wireVarint = 0
    val wireFixed64 = 1
    val wireBytes = 2
    val wireFixed32 = 5

    val twoPow63 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w63)
    val twoPow64 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)

    val maxPlatformInt : IntInf.int =
      case Int.maxInt of
        SOME m => IntInf.fromInt m
      | NONE => IntInf.fromInt 1073741823

    fun wtToInt (wt : P.wire_type) : int =
      case wt of
        P.Varint => wireVarint
      | P.Fixed64 => wireFixed64
      | P.Bytes => wireBytes
      | P.Fixed32 => wireFixed32
      | P.StartGroup => 3
      | P.EndGroup => 4

    fun mapPwErr (opName : string) (P.Error {code, message}) : 'a =
        let
          val nnCode =
            case code of
              P.LimitExceeded => E.LimitExceeded
            | _ => E.FormatError
        in
          E.fail (nnCode, opName, message)
        end
      | mapPwErr _ ex = raise ex

    fun withPw (opName : string) (f : unit -> 'a) : 'a =
      f () handle e as P.Error _ => mapPwErr opName e

    fun pwLimits (lim : L.limits) : P.limits =
      let
        val maxF = IntInf.max (IntInf.fromInt 4096,
                     IntInf.max (IntInf.fromInt (#maxStringBytes lim), #maxTensorBytes lim))
        val maxB = IntInf.max (IntInf.fromInt 4096, maxF)
        val maxD = Int.max (1, #maxProtoDepth lim)
        val maxR =
          IntInf.toInt (IntInf.max (IntInf.fromInt 1,
            IntInf.min (#maxElements lim, IntInf.fromInt 10000000)))
          handle Overflow => 10000000
      in
        {maxBytes = maxB,
         maxDepth = maxD,
         maxFieldBytes = maxF,
         maxRepeated = maxR,
         allowGroups = false}
      end

    val defaultPwLimits : P.limits = pwLimits L.defaultLimits

    fun checkDepth (lim : L.limits, depth : int) : unit =
      if depth < 0 then
        E.formatError ("Onnx", "negative protobuf nesting depth")
      else if depth > #maxProtoDepth lim then
        E.limitError ("Onnx",
          "protobuf nesting depth " ^ Int.toString depth
          ^ " exceeds maxProtoDepth " ^ Int.toString (#maxProtoDepth lim))
      else ()

    fun checkWireType (wireType : int) : unit =
      if wireType = 3 orelse wireType = 4 then
        E.formatError ("Onnx", "Protobuf group wire types (3/4) are not supported")
      else if wireType <> wireVarint
           andalso wireType <> wireFixed64
           andalso wireType <> wireBytes
           andalso wireType <> wireFixed32 then
        E.formatError ("Onnx", "unsupported Protobuf wire type: " ^ Int.toString wireType)
      else ()

    fun checkIntRange (opName : string, n : IntInf.int, maxCap : IntInf.int) : int =
      if IntInf.< (n, IntInf.fromInt 0) then
        E.formatError (opName, "negative Protobuf length")
      else if IntInf.> (n, maxCap) then
        E.limitError (opName,
          "Protobuf length " ^ IntInf.toString n ^ " exceeds limit " ^ IntInf.toString maxCap)
      else if IntInf.> (n, maxPlatformInt) then
        E.limitError (opName, "Protobuf length exceeds platform int range")
      else
        IntInf.toInt n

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

    fun streamRemaining ({pos, endPos, ...} : stream_cursor) : IntInf.int =
      IntInf.- (endPos, pos)

    fun streamIsEmpty (sc : stream_cursor) : bool =
      IntInf.<= (streamRemaining sc, IntInf.fromInt 0)

    fun streamSeek (sc : stream_cursor, newPos : IntInf.int) : stream_cursor =
      let
        val endPos = #endPos sc
        val () =
          if IntInf.< (newPos, #pos sc) orelse IntInf.> (newPos, endPos) then
            E.formatError ("Onnx.streamSeek", "invalid stream seek position")
          else ()
      in
        {src = #src sc, pos = newPos, endPos = endPos,
         bufBase = #bufBase sc, buf = #buf sc}
      end

    fun ensureWindow (opName : string, sc as {src, pos, endPos, bufBase, buf} : stream_cursor)
      : P.cursor * int * stream_cursor =
      let
        val bufEnd = IntInf.+ (bufBase, IntInf.fromInt (Word8Vector.length buf))
        val rem = IntInf.- (endPos, pos)
        val needBytes = IntInf.min (rem, IntInf.fromInt 16)
        val (bb, b) =
          if IntInf.>= (pos, bufBase) andalso IntInf.<= (IntInf.+ (pos, needBytes), bufEnd) then
            (bufBase, buf)
          else
            let
              val srcAvail = IntInf.- (ByteSource.size src, pos)
              val want =
                if IntInf.< (srcAvail, IntInf.fromInt streamChunkSize) then IntInf.toInt srcAvail
                else streamChunkSize
              val chunk =
                if want <= 0 then Word8Vector.fromList []
                else
                  ByteSource.readExact (src, pos, want)
                  handle IO.Io {cause, ...} =>
                    E.ioError (opName, "failed reading stream: " ^ exnMessage cause)
              val () =
                if Word8Vector.length chunk <= 0 then
                  E.formatError (opName, "truncated Protobuf stream")
                else ()
            in
              (pos, chunk)
            end
        val off = IntInf.toInt (IntInf.- (pos, bb))
        val availInBuf = Word8Vector.length b - off
        val remI =
          if IntInf.< (rem, IntInf.fromInt availInBuf) then IntInf.toInt rem
          else availInBuf
        val sl = Word8VectorSlice.slice (b, off, SOME remI)
        val c = withPw opName (fn () => P.fromSlice defaultPwLimits sl)
      in
        (c, remI, {src = src, pos = pos, endPos = endPos, bufBase = bb, buf = b})
      end

    fun advanceBy (sc : stream_cursor, len0 : int, c' : P.cursor) : stream_cursor =
      let
        val consumed = IntInf.fromInt (len0 - P.remaining c')
      in
        {src = #src sc,
         pos = IntInf.+ (#pos sc, consumed),
         endPos = #endPos sc,
         bufBase = #bufBase sc,
         buf = #buf sc}
      end

    fun streamReadTag (sc : stream_cursor) : (int * int * stream_cursor) option =
      if streamIsEmpty sc then NONE
      else
        let
          val (c, len0, sc1) = ensureWindow ("Onnx.streamReadTag", sc)
        in
          case withPw "Onnx.streamReadTag" (fn () => P.readTag defaultPwLimits c) of
            NONE => NONE
          | SOME (fnInf, wt, c') =>
              let
                val fnInt =
                  IntInf.toInt fnInf
                  handle Overflow => E.formatError ("Onnx.streamReadTag", "Protobuf field number overflow")
              in
                SOME (fnInt, wtToInt wt, advanceBy (sc1, len0, c'))
              end
        end

    fun streamReadVarint (sc : stream_cursor) : IntInf.int * stream_cursor =
      if streamIsEmpty sc then
        E.formatError ("Onnx.streamReadVarint", "truncated Protobuf varint")
      else
        let
          val (c, len0, sc1) = ensureWindow ("Onnx.streamReadVarint", sc)
          val (v, c') = withPw "Onnx.streamReadVarint" (fn () => P.readVarint c)
        in
          (v, advanceBy (sc1, len0, c'))
        end

    fun streamReadSigned64 (sc : stream_cursor) : IntInf.int * stream_cursor =
      if streamIsEmpty sc then
        E.formatError ("Onnx.streamReadSigned64", "truncated Protobuf varint")
      else
        let
          val (c, len0, sc1) = ensureWindow ("Onnx.streamReadSigned64", sc)
          val (v, c') = withPw "Onnx.streamReadSigned64" (fn () => P.readSigned64 c)
        in
          (v, advanceBy (sc1, len0, c'))
        end

    fun streamReadSigned32Int (sc : stream_cursor) : int * stream_cursor =
      if streamIsEmpty sc then
        E.formatError ("Onnx.streamReadSigned32Int", "truncated Protobuf varint")
      else
        let
          val (c, len0, sc1) = ensureWindow ("Onnx.streamReadSigned32Int", sc)
          val (v32, c') = withPw "Onnx.streamReadSigned32Int" (fn () => P.readSigned32 c)
          val n =
            Int32.toInt v32
            handle Overflow => E.formatError ("Onnx.streamReadSigned32Int", "Protobuf int32 exceeds platform int range")
        in
          (n, advanceBy (sc1, len0, c'))
        end

    fun streamReadFloat32 (sc : stream_cursor) : real * stream_cursor =
      let
        val (c, len0, sc1) = ensureWindow ("Onnx.streamReadFloat32", sc)
        val (r, c') = withPw "Onnx.streamReadFloat32" (fn () => P.readFloat32 c)
      in
        (r, advanceBy (sc1, len0, c'))
      end

    fun streamReadFloat64 (sc : stream_cursor) : real * stream_cursor =
      let
        val (c, len0, sc1) = ensureWindow ("Onnx.streamReadFloat64", sc)
        val (r, c') = withPw "Onnx.streamReadFloat64" (fn () => P.readFloat64 c)
      in
        (r, advanceBy (sc1, len0, c'))
      end

    fun streamReadExact (sc as {src, pos, endPos, bufBase, buf} : stream_cursor, n : int)
      : Word8Vector.vector * stream_cursor =
      if n < 0 then E.formatError ("Onnx.streamReadExact", "negative read length")
      else if n = 0 then (Word8Vector.fromList [], sc)
      else
        let
          val nInf = IntInf.fromInt n
          val () =
            if IntInf.> (nInf, IntInf.- (endPos, pos)) then
              E.formatError ("Onnx.streamReadExact", "truncated Protobuf stream field")
            else ()
          val bufLen = IntInf.fromInt (Word8Vector.length buf)
          val bufEnd = IntInf.+ (bufBase, bufLen)
          val nextPos = IntInf.+ (pos, nInf)
        in
          if IntInf.>= (pos, bufBase) andalso IntInf.<= (nextPos, bufEnd) then
            let
              val idx = IntInf.toInt (IntInf.- (pos, bufBase))
              val slice = Word8VectorSlice.vector (Word8VectorSlice.slice (buf, idx, SOME n))
            in
              (slice, {src = src, pos = nextPos, endPos = endPos, bufBase = bufBase, buf = buf})
            end
          else
            let
              val vec =
                ByteSource.readExact (src, pos, n)
                handle IO.Io _ =>
                  E.formatError ("Onnx.streamReadExact", "truncated Protobuf stream field")
            in
              (vec, {src = src, pos = nextPos, endPos = endPos, bufBase = bufBase, buf = buf})
            end
        end

    fun streamSkipBytes (sc : stream_cursor, n : IntInf.int) : stream_cursor =
      if IntInf.< (n, IntInf.fromInt 0) then
        E.formatError ("Onnx.streamSkipBytes", "negative skip length")
      else if IntInf.> (n, streamRemaining sc) then
        E.formatError ("Onnx.streamSkipBytes", "truncated Protobuf stream field")
      else
        streamSeek (sc, IntInf.+ (#pos sc, n))

    fun streamSubCursor (lim : L.limits, depth : int, sc : stream_cursor)
      : stream_cursor * stream_cursor =
      let
        val () = checkDepth (lim, depth)
        val (lenInf, sc') = streamReadVarint sc
        val () =
          if IntInf.< (lenInf, IntInf.fromInt 0) then
            E.formatError ("Onnx.streamSubCursor", "negative Protobuf submessage length")
          else if IntInf.> (lenInf, streamRemaining sc') then
            E.formatError ("Onnx.streamSubCursor", "truncated Protobuf submessage")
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
        val len = checkIntRange ("Onnx.streamReadBytes", lenInf, maxBytes)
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
          let val (lenInf, sc') = streamReadVarint sc
          in streamSkipBytes (sc', lenInf) end
        else streamSkipBytes (sc, IntInf.fromInt 4)
      end

    fun toCursor (opName : string, bytes : Word8Vector.vector) : P.cursor =
      let
        val maxB = IntInf.max (IntInf.fromInt 4096, IntInf.fromInt (Word8Vector.length bytes))
        val lim : P.limits = {
          maxBytes = maxB, maxDepth = 64, maxFieldBytes = maxB,
          maxRepeated = 10000000, allowGroups = false
        }
      in
        withPw opName (fn () => P.fromVector lim bytes)
      end

    fun writeVarint (buf : ByteBuf.t, u : IntInf.int) : unit =
      withPw "Onnx.writeVarint" (fn () => P.pushVarint (buf, u))

    fun writeSigned64 (buf : ByteBuf.t, n : IntInf.int) : unit =
      if IntInf.>= (n, IntInf.fromInt 0) then writeVarint (buf, n)
      else writeVarint (buf, IntInf.+ (n, twoPow64))

    fun writeFieldSigned64 (buf : ByteBuf.t, fieldNum : int, n : IntInf.int) : unit =
      let
        val u = if IntInf.>= (n, IntInf.fromInt 0) then n else IntInf.+ (n, twoPow64)
      in
        withPw "Onnx.writeFieldSigned64" (fn () => P.pushFieldVarint (buf, IntInf.fromInt fieldNum, u))
      end

    fun writeFieldInt (buf : ByteBuf.t, fieldNum : int, n : int) : unit =
      writeFieldSigned64 (buf, fieldNum, IntInf.fromInt n)

    fun writeFieldFloat32 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
      withPw "Onnx.writeFieldFloat32" (fn () => P.pushFieldFloat32 (buf, IntInf.fromInt fieldNum, r))

    fun writeFieldFloat64 (buf : ByteBuf.t, fieldNum : int, r : real) : unit =
      withPw "Onnx.writeFieldFloat64" (fn () => P.pushFieldFloat64 (buf, IntInf.fromInt fieldNum, r))

    fun writeFieldBytes (buf : ByteBuf.t, fieldNum : int, v : Word8Vector.vector) : unit =
      withPw "Onnx.writeFieldBytes" (fn () => P.pushFieldBytes (buf, IntInf.fromInt fieldNum, v))

    fun writeFieldString (buf : ByteBuf.t, fieldNum : int, s : string) : unit =
      withPw "Onnx.writeFieldString" (fn () => P.pushFieldString (buf, IntInf.fromInt fieldNum, s))

    fun writeFieldBuf (buf : ByteBuf.t, fieldNum : int, sub : ByteBuf.t) : unit =
      withPw "Onnx.writeFieldBuf" (fn () =>
        P.pushFieldBytes (buf, IntInf.fromInt fieldNum, ByteBuf.toVector sub))
  end

  datatype data_type =
      DT_UNDEFINED
    | DT_FLOAT
    | DT_UINT8
    | DT_INT8
    | DT_UINT16
    | DT_INT16
    | DT_INT32
    | DT_INT64
    | DT_STRING
    | DT_BOOL
    | DT_FLOAT16
    | DT_DOUBLE
    | DT_UINT32
    | DT_UINT64
    | DT_COMPLEX64
    | DT_COMPLEX128
    | DT_BFLOAT16

  datatype data_location =
      LOC_DEFAULT
    | LOC_EXTERNAL

  datatype dim =
      DimValue of IntInf.int
    | DimParam of string
    | DimUnknown

  type tensor_shape = dim list

  datatype type_kind =
      TypeUndefined
    | TypeTensor of {elemType : data_type, shape : tensor_shape option}
    | TypeSequence of {kind : type_kind, denotation : string}
    | TypeMap of {keyType : data_type, valueType : {kind : type_kind, denotation : string}}
    | TypeOptional of {kind : type_kind, denotation : string}

  type type_proto = {
    kind : type_kind,
    denotation : string
  }

  type value_info = {
    name : string,
    typeProto : type_proto option,
    docString : string
  }

  type opset_id = {
    domain : string,
    version : IntInf.int
  }

  type tensor_proto = {
    dims : IntInf.int list,
    dataType : data_type,
    name : string,
    rawData : Word8Vector.vector option,
    floatData : real list,
    doubleData : real list,
    int32Data : int list,
    int64Data : IntInf.int list,
    uint64Data : IntInf.int list,
    stringData : Word8Vector.vector list,
    dataLocation : data_location,
    externalData : (string * string) list,
    docString : string
  }

  datatype attr_value =
      AttrFloat of real
    | AttrInt of IntInf.int
    | AttrString of string
    | AttrTensor of tensor_proto
    | AttrGraph of {
        name : string,
        node : {
          input : string list,
          output : string list,
          name : string,
          opType : string,
          domain : string,
          attribute : {name : string, value : attr_value, docString : string} list,
          docString : string
        } list,
        initializer : tensor_proto list,
        input : value_info list,
        output : value_info list,
        valueInfo : value_info list,
        docString : string
      }
    | AttrFloats of real list
    | AttrInts of IntInf.int list
    | AttrStrings of string list
    | AttrTensors of tensor_proto list
    | AttrGraphs of {
        name : string,
        node : {
          input : string list,
          output : string list,
          name : string,
          opType : string,
          domain : string,
          attribute : {name : string, value : attr_value, docString : string} list,
          docString : string
        } list,
        initializer : tensor_proto list,
        input : value_info list,
        output : value_info list,
        valueInfo : value_info list,
        docString : string
      } list
    | AttrTypeProto of type_proto
    | AttrTypeProtos of type_proto list

  type attribute = {
    name : string,
    value : attr_value,
    docString : string
  }

  type node = {
    input : string list,
    output : string list,
    name : string,
    opType : string,
    domain : string,
    attribute : attribute list,
    docString : string
  }

  type graph = {
    name : string,
    node : node list,
    initializer : tensor_proto list,
    input : value_info list,
    output : value_info list,
    valueInfo : value_info list,
    docString : string
  }

  type model = {
    irVersion : IntInf.int,
    opsetImport : opset_id list,
    producerName : string,
    producerVersion : string,
    domain : string,
    modelVersion : IntInf.int,
    docString : string,
    graph : graph option,
    metadataProps : (string * string) list
  }

  type tensor_summary = {
    name : string,
    dataType : data_type,
    dims : IntInf.int list,
    dataLocation : data_location,
    byteSize : IntInf.int
  }

  type model_summary = {
    irVersion : IntInf.int,
    opsetImport : opset_id list,
    producerName : string,
    producerVersion : string,
    domain : string,
    modelVersion : IntInf.int,
    docString : string,
    metadataProps : (string * string) list,
    graphName : string,
    nodeCount : int,
    ops : string list,
    inputs : value_info list,
    outputs : value_info list,
    initializers : tensor_summary list
  }

  (* ---- Data Type Utilities & Defaults ---- *)

  fun dataTypeToInt (dt : data_type) : int =
    case dt of
      DT_UNDEFINED => 0
    | DT_FLOAT => 1
    | DT_UINT8 => 2
    | DT_INT8 => 3
    | DT_UINT16 => 4
    | DT_INT16 => 5
    | DT_INT32 => 6
    | DT_INT64 => 7
    | DT_STRING => 8
    | DT_BOOL => 9
    | DT_FLOAT16 => 10
    | DT_DOUBLE => 11
    | DT_UINT32 => 12
    | DT_UINT64 => 13
    | DT_COMPLEX64 => 14
    | DT_COMPLEX128 => 15
    | DT_BFLOAT16 => 16

  fun dataTypeFromInt (code : int) : data_type =
    case code of
      0 => DT_UNDEFINED
    | 1 => DT_FLOAT
    | 2 => DT_UINT8
    | 3 => DT_INT8
    | 4 => DT_UINT16
    | 5 => DT_INT16
    | 6 => DT_INT32
    | 7 => DT_INT64
    | 8 => DT_STRING
    | 9 => DT_BOOL
    | 10 => DT_FLOAT16
    | 11 => DT_DOUBLE
    | 12 => DT_UINT32
    | 13 => DT_UINT64
    | 14 => DT_COMPLEX64
    | 15 => DT_COMPLEX128
    | 16 => DT_BFLOAT16
    | _ => E.formatError ("Onnx.dataTypeFromInt", "unrecognized ONNX DataType code " ^ Int.toString code)

  fun dataTypeToString (dt : data_type) : string =
    case dt of
      DT_UNDEFINED => "UNDEFINED"
    | DT_FLOAT => "FLOAT"
    | DT_UINT8 => "UINT8"
    | DT_INT8 => "INT8"
    | DT_UINT16 => "UINT16"
    | DT_INT16 => "INT16"
    | DT_INT32 => "INT32"
    | DT_INT64 => "INT64"
    | DT_STRING => "STRING"
    | DT_BOOL => "BOOL"
    | DT_FLOAT16 => "FLOAT16"
    | DT_DOUBLE => "DOUBLE"
    | DT_UINT32 => "UINT32"
    | DT_UINT64 => "UINT64"
    | DT_COMPLEX64 => "COMPLEX64"
    | DT_COMPLEX128 => "COMPLEX128"
    | DT_BFLOAT16 => "BFLOAT16"

  fun dataTypeByteSize (dt : data_type) : int option =
    case dt of
      DT_UNDEFINED => NONE
    | DT_STRING => NONE
    | DT_BOOL => SOME 1
    | DT_UINT8 => SOME 1
    | DT_INT8 => SOME 1
    | DT_UINT16 => SOME 2
    | DT_INT16 => SOME 2
    | DT_FLOAT16 => SOME 2
    | DT_BFLOAT16 => SOME 2
    | DT_FLOAT => SOME 4
    | DT_INT32 => SOME 4
    | DT_UINT32 => SOME 4
    | DT_DOUBLE => SOME 8
    | DT_INT64 => SOME 8
    | DT_UINT64 => SOME 8
    | DT_COMPLEX64 => SOME 8
    | DT_COMPLEX128 => SOME 16

  val emptyTensor : tensor_proto = {
    dims = [],
    dataType = DT_FLOAT,
    name = "",
    rawData = NONE,
    floatData = [],
    doubleData = [],
    int32Data = [],
    int64Data = [],
    uint64Data = [],
    stringData = [],
    dataLocation = LOC_DEFAULT,
    externalData = [],
    docString = ""
  }

  val emptyGraph : graph = {
    name = "",
    node = [],
    initializer = [],
    input = [],
    output = [],
    valueInfo = [],
    docString = ""
  }

  val emptyModel : model = {
    irVersion = IntInf.fromInt 9,
    opsetImport = [{domain = "", version = IntInf.fromInt 17}],
    producerName = "rune",
    producerVersion = "1.0",
    domain = "",
    modelVersion = IntInf.fromInt 1,
    docString = "",
    graph = NONE,
    metadataProps = []
  }

  (* ---- Shared Decode Budgets & Limit Helpers ---- *)

  type decode_ctx = {
    lim : L.limits,
    metaBytes : IntInf.int ref,
    tensorBytes : IntInf.int ref,
    nodeCount : int ref
  }

  fun newDecodeCtx (lim : L.limits) : decode_ctx =
    {
      lim = lim,
      metaBytes = ref (IntInf.fromInt 0),
      tensorBytes = ref (IntInf.fromInt 0),
      nodeCount = ref 0
    }

  fun addMetaBytes (ctx : decode_ctx, n : int) : unit =
    let
      val next = IntInf.+ (! (#metaBytes ctx), IntInf.fromInt n)
    in
      if IntInf.> (next, IntInf.fromInt (#maxHeaderBytes (#lim ctx))) then
        E.limitError ("Onnx", "metadata header bytes exceed maxHeaderBytes")
      else
        #metaBytes ctx := next
    end

  fun addMetaBytesInf (ctx : decode_ctx, n : IntInf.int) : unit =
    let
      val next = IntInf.+ (! (#metaBytes ctx), n)
    in
      if IntInf.> (next, IntInf.fromInt (#maxHeaderBytes (#lim ctx))) then
        E.limitError ("Onnx", "metadata header bytes exceed maxHeaderBytes")
      else
        #metaBytes ctx := next
    end

  fun addTensorBytes (ctx : decode_ctx, n : IntInf.int) : unit =
    let
      val lim = #lim ctx
      val () =
        if IntInf.> (n, #maxTensorBytes lim) then
          E.limitError ("Onnx", "tensor payload exceeds maxTensorBytes")
        else ()
      val next = IntInf.+ (! (#tensorBytes ctx), n)
    in
      if IntInf.> (next, #maxTensorBytes lim) then
        E.limitError ("Onnx", "cumulative tensor bytes exceed maxTensorBytes")
      else
        #tensorBytes ctx := next
    end

  fun incNodeCount (ctx : decode_ctx) : unit =
    let
      val next = ! (#nodeCount ctx) + 1
    in
      if next > #maxNodes (#lim ctx) then
        E.limitError ("Onnx", "node count exceeds maxNodes")
      else
        #nodeCount ctx := next
    end

  fun checkEntryCount (ctx : decode_ctx, count : int, kind : string) : unit =
    if count >= #maxEntries (#lim ctx) then
      E.limitError ("Onnx", kind ^ " entry count exceeds maxEntries")
    else ()

  fun readBoundedString (ctx : decode_ctx, sc : W.stream_cursor) : string * W.stream_cursor =
    let
      val (s, sc') = W.streamReadString (#lim ctx) sc
      val () = addMetaBytes (ctx, String.size s)
    in
      (s, sc')
    end

  fun readStringEntry (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : (string * string) * W.stream_cursor =
    let
      val (sub, rest) = W.streamSubCursor (#lim ctx, depth, sc)
      val k = ref ""
      val v = ref ""
      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.StringStringEntryProto", "expected bytes for key")
            else let val (s, cur'') = readBoundedString (ctx, cur') in k := s; loop cur'' end
        | SOME (2, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.StringStringEntryProto", "expected bytes for value")
            else let val (s, cur'') = readBoundedString (ctx, cur') in v := s; loop cur'' end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (#lim ctx, depth + 1, wt, cur'))
    in
      loop sub;
      ((!k, !v), rest)
    end

  fun readOpsetId (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : opset_id * W.stream_cursor =
    let
      val (sub, rest) = W.streamSubCursor (#lim ctx, depth, sc)
      val dom = ref ""
      val ver = ref (IntInf.fromInt 0)
      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.OperatorSetIdProto", "expected bytes for domain")
            else let val (s, cur'') = readBoundedString (ctx, cur') in dom := s; loop cur'' end
        | SOME (2, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.OperatorSetIdProto", "expected varint for version")
            else let val (v, cur'') = W.streamReadSigned64 cur' in ver := v; loop cur'' end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (#lim ctx, depth + 1, wt, cur'))
    in
      loop sub;
      addMetaBytes (ctx, 16);
      ({domain = !dom, version = !ver}, rest)
    end

  fun decodeDim (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : dim * W.stream_cursor =
    let
      val (sub, rest) = W.streamSubCursor (#lim ctx, depth, sc)
      val hasVal = ref false
      val dimVal = ref (IntInf.fromInt 0)
      val hasParam = ref false
      val dimParam = ref ""
      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.Dimension", "expected varint for dim_value")
            else
              let val (v, cur'') = W.streamReadSigned64 cur'
              in hasVal := true; dimVal := v; loop cur'' end
        | SOME (2, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.Dimension", "expected bytes for dim_param")
            else
              let val (s, cur'') = readBoundedString (ctx, cur')
              in hasParam := true; dimParam := s; loop cur'' end
        | SOME (3, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.Dimension", "expected bytes for denotation")
            else
              let val (_, cur'') = readBoundedString (ctx, cur')
              in loop cur'' end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (#lim ctx, depth + 1, wt, cur'))
      val () = loop sub
      val d =
        if !hasVal then DimValue (!dimVal)
        else if !hasParam then DimParam (!dimParam)
        else DimUnknown
    in
      (d, rest)
    end

  fun decodeShape (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : tensor_shape * W.stream_cursor =
    let
      val (sub, rest) = W.streamSubCursor (#lim ctx, depth, sc)
      val dimsRev = ref ([] : dim list)
      val count = ref 0
      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TensorShapeProto", "expected message for dim")
            else
              let
                val () =
                  if !count >= #maxRank (#lim ctx) then
                    E.limitError ("Onnx.TensorShapeProto", "tensor rank exceeds maxRank")
                  else count := !count + 1
                val (d, cur'') = decodeDim (ctx, depth + 1, cur')
              in
                dimsRev := d :: !dimsRev;
                loop cur''
              end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (#lim ctx, depth + 1, wt, cur'))
    in
      loop sub;
      (List.rev (!dimsRev), rest)
    end

  fun decodeTypeProto (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : type_proto * W.stream_cursor =
    let
      val (sub, rest) = W.streamSubCursor (#lim ctx, depth, sc)
      val kindRef : type_kind ref = ref TypeUndefined
      val denotRef = ref ""

      fun decodeTensorType cur =
        let
          val (tsub, trest) = W.streamSubCursor (#lim ctx, depth + 1, cur)
          val elemRef = ref DT_UNDEFINED
          val shapeRef : tensor_shape option ref = ref NONE
          fun tloop tc =
            case W.streamReadTag tc of
              NONE => ()
            | SOME (1, wt, tc') =>
                if wt <> W.wireVarint then E.formatError ("Onnx.TypeProto.Tensor", "expected varint for elem_type")
                else
                  let val (code, tc'') = W.streamReadSigned32Int tc'
                  in elemRef := dataTypeFromInt code; tloop tc'' end
            | SOME (2, wt, tc') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto.Tensor", "expected message for shape")
                else
                  let val (shp, tc'') = decodeShape (ctx, depth + 2, tc')
                  in shapeRef := SOME shp; tloop tc'' end
            | SOME (_, wt, tc') =>
                tloop (W.streamSkipField (#lim ctx, depth + 2, wt, tc'))
        in
          tloop tsub;
          (TypeTensor {elemType = !elemRef, shape = !shapeRef}, trest)
        end

      fun decodeSingleElemType (tagNum : int) cur =
        let
          val (ssub, srest) = W.streamSubCursor (#lim ctx, depth + 1, cur)
          val innerRef : type_proto ref = ref {kind = TypeUndefined, denotation = ""}
          fun sloop uc =
            case W.streamReadTag uc of
              NONE => ()
            | SOME (f, wt, uc') =>
                if f = tagNum then
                  if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto", "expected message for elem_type")
                  else
                    let val (tp, uc'') = decodeTypeProto (ctx, depth + 2, uc')
                    in innerRef := tp; sloop uc'' end
                else
                  sloop (W.streamSkipField (#lim ctx, depth + 2, wt, uc'))
        in
          sloop ssub;
          (!innerRef, srest)
        end

      fun decodeMapType cur =
        let
          val (msub, mrest) = W.streamSubCursor (#lim ctx, depth + 1, cur)
          val keyRef = ref DT_UNDEFINED
          val valRef : type_proto ref = ref {kind = TypeUndefined, denotation = ""}
          fun mloop mc =
            case W.streamReadTag mc of
              NONE => ()
            | SOME (1, wt, mc') =>
                if wt <> W.wireVarint then E.formatError ("Onnx.TypeProto.Map", "expected varint for key_type")
                else
                  let val (code, mc'') = W.streamReadSigned32Int mc'
                  in keyRef := dataTypeFromInt code; mloop mc'' end
            | SOME (2, wt, mc') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto.Map", "expected message for value_type")
                else
                  let val (tp, mc'') = decodeTypeProto (ctx, depth + 2, mc')
                  in valRef := tp; mloop mc'' end
            | SOME (_, wt, mc') =>
                mloop (W.streamSkipField (#lim ctx, depth + 2, wt, mc'))
        in
          mloop msub;
          (TypeMap {keyType = !keyRef, valueType = !valRef}, mrest)
        end

      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto", "expected message for tensor_type")
            else
              let val (k, cur'') = decodeTensorType cur'
              in kindRef := k; loop cur'' end
        | SOME (4, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto", "expected message for sequence_type")
            else
              let val (tp, cur'') = decodeSingleElemType 1 cur'
              in kindRef := TypeSequence tp; loop cur'' end
        | SOME (5, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto", "expected message for map_type")
            else
              let val (k, cur'') = decodeMapType cur'
              in kindRef := k; loop cur'' end
        | SOME (9, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto", "expected message for optional_type")
            else
              let val (tp, cur'') = decodeSingleElemType 1 cur'
              in kindRef := TypeOptional tp; loop cur'' end
        | SOME (6, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TypeProto", "expected bytes for denotation")
            else
              let val (s, cur'') = readBoundedString (ctx, cur')
              in denotRef := s; loop cur'' end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (#lim ctx, depth + 1, wt, cur'))
    in
      loop sub;
      ({kind = !kindRef, denotation = !denotRef}, rest)
    end

  fun decodeValueInfo (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : value_info * W.stream_cursor =
    let
      val (sub, rest) = W.streamSubCursor (#lim ctx, depth, sc)
      val nameRef = ref ""
      val typeRef : type_proto option ref = ref NONE
      val docRef = ref ""
      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ValueInfoProto", "expected bytes for name")
            else let val (s, cur'') = readBoundedString (ctx, cur') in nameRef := s; loop cur'' end
        | SOME (2, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ValueInfoProto", "expected message for type")
            else let val (tp, cur'') = decodeTypeProto (ctx, depth + 1, cur') in typeRef := SOME tp; loop cur'' end
        | SOME (3, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ValueInfoProto", "expected bytes for doc_string")
            else let val (s, cur'') = readBoundedString (ctx, cur') in docRef := s; loop cur'' end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (#lim ctx, depth + 1, wt, cur'))
    in
      loop sub;
      ({name = !nameRef, typeProto = !typeRef, docString = !docRef}, rest)
    end

  (* ---- Streamed TensorProto Helpers ---- *)

  fun validateTensorDimsPreAlloc (lim : L.limits, dims : IntInf.int list, dt : data_type) : IntInf.int =
    let
      val rk = List.length dims
      val () =
        if rk > #maxRank lim then
          E.limitError ("Onnx", "tensor rank " ^ Int.toString rk ^ " exceeds maxRank")
        else ()
      fun scan ([], hasZero, acc) =
            if hasZero then IntInf.fromInt 0 else acc
        | scan (d :: ds, hasZero, acc) =
            if IntInf.< (d, IntInf.fromInt 0) then
              E.formatError ("Onnx", "negative tensor dimension " ^ IntInf.toString d)
            else if IntInf.> (d, W.maxPlatformInt) then
              E.limitError ("Onnx", "tensor dimension " ^ IntInf.toString d ^ " exceeds platform int")
            else if d = IntInf.fromInt 0 then
              scan (ds, true, IntInf.fromInt 0)
            else if hasZero then
              scan (ds, true, IntInf.fromInt 0)
            else
              let
                val next = IntInf.* (acc, d)
              in
                if IntInf.> (next, #maxElements lim) then
                  E.limitError ("Onnx", "tensor element count exceeds maxElements")
                else
                  scan (ds, false, next)
              end
      val elems = scan (dims, false, IntInf.fromInt 1)
      val () =
        case dataTypeByteSize dt of
          NONE => ()
        | SOME bsz =>
            let val totalBytes = IntInf.* (elems, IntInf.fromInt bsz)
            in
              if IntInf.> (totalBytes, #maxTensorBytes lim) then
                E.limitError ("Onnx", "tensor declared byte size exceeds maxTensorBytes")
              else ()
            end
    in
      elems
    end

  fun streamReadPackedSigned64 (lim : L.limits, sc : W.stream_cursor, maxCount : IntInf.int)
    : IntInf.int list * W.stream_cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (maxCount, IntInf.fromInt 10))
      val (sub, rest) = W.streamSubCursor (lim, 0, sc)
      val rem = W.streamRemaining sub
      val len = W.checkIntRange ("Onnx.streamReadPackedSigned64", rem, maxBytes)
      val (bytes, _) = W.streamReadExact (sub, len)
      val c0 = W.toCursor ("Onnx.streamReadPackedSigned64", bytes)
      fun loop (cur, cnt, acc) =
        if W.P.isEmpty cur then (List.rev acc, rest)
        else if IntInf.>= (cnt, maxCount) then
          E.limitError ("Onnx", "packed int64 count exceeds limit")
        else
          let
            val (v, cur') = W.withPw "Onnx.streamReadPackedSigned64" (fn () => W.P.readSigned64 cur)
          in loop (cur', IntInf.+ (cnt, IntInf.fromInt 1), v :: acc) end
    in
      loop (c0, IntInf.fromInt 0, [])
    end

  fun streamReadPackedUnsigned64 (lim : L.limits, sc : W.stream_cursor, maxCount : IntInf.int)
    : IntInf.int list * W.stream_cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (maxCount, IntInf.fromInt 10))
      val (sub, rest) = W.streamSubCursor (lim, 0, sc)
      val rem = W.streamRemaining sub
      val len = W.checkIntRange ("Onnx.streamReadPackedUnsigned64", rem, maxBytes)
      val (bytes, _) = W.streamReadExact (sub, len)
      val c0 = W.toCursor ("Onnx.streamReadPackedUnsigned64", bytes)
      fun loop (cur, cnt, acc) =
        if W.P.isEmpty cur then (List.rev acc, rest)
        else if IntInf.>= (cnt, maxCount) then
          E.limitError ("Onnx", "packed uint64 count exceeds limit")
        else
          let
            val (v, cur') = W.withPw "Onnx.streamReadPackedUnsigned64" (fn () => W.P.readVarint cur)
          in loop (cur', IntInf.+ (cnt, IntInf.fromInt 1), v :: acc) end
    in
      loop (c0, IntInf.fromInt 0, [])
    end

  fun streamReadPackedSigned32 (lim : L.limits, sc : W.stream_cursor, maxCount : IntInf.int)
    : int list * W.stream_cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (maxCount, IntInf.fromInt 10))
      val (sub, rest) = W.streamSubCursor (lim, 0, sc)
      val rem = W.streamRemaining sub
      val len = W.checkIntRange ("Onnx.streamReadPackedSigned32", rem, maxBytes)
      val (bytes, _) = W.streamReadExact (sub, len)
      val c0 = W.toCursor ("Onnx.streamReadPackedSigned32", bytes)
      fun loop (cur, cnt, acc) =
        if W.P.isEmpty cur then (List.rev acc, rest)
        else if IntInf.>= (cnt, maxCount) then
          E.limitError ("Onnx", "packed int32 count exceeds limit")
        else
          let
            val (v32, cur') = W.withPw "Onnx.streamReadPackedSigned32" (fn () => W.P.readSigned32 cur)
            val v =
              Int32.toInt v32
              handle Overflow => E.formatError ("Onnx", "packed int32 exceeds platform int range")
          in loop (cur', IntInf.+ (cnt, IntInf.fromInt 1), v :: acc) end
    in
      loop (c0, IntInf.fromInt 0, [])
    end

  fun streamReadPackedFloat32 (lim : L.limits, sc : W.stream_cursor, maxCount : IntInf.int)
    : real list * W.stream_cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (maxCount, IntInf.fromInt 4))
      val (sub, rest) = W.streamSubCursor (lim, 0, sc)
      val rem = W.streamRemaining sub
      val () =
        if IntInf.mod (rem, IntInf.fromInt 4) <> IntInf.fromInt 0 then
          E.formatError ("Onnx", "packed float_data byte length not divisible by 4")
        else if IntInf.> (IntInf.div (rem, IntInf.fromInt 4), maxCount) then
          E.limitError ("Onnx", "packed float_data count exceeds maxElements")
        else ()
      val len = W.checkIntRange ("Onnx.streamReadPackedFloat32", rem, maxBytes)
      val (bytes, _) = W.streamReadExact (sub, len)
      val c0 = W.toCursor ("Onnx.streamReadPackedFloat32", bytes)
      fun loop (cur, acc) =
        if W.P.isEmpty cur then (List.rev acc, rest)
        else
          let val (v, cur') = W.withPw "Onnx.streamReadPackedFloat32" (fn () => W.P.readFloat32 cur)
          in loop (cur', v :: acc) end
    in
      loop (c0, [])
    end

  fun streamReadPackedFloat64 (lim : L.limits, sc : W.stream_cursor, maxCount : IntInf.int)
    : real list * W.stream_cursor =
    let
      val maxBytes = IntInf.min (#maxTensorBytes lim, IntInf.* (maxCount, IntInf.fromInt 8))
      val (sub, rest) = W.streamSubCursor (lim, 0, sc)
      val rem = W.streamRemaining sub
      val () =
        if IntInf.mod (rem, IntInf.fromInt 8) <> IntInf.fromInt 0 then
          E.formatError ("Onnx", "packed double_data byte length not divisible by 8")
        else if IntInf.> (IntInf.div (rem, IntInf.fromInt 8), maxCount) then
          E.limitError ("Onnx", "packed double_data count exceeds maxElements")
        else ()
      val len = W.checkIntRange ("Onnx.streamReadPackedFloat64", rem, maxBytes)
      val (bytes, _) = W.streamReadExact (sub, len)
      val c0 = W.toCursor ("Onnx.streamReadPackedFloat64", bytes)
      fun loop (cur, acc) =
        if W.P.isEmpty cur then (List.rev acc, rest)
        else
          let val (v, cur') = W.withPw "Onnx.streamReadPackedFloat64" (fn () => W.P.readFloat64 cur)
          in loop (cur', v :: acc) end
    in
      loop (c0, [])
    end

  fun decodeTensorProto (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : tensor_proto * W.stream_cursor =
    let
      val lim = #lim ctx
      val (sub, rest) = W.streamSubCursor (lim, depth, sc)
      val dimsRev = ref ([] : IntInf.int list)
      val dtRef = ref DT_UNDEFINED
      val nameRef = ref ""
      val docRef = ref ""
      val rawRef : Word8Vector.vector option ref = ref NONE
      val floatsRev = ref ([] : real list)
      val doublesRev = ref ([] : real list)
      val i32Rev = ref ([] : int list)
      val i64Rev = ref ([] : IntInf.int list)
      val u64Rev = ref ([] : IntInf.int list)
      val strRev = ref ([] : Word8Vector.vector list)
      val locRef = ref LOC_DEFAULT
      val extRev = ref ([] : (string * string) list)

      val rankCount = ref 0
      val elemCount = ref (IntInf.fromInt 0)
      fun addElemCount n =
        let val next = IntInf.+ (!elemCount, IntInf.fromInt n)
        in
          if IntInf.> (next, #maxElements lim) then
            E.limitError ("Onnx.TensorProto", "tensor numeric data exceeds maxElements")
          else elemCount := next
        end

      fun remTensorBytes () =
        IntInf.max (IntInf.fromInt 0, IntInf.- (#maxTensorBytes lim, !(#tensorBytes ctx)))
      fun remPackedElems itemSize =
        IntInf.min (
          IntInf.max (IntInf.fromInt 0, IntInf.- (#maxElements lim, !elemCount)),
          IntInf.div (remTensorBytes (), IntInf.fromInt itemSize))

      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt = W.wireVarint then
              let
                val () =
                  if !rankCount >= #maxRank lim then
                    E.limitError ("Onnx.TensorProto", "tensor rank exceeds maxRank")
                  else rankCount := !rankCount + 1
                val (d, cur'') = W.streamReadSigned64 cur'
              in
                dimsRev := d :: !dimsRev;
                loop cur''
              end
            else if wt = W.wireBytes then
              let
                val (ds, cur'') = streamReadPackedSigned64 (lim, cur', IntInf.fromInt (#maxRank lim - !rankCount))
              in
                rankCount := !rankCount + List.length ds;
                dimsRev := List.revAppend (ds, !dimsRev);
                loop cur''
              end
            else E.formatError ("Onnx.TensorProto", "invalid wire type for dims")
        | SOME (2, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.TensorProto", "expected varint for data_type")
            else let val (c, cur'') = W.streamReadSigned32Int cur' in dtRef := dataTypeFromInt c; loop cur'' end
        | SOME (3, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TensorProto", "expected message for segment")
            else loop (W.streamSkipField (lim, depth + 1, wt, cur'))
        | SOME (4, wt, cur') =>
            if wt = W.wireFixed32 then
              let
                val () = addElemCount 1
                val () = addTensorBytes (ctx, IntInf.fromInt 4)
                val (v, cur'') = W.streamReadFloat32 cur'
              in floatsRev := v :: !floatsRev; loop cur'' end
            else if wt = W.wireBytes then
              let
                val (vs, cur'') = streamReadPackedFloat32 (lim, cur', remPackedElems 4)
                val n = List.length vs
              in
                addElemCount n;
                addTensorBytes (ctx, IntInf.* (IntInf.fromInt n, IntInf.fromInt 4));
                floatsRev := List.revAppend (vs, !floatsRev);
                loop cur''
              end
            else E.formatError ("Onnx.TensorProto", "invalid wire type for float_data")
        | SOME (5, wt, cur') =>
            if wt = W.wireVarint then
              let
                val () = addElemCount 1
                val () = addTensorBytes (ctx, IntInf.fromInt 4)
                val (v, cur'') = W.streamReadSigned32Int cur'
              in i32Rev := v :: !i32Rev; loop cur'' end
            else if wt = W.wireBytes then
              let
                val (vs, cur'') = streamReadPackedSigned32 (lim, cur', remPackedElems 4)
                val n = List.length vs
              in
                addElemCount n;
                addTensorBytes (ctx, IntInf.* (IntInf.fromInt n, IntInf.fromInt 4));
                i32Rev := List.revAppend (vs, !i32Rev);
                loop cur''
              end
            else E.formatError ("Onnx.TensorProto", "invalid wire type for int32_data")
        | SOME (6, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TensorProto", "expected bytes for string_data")
            else
              let
                val () = addElemCount 1
                val (bs, cur'') = W.streamReadBytesBounded (remTensorBytes ()) cur'
                val () = addTensorBytes (ctx, IntInf.fromInt (Word8Vector.length bs))
              in strRev := bs :: !strRev; loop cur'' end
        | SOME (7, wt, cur') =>
            if wt = W.wireVarint then
              let
                val () = addElemCount 1
                val () = addTensorBytes (ctx, IntInf.fromInt 8)
                val (v, cur'') = W.streamReadSigned64 cur'
              in i64Rev := v :: !i64Rev; loop cur'' end
            else if wt = W.wireBytes then
              let
                val (vs, cur'') = streamReadPackedSigned64 (lim, cur', remPackedElems 8)
                val n = List.length vs
              in
                addElemCount n;
                addTensorBytes (ctx, IntInf.* (IntInf.fromInt n, IntInf.fromInt 8));
                i64Rev := List.revAppend (vs, !i64Rev);
                loop cur''
              end
            else E.formatError ("Onnx.TensorProto", "invalid wire type for int64_data")
        | SOME (8, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TensorProto", "expected bytes for name")
            else let val (s, cur'') = readBoundedString (ctx, cur') in nameRef := s; loop cur'' end
        | SOME (9, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TensorProto", "expected bytes for raw_data")
            else
              let
                val (bs, cur'') = W.streamReadBytesBounded (remTensorBytes ()) cur'
                val () = addTensorBytes (ctx, IntInf.fromInt (Word8Vector.length bs))
              in rawRef := SOME bs; loop cur'' end
        | SOME (10, wt, cur') =>
            if wt = W.wireFixed64 then
              let
                val () = addElemCount 1
                val () = addTensorBytes (ctx, IntInf.fromInt 8)
                val (v, cur'') = W.streamReadFloat64 cur'
              in doublesRev := v :: !doublesRev; loop cur'' end
            else if wt = W.wireBytes then
              let
                val (vs, cur'') = streamReadPackedFloat64 (lim, cur', remPackedElems 8)
                val n = List.length vs
              in
                addElemCount n;
                addTensorBytes (ctx, IntInf.* (IntInf.fromInt n, IntInf.fromInt 8));
                doublesRev := List.revAppend (vs, !doublesRev);
                loop cur''
              end
            else E.formatError ("Onnx.TensorProto", "invalid wire type for double_data")
        | SOME (11, wt, cur') =>
            if wt = W.wireVarint then
              let
                val () = addElemCount 1
                val () = addTensorBytes (ctx, IntInf.fromInt 8)
                val (v, cur'') = W.streamReadVarint cur'
              in u64Rev := v :: !u64Rev; loop cur'' end
            else if wt = W.wireBytes then
              let
                val (vs, cur'') = streamReadPackedUnsigned64 (lim, cur', remPackedElems 8)
                val n = List.length vs
              in
                addElemCount n;
                addTensorBytes (ctx, IntInf.* (IntInf.fromInt n, IntInf.fromInt 8));
                u64Rev := List.revAppend (vs, !u64Rev);
                loop cur''
              end
            else E.formatError ("Onnx.TensorProto", "invalid wire type for uint64_data")
        | SOME (12, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TensorProto", "expected bytes for doc_string")
            else let val (s, cur'') = readBoundedString (ctx, cur') in docRef := s; loop cur'' end
        | SOME (13, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.TensorProto", "expected message for external_data")
            else
              let
                val () = checkEntryCount (ctx, List.length (!extRev), "external_data")
                val (kv, cur'') = readStringEntry (ctx, depth + 1, cur')
              in extRev := kv :: !extRev; loop cur'' end
        | SOME (14, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.TensorProto", "expected varint for data_location")
            else
              let
                val (code, cur'') = W.streamReadSigned32Int cur'
                val loc =
                  case code of
                    0 => LOC_DEFAULT
                  | 1 => LOC_EXTERNAL
                  | _ => E.formatError ("Onnx.TensorProto", "unrecognized data_location " ^ Int.toString code)
              in locRef := loc; loop cur'' end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (lim, depth + 1, wt, cur'))

      val () = loop sub
      val dims = List.rev (!dimsRev)
      val _ = validateTensorDimsPreAlloc (lim, dims, !dtRef)
      val tp : tensor_proto = {
        dims = dims,
        dataType = !dtRef,
        name = !nameRef,
        rawData = !rawRef,
        floatData = List.rev (!floatsRev),
        doubleData = List.rev (!doublesRev),
        int32Data = List.rev (!i32Rev),
        int64Data = List.rev (!i64Rev),
        uint64Data = List.rev (!u64Rev),
        stringData = List.rev (!strRev),
        dataLocation = !locRef,
        externalData = List.rev (!extRev),
        docString = !docRef
      }
    in
      (tp, rest)
    end

  (* ---- Graph, Node & Attribute Decoding ---- *)

  fun decodeGraph (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : graph * W.stream_cursor =
    let
      val lim = #lim ctx
      val (sub, rest) = W.streamSubCursor (lim, depth, sc)
      val nodesRev = ref ([] : node list)
      val nameRef = ref ""
      val initsRev = ref ([] : tensor_proto list)
      val docRef = ref ""
      val inputsRev = ref ([] : value_info list)
      val outputsRev = ref ([] : value_info list)
      val valueInfosRev = ref ([] : value_info list)

      fun decodeAttribute (attrDepth : int, cur : W.stream_cursor) : attribute * W.stream_cursor =
        let
          val (asub, arest) = W.streamSubCursor (lim, attrDepth, cur)
          val aname = ref ""
          val adoc = ref ""
          val atype = ref 0
          val hasF = ref false
          val fVal = ref 0.0
          val hasI = ref false
          val iVal = ref (IntInf.fromInt 0)
          val hasS = ref false
          val sVal = ref ""
          val hasT = ref false
          val tVal = ref emptyTensor
          val hasG = ref false
          val gVal = ref emptyGraph
          val hasTp = ref false
          val tpVal : type_proto ref = ref {kind = TypeUndefined, denotation = ""}
          val fsRev = ref ([] : real list)
          val isRev = ref ([] : IntInf.int list)
          val ssRev = ref ([] : string list)
          val tsRev = ref ([] : tensor_proto list)
          val gsRev = ref ([] : graph list)
          val tpsRev = ref ([] : type_proto list)

          fun aloop c =
            case W.streamReadTag c of
              NONE => ()
            | SOME (1, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected bytes for name")
                else let val (s, c'') = readBoundedString (ctx, c') in aname := s; aloop c'' end
            | SOME (13, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected bytes for doc_string")
                else let val (s, c'') = readBoundedString (ctx, c') in adoc := s; aloop c'' end
            | SOME (20, wt, c') =>
                if wt <> W.wireVarint then E.formatError ("Onnx.AttributeProto", "expected varint for type")
                else let val (t, c'') = W.streamReadSigned32Int c' in atype := t; aloop c'' end
            | SOME (2, wt, c') =>
                if wt <> W.wireFixed32 then E.formatError ("Onnx.AttributeProto", "expected fixed32 for f")
                else let val (v, c'') = W.streamReadFloat32 c' in hasF := true; fVal := v; aloop c'' end
            | SOME (3, wt, c') =>
                if wt <> W.wireVarint then E.formatError ("Onnx.AttributeProto", "expected varint for i")
                else let val (v, c'') = W.streamReadSigned64 c' in hasI := true; iVal := v; aloop c'' end
            | SOME (4, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected bytes for s")
                else let val (v, c'') = readBoundedString (ctx, c') in hasS := true; sVal := v; aloop c'' end
            | SOME (5, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected message for t")
                else let val (v, c'') = decodeTensorProto (ctx, attrDepth + 1, c') in hasT := true; tVal := v; aloop c'' end
            | SOME (6, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected message for g")
                else let val (v, c'') = decodeGraph (ctx, attrDepth + 1, c') in hasG := true; gVal := v; aloop c'' end
            | SOME (24, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected message for tp")
                else let val (v, c'') = decodeTypeProto (ctx, attrDepth + 1, c') in hasTp := true; tpVal := v; aloop c'' end
            | SOME (7, wt, c') =>
                if wt = W.wireFixed32 then
                  let
                    val () = checkEntryCount (ctx, List.length (!fsRev), "floats")
                    val (v, c'') = W.streamReadFloat32 c'
                  in fsRev := v :: !fsRev; aloop c'' end
                else if wt = W.wireBytes then
                  let
                    val remEntries = Int.max (0, #maxEntries lim - List.length (!fsRev))
                    val (vs, c'') = streamReadPackedFloat32 (lim, c', IntInf.fromInt remEntries)
                  in fsRev := List.revAppend (vs, !fsRev); aloop c'' end
                else E.formatError ("Onnx.AttributeProto", "invalid wire type for floats")
            | SOME (8, wt, c') =>
                if wt = W.wireVarint then
                  let
                    val () = checkEntryCount (ctx, List.length (!isRev), "ints")
                    val (v, c'') = W.streamReadSigned64 c'
                  in isRev := v :: !isRev; aloop c'' end
                else if wt = W.wireBytes then
                  let
                    val remEntries = Int.max (0, #maxEntries lim - List.length (!isRev))
                    val (vs, c'') = streamReadPackedSigned64 (lim, c', IntInf.fromInt remEntries)
                  in isRev := List.revAppend (vs, !isRev); aloop c'' end
                else E.formatError ("Onnx.AttributeProto", "invalid wire type for ints")
            | SOME (9, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected bytes for strings")
                else
                  let
                    val () = checkEntryCount (ctx, List.length (!ssRev), "strings")
                    val (v, c'') = readBoundedString (ctx, c')
                  in ssRev := v :: !ssRev; aloop c'' end
            | SOME (10, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected message for tensors")
                else
                  let
                    val () = checkEntryCount (ctx, List.length (!tsRev), "tensors")
                    val (v, c'') = decodeTensorProto (ctx, attrDepth + 1, c')
                  in tsRev := v :: !tsRev; aloop c'' end
            | SOME (11, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected message for graphs")
                else
                  let
                    val () = checkEntryCount (ctx, List.length (!gsRev), "graphs")
                    val (v, c'') = decodeGraph (ctx, attrDepth + 1, c')
                  in gsRev := v :: !gsRev; aloop c'' end
            | SOME (25, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.AttributeProto", "expected message for type_protos")
                else
                  let
                    val () = checkEntryCount (ctx, List.length (!tpsRev), "type_protos")
                    val (v, c'') = decodeTypeProto (ctx, attrDepth + 1, c')
                  in tpsRev := v :: !tpsRev; aloop c'' end
            | SOME (_, wt, c') =>
                aloop (W.streamSkipField (lim, attrDepth + 1, wt, c'))

          val () = aloop asub
          val av =
            case !atype of
              1 => AttrFloat (!fVal)
            | 2 => AttrInt (!iVal)
            | 3 => AttrString (!sVal)
            | 4 => AttrTensor (!tVal)
            | 5 => AttrGraph (!gVal)
            | 6 => AttrFloats (List.rev (!fsRev))
            | 7 => AttrInts (List.rev (!isRev))
            | 8 => AttrStrings (List.rev (!ssRev))
            | 9 => AttrTensors (List.rev (!tsRev))
            | 10 => AttrGraphs (List.rev (!gsRev))
            | 13 => AttrTypeProto (!tpVal)
            | 14 => AttrTypeProtos (List.rev (!tpsRev))
            | 0 =>
                if !hasF then AttrFloat (!fVal)
                else if !hasI then AttrInt (!iVal)
                else if !hasS then AttrString (!sVal)
                else if !hasT then AttrTensor (!tVal)
                else if !hasG then AttrGraph (!gVal)
                else if !hasTp then AttrTypeProto (!tpVal)
                else if not (List.null (!fsRev)) then AttrFloats (List.rev (!fsRev))
                else if not (List.null (!isRev)) then AttrInts (List.rev (!isRev))
                else if not (List.null (!ssRev)) then AttrStrings (List.rev (!ssRev))
                else if not (List.null (!tsRev)) then AttrTensors (List.rev (!tsRev))
                else if not (List.null (!gsRev)) then AttrGraphs (List.rev (!gsRev))
                else if not (List.null (!tpsRev)) then AttrTypeProtos (List.rev (!tpsRev))
                else E.formatError ("Onnx.AttributeProto", "attribute '" ^ !aname ^ "' has UNDEFINED type and no payload")
            | t => E.unsupportedError ("Onnx.AttributeProto", "unsupported attribute type " ^ Int.toString t)
        in
          ({name = !aname, value = av, docString = !adoc}, arest)
        end

      fun decodeNode (nodeDepth : int, cur : W.stream_cursor) : node * W.stream_cursor =
        let
          val () = incNodeCount ctx
          val (nsub, nrest) = W.streamSubCursor (lim, nodeDepth, cur)
          val inRev = ref ([] : string list)
          val outRev = ref ([] : string list)
          val nname = ref ""
          val opType = ref ""
          val dom = ref ""
          val attrsRev = ref ([] : attribute list)
          val doc = ref ""

          fun nloop c =
            case W.streamReadTag c of
              NONE => ()
            | SOME (1, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.NodeProto", "expected bytes for input")
                else
                  let
                    val () = checkEntryCount (ctx, List.length (!inRev), "node.input")
                    val (s, c'') = readBoundedString (ctx, c')
                  in inRev := s :: !inRev; nloop c'' end
            | SOME (2, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.NodeProto", "expected bytes for output")
                else
                  let
                    val () = checkEntryCount (ctx, List.length (!outRev), "node.output")
                    val (s, c'') = readBoundedString (ctx, c')
                  in outRev := s :: !outRev; nloop c'' end
            | SOME (3, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.NodeProto", "expected bytes for name")
                else let val (s, c'') = readBoundedString (ctx, c') in nname := s; nloop c'' end
            | SOME (4, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.NodeProto", "expected bytes for op_type")
                else let val (s, c'') = readBoundedString (ctx, c') in opType := s; nloop c'' end
            | SOME (5, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.NodeProto", "expected message for attribute")
                else
                  let
                    val () = checkEntryCount (ctx, List.length (!attrsRev), "node.attribute")
                    val (a, c'') = decodeAttribute (nodeDepth + 1, c')
                  in attrsRev := a :: !attrsRev; nloop c'' end
            | SOME (6, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.NodeProto", "expected bytes for doc_string")
                else let val (s, c'') = readBoundedString (ctx, c') in doc := s; nloop c'' end
            | SOME (7, wt, c') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.NodeProto", "expected bytes for domain")
                else let val (s, c'') = readBoundedString (ctx, c') in dom := s; nloop c'' end
            | SOME (_, wt, c') =>
                nloop (W.streamSkipField (lim, nodeDepth + 1, wt, c'))
        in
          nloop nsub;
          ({
            input = List.rev (!inRev),
            output = List.rev (!outRev),
            name = !nname,
            opType = !opType,
            domain = !dom,
            attribute = List.rev (!attrsRev),
            docString = !doc
          }, nrest)
        end

      fun gloop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.GraphProto", "expected message for node")
            else
              let val (n, cur'') = decodeNode (depth + 1, cur')
              in nodesRev := n :: !nodesRev; gloop cur'' end
        | SOME (2, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.GraphProto", "expected bytes for name")
            else let val (s, cur'') = readBoundedString (ctx, cur') in nameRef := s; gloop cur'' end
        | SOME (5, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.GraphProto", "expected message for initializer")
            else
              let
                val () = checkEntryCount (ctx, List.length (!initsRev), "initializer")
                val (tp, cur'') = decodeTensorProto (ctx, depth + 1, cur')
              in initsRev := tp :: !initsRev; gloop cur'' end
        | SOME (10, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.GraphProto", "expected bytes for doc_string")
            else let val (s, cur'') = readBoundedString (ctx, cur') in docRef := s; gloop cur'' end
        | SOME (11, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.GraphProto", "expected message for input")
            else
              let
                val () = checkEntryCount (ctx, List.length (!inputsRev), "input")
                val (vi, cur'') = decodeValueInfo (ctx, depth + 1, cur')
              in inputsRev := vi :: !inputsRev; gloop cur'' end
        | SOME (12, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.GraphProto", "expected message for output")
            else
              let
                val () = checkEntryCount (ctx, List.length (!outputsRev), "output")
                val (vi, cur'') = decodeValueInfo (ctx, depth + 1, cur')
              in outputsRev := vi :: !outputsRev; gloop cur'' end
        | SOME (13, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.GraphProto", "expected message for value_info")
            else
              let
                val () = checkEntryCount (ctx, List.length (!valueInfosRev), "value_info")
                val (vi, cur'') = decodeValueInfo (ctx, depth + 1, cur')
              in valueInfosRev := vi :: !valueInfosRev; gloop cur'' end
        | SOME (_, wt, cur') =>
            gloop (W.streamSkipField (lim, depth + 1, wt, cur'))
    in
      gloop sub;
      ({
        name = !nameRef,
        node = List.rev (!nodesRev),
        initializer = List.rev (!initsRev),
        input = List.rev (!inputsRev),
        output = List.rev (!outputsRev),
        valueInfo = List.rev (!valueInfosRev),
        docString = !docRef
      }, rest)
    end

  fun decodeSource (lim : L.limits) (src : ByteSource.source) : model =
    let
      val ctx = newDecodeCtx lim
      val sc = W.streamFromSource src
      val irRef = ref (IntInf.fromInt 0)
      val opsetsRev = ref ([] : opset_id list)
      val prodName = ref ""
      val prodVer = ref ""
      val dom = ref ""
      val modVer = ref (IntInf.fromInt 0)
      val doc = ref ""
      val graphRef : graph option ref = ref NONE
      val metaRev = ref ([] : (string * string) list)

      fun mloop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.ModelProto", "expected varint for ir_version")
            else let val (v, cur'') = W.streamReadSigned64 cur' in irRef := v; mloop cur'' end
        | SOME (2, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ModelProto", "expected bytes for producer_name")
            else let val (s, cur'') = readBoundedString (ctx, cur') in prodName := s; mloop cur'' end
        | SOME (3, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ModelProto", "expected bytes for producer_version")
            else let val (s, cur'') = readBoundedString (ctx, cur') in prodVer := s; mloop cur'' end
        | SOME (4, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ModelProto", "expected bytes for domain")
            else let val (s, cur'') = readBoundedString (ctx, cur') in dom := s; mloop cur'' end
        | SOME (5, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.ModelProto", "expected varint for model_version")
            else let val (v, cur'') = W.streamReadSigned64 cur' in modVer := v; mloop cur'' end
        | SOME (6, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ModelProto", "expected bytes for doc_string")
            else let val (s, cur'') = readBoundedString (ctx, cur') in doc := s; mloop cur'' end
        | SOME (7, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ModelProto", "expected message for graph")
            else let val (g, cur'') = decodeGraph (ctx, 1, cur') in graphRef := SOME g; mloop cur'' end
        | SOME (8, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ModelProto", "expected message for opset_import")
            else
              let
                val () = checkEntryCount (ctx, List.length (!opsetsRev), "opset_import")
                val (os, cur'') = readOpsetId (ctx, 1, cur')
              in opsetsRev := os :: !opsetsRev; mloop cur'' end
        | SOME (14, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.ModelProto", "expected message for metadata_props")
            else
              let
                val () = checkEntryCount (ctx, List.length (!metaRev), "metadata_props")
                val (kv, cur'') = readStringEntry (ctx, 1, cur')
              in metaRev := kv :: !metaRev; mloop cur'' end
        | SOME (_, wt, cur') =>
            mloop (W.streamSkipField (lim, 1, wt, cur'))
    in
      mloop sc;
      {
        irVersion = !irRef,
        opsetImport = List.rev (!opsetsRev),
        producerName = !prodName,
        producerVersion = !prodVer,
        domain = !dom,
        modelVersion = !modVer,
        docString = !doc,
        graph = !graphRef,
        metadataProps = List.rev (!metaRev)
      }
    end

  fun decode (lim : L.limits) (bytes : Word8Vector.vector) : model =
    let
      val src = ByteSource.fromBytes bytes
      val m = decodeSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      m
    end

  (* ---- Streaming O(metadata) Model Inspection ---- *)

  fun inspectTensorSummary (ctx : decode_ctx, depth : int, sc : W.stream_cursor)
    : tensor_summary * W.stream_cursor =
    let
      val lim = #lim ctx
      val (sub, rest) = W.streamSubCursor (lim, depth, sc)
      val dimsRev = ref ([] : IntInf.int list)
      val dtRef = ref DT_UNDEFINED
      val nameRef = ref ""
      val locRef = ref LOC_DEFAULT
      val rawBytesRef = ref (IntInf.fromInt 0)
      val hasRawRef = ref false
      val rankCount = ref 0
      val unpackedElemsRef = ref (IntInf.fromInt 0)

      fun skipTensorPayload (elemBytesOpt : int option, wt : int, c : W.stream_cursor) : W.stream_cursor =
        if wt = W.wireBytes then
          let
            val (lenInf, c') = W.streamReadVarint c
            val () =
              if IntInf.> (lenInf, #maxTensorBytes lim) then
                E.limitError ("Onnx.inspectSource", "tensor payload exceeds maxTensorBytes")
              else ()
            val () = rawBytesRef := IntInf.+ (!rawBytesRef, lenInf)
          in
            W.streamSkipBytes (c', lenInf)
          end
        else
          let
            val nextElems = IntInf.+ (!unpackedElemsRef, IntInf.fromInt 1)
            val () =
              if IntInf.> (nextElems, #maxElements lim) then
                E.limitError ("Onnx.inspectSource", "tensor element count exceeds maxElements")
              else unpackedElemsRef := nextElems
            val () =
              case elemBytesOpt of
                SOME b => rawBytesRef := IntInf.+ (!rawBytesRef, IntInf.fromInt b)
              | NONE => ()
          in
            W.streamSkipField (lim, depth + 1, wt, c)
          end

      fun loop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt = W.wireVarint then
              let
                val () =
                  if !rankCount >= #maxRank lim then
                    E.limitError ("Onnx.inspectSource", "tensor rank exceeds maxRank")
                  else rankCount := !rankCount + 1
                val (d, cur'') = W.streamReadSigned64 cur'
              in dimsRev := d :: !dimsRev; loop cur'' end
            else if wt = W.wireBytes then
              let
                val (ds, cur'') = streamReadPackedSigned64 (lim, cur', IntInf.fromInt (#maxRank lim - !rankCount))
              in
                rankCount := !rankCount + List.length ds;
                dimsRev := List.revAppend (ds, !dimsRev);
                loop cur''
              end
            else E.formatError ("Onnx.inspectSource", "invalid wire type for TensorProto.dims")
        | SOME (2, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.inspectSource", "expected varint for data_type")
            else let val (c, cur'') = W.streamReadSigned32Int cur' in dtRef := dataTypeFromInt c; loop cur'' end
        | SOME (4, wt, cur') => loop (skipTensorPayload (SOME 4, wt, cur'))
        | SOME (5, wt, cur') => loop (skipTensorPayload (SOME 4, wt, cur'))
        | SOME (6, wt, cur') => loop (skipTensorPayload (NONE, wt, cur'))
        | SOME (7, wt, cur') => loop (skipTensorPayload (SOME 8, wt, cur'))
        | SOME (8, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for name")
            else let val (s, cur'') = readBoundedString (ctx, cur') in nameRef := s; loop cur'' end
        | SOME (9, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for raw_data")
            else
              let
                val (lenInf, cur'') = W.streamReadVarint cur'
                val () =
                  if IntInf.> (lenInf, #maxTensorBytes lim) then
                    E.limitError ("Onnx.inspectSource", "tensor raw_data exceeds maxTensorBytes")
                  else ()
              in
                hasRawRef := true;
                rawBytesRef := lenInf;
                loop (W.streamSkipBytes (cur'', lenInf))
              end
        | SOME (10, wt, cur') => loop (skipTensorPayload (SOME 8, wt, cur'))
        | SOME (11, wt, cur') => loop (skipTensorPayload (SOME 8, wt, cur'))
        | SOME (14, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.inspectSource", "expected varint for data_location")
            else
              let
                val (code, cur'') = W.streamReadSigned32Int cur'
                val loc =
                  case code of
                    0 => LOC_DEFAULT
                  | 1 => LOC_EXTERNAL
                  | _ => E.formatError ("Onnx.inspectSource", "unrecognized data_location")
              in locRef := loc; loop cur'' end
        | SOME (_, wt, cur') =>
            loop (W.streamSkipField (lim, depth + 1, wt, cur'))

      val () = loop sub
      val dims = List.rev (!dimsRev)
      val elems = validateTensorDimsPreAlloc (lim, dims, !dtRef)
      val byteSize =
        if !hasRawRef orelse IntInf.> (!rawBytesRef, IntInf.fromInt 0) then !rawBytesRef
        else
          case dataTypeByteSize (!dtRef) of
            SOME bsz => IntInf.* (elems, IntInf.fromInt bsz)
          | NONE => IntInf.fromInt 0
    in
      ({
        name = !nameRef,
        dataType = !dtRef,
        dims = dims,
        dataLocation = !locRef,
        byteSize = byteSize
      }, rest)
    end

  fun inspectGraph (ctx : decode_ctx, depth : int, sc : W.stream_cursor, isTop : bool)
    : string * int * string list * value_info list * value_info list * tensor_summary list * W.stream_cursor =
    let
      val lim = #lim ctx
      val (sub, rest) = W.streamSubCursor (lim, depth, sc)
      val gname = ref ""
      val localNodes = ref 0
      val opsRev = ref ([] : string list)
      val inputsRev = ref ([] : value_info list)
      val outputsRev = ref ([] : value_info list)
      val initsRev = ref ([] : tensor_summary list)

      fun addOp s =
        if s = "" orelse List.exists (fn x => x = s) (!opsRev) then ()
        else opsRev := s :: !opsRev

      fun inspectAttr (attrDepth : int, c : W.stream_cursor) : W.stream_cursor =
        let
          val (asub, arest) = W.streamSubCursor (lim, attrDepth, c)
          fun aloop ac =
            case W.streamReadTag ac of
              NONE => ()
            | SOME (5, wt, ac') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for attr.t")
                else let val (_, ac'') = inspectTensorSummary (ctx, attrDepth + 1, ac') in aloop ac'' end
            | SOME (6, wt, ac') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for attr.g")
                else let val (_, _, _, _, _, _, ac'') = inspectGraph (ctx, attrDepth + 1, ac', false) in aloop ac'' end
            | SOME (10, wt, ac') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for attr.tensors")
                else let val (_, ac'') = inspectTensorSummary (ctx, attrDepth + 1, ac') in aloop ac'' end
            | SOME (11, wt, ac') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for attr.graphs")
                else let val (_, _, _, _, _, _, ac'') = inspectGraph (ctx, attrDepth + 1, ac', false) in aloop ac'' end
            | SOME (_, wt, ac') =>
                aloop (W.streamSkipField (lim, attrDepth + 1, wt, ac'))
        in
          aloop asub;
          arest
        end

      fun inspectNode (nodeDepth : int, c : W.stream_cursor) : W.stream_cursor =
        let
          val () = incNodeCount ctx
          val () = localNodes := !localNodes + 1
          val (nsub, nrest) = W.streamSubCursor (lim, nodeDepth, c)
          fun nloop nc =
            case W.streamReadTag nc of
              NONE => ()
            | SOME (4, wt, nc') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for op_type")
                else let val (s, nc'') = readBoundedString (ctx, nc') in addOp s; nloop nc'' end
            | SOME (5, wt, nc') =>
                if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for attribute")
                else nloop (inspectAttr (nodeDepth + 1, nc'))
            | SOME (_, wt, nc') =>
                nloop (W.streamSkipField (lim, nodeDepth + 1, wt, nc'))
        in
          nloop nsub;
          nrest
        end

      fun gloop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for node")
            else gloop (inspectNode (depth + 1, cur'))
        | SOME (2, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for graph.name")
            else let val (s, cur'') = readBoundedString (ctx, cur') in if isTop then gname := s else (); gloop cur'' end
        | SOME (5, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for initializer")
            else
              let
                val () = checkEntryCount (ctx, List.length (!initsRev), "initializer")
                val (ts, cur'') = inspectTensorSummary (ctx, depth + 1, cur')
              in if isTop then initsRev := ts :: !initsRev else (); gloop cur'' end
        | SOME (11, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for input")
            else if isTop then
              let
                val () = checkEntryCount (ctx, List.length (!inputsRev), "input")
                val (vi, cur'') = decodeValueInfo (ctx, depth + 1, cur')
              in inputsRev := vi :: !inputsRev; gloop cur'' end
            else gloop (W.streamSkipField (lim, depth + 1, wt, cur'))
        | SOME (12, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for output")
            else if isTop then
              let
                val () = checkEntryCount (ctx, List.length (!outputsRev), "output")
                val (vi, cur'') = decodeValueInfo (ctx, depth + 1, cur')
              in outputsRev := vi :: !outputsRev; gloop cur'' end
            else gloop (W.streamSkipField (lim, depth + 1, wt, cur'))
        | SOME (_, wt, cur') =>
            gloop (W.streamSkipField (lim, depth + 1, wt, cur'))
    in
      gloop sub;
      (!gname, !localNodes, List.rev (!opsRev),
       List.rev (!inputsRev), List.rev (!outputsRev), List.rev (!initsRev), rest)
    end

  fun inspectSource (lim : L.limits) (src : ByteSource.source) : model_summary =
    let
      val ctx = newDecodeCtx lim
      val sc = W.streamFromSource src
      val irRef = ref (IntInf.fromInt 0)
      val opsetsRev = ref ([] : opset_id list)
      val prodName = ref ""
      val prodVer = ref ""
      val dom = ref ""
      val modVer = ref (IntInf.fromInt 0)
      val doc = ref ""
      val metaRev = ref ([] : (string * string) list)
      val gname = ref ""
      val nodeCount = ref 0
      val ops = ref ([] : string list)
      val inputs = ref ([] : value_info list)
      val outputs = ref ([] : value_info list)
      val inits = ref ([] : tensor_summary list)

      fun mloop cur =
        case W.streamReadTag cur of
          NONE => ()
        | SOME (1, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.inspectSource", "expected varint for ir_version")
            else let val (v, cur'') = W.streamReadSigned64 cur' in irRef := v; mloop cur'' end
        | SOME (2, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for producer_name")
            else let val (s, cur'') = readBoundedString (ctx, cur') in prodName := s; mloop cur'' end
        | SOME (3, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for producer_version")
            else let val (s, cur'') = readBoundedString (ctx, cur') in prodVer := s; mloop cur'' end
        | SOME (4, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for domain")
            else let val (s, cur'') = readBoundedString (ctx, cur') in dom := s; mloop cur'' end
        | SOME (5, wt, cur') =>
            if wt <> W.wireVarint then E.formatError ("Onnx.inspectSource", "expected varint for model_version")
            else let val (v, cur'') = W.streamReadSigned64 cur' in modVer := v; mloop cur'' end
        | SOME (6, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected bytes for doc_string")
            else let val (s, cur'') = readBoundedString (ctx, cur') in doc := s; mloop cur'' end
        | SOME (7, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for graph")
            else
              let
                val (gn, nc, os, ins, outs, insum, cur'') = inspectGraph (ctx, 1, cur', true)
              in
                gname := gn;
                nodeCount := nc;
                ops := os;
                inputs := ins;
                outputs := outs;
                inits := insum;
                mloop cur''
              end
        | SOME (8, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for opset_import")
            else
              let
                val () = checkEntryCount (ctx, List.length (!opsetsRev), "opset_import")
                val (os, cur'') = readOpsetId (ctx, 1, cur')
              in opsetsRev := os :: !opsetsRev; mloop cur'' end
        | SOME (14, wt, cur') =>
            if wt <> W.wireBytes then E.formatError ("Onnx.inspectSource", "expected message for metadata_props")
            else
              let
                val () = checkEntryCount (ctx, List.length (!metaRev), "metadata_props")
                val (kv, cur'') = readStringEntry (ctx, 1, cur')
              in metaRev := kv :: !metaRev; mloop cur'' end
        | SOME (_, wt, cur') =>
            mloop (W.streamSkipField (lim, 1, wt, cur'))
    in
      mloop sc;
      {
        irVersion = !irRef,
        opsetImport = List.rev (!opsetsRev),
        producerName = !prodName,
        producerVersion = !prodVer,
        domain = !dom,
        modelVersion = !modVer,
        docString = !doc,
        metadataProps = List.rev (!metaRev),
        graphName = !gname,
        nodeCount = !nodeCount,
        ops = !ops,
        inputs = !inputs,
        outputs = !outputs,
        initializers = !inits
      }
    end

  (* ---- Protobuf Encoding ---- *)

  fun writeStringEntry (buf : ByteBuf.t, fieldNum : int, (k : string, v : string)) : unit =
    let
      val sub = ByteBuf.new 32
      val () = if k <> "" then W.writeFieldString (sub, 1, k) else ()
      val () = if v <> "" then W.writeFieldString (sub, 2, v) else ()
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun writeOpsetId (buf : ByteBuf.t, fieldNum : int, {domain, version} : opset_id) : unit =
    let
      val sub = ByteBuf.new 32
      val () = if domain <> "" then W.writeFieldString (sub, 1, domain) else ()
      val () = W.writeFieldSigned64 (sub, 2, version)
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun writeDimension (buf : ByteBuf.t, fieldNum : int, d : dim) : unit =
    let
      val sub = ByteBuf.new 16
      val () =
        case d of
          DimValue v => W.writeFieldSigned64 (sub, 1, v)
        | DimParam s => W.writeFieldString (sub, 2, s)
        | DimUnknown => ()
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun writeShape (buf : ByteBuf.t, fieldNum : int, dims : tensor_shape) : unit =
    let
      val sub = ByteBuf.new 32
      val () = List.app (fn d => writeDimension (sub, 1, d)) dims
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun writeTypeProto (buf : ByteBuf.t, fieldNum : int, {kind, denotation} : type_proto) : unit =
    let
      val sub = ByteBuf.new 32
      val () =
        case kind of
          TypeUndefined => ()
        | TypeTensor {elemType, shape} =>
            let
              val tsub = ByteBuf.new 32
              val () = W.writeFieldInt (tsub, 1, dataTypeToInt elemType)
              val () =
                case shape of
                  NONE => ()
                | SOME shp => writeShape (tsub, 2, shp)
            in
              W.writeFieldBuf (sub, 1, tsub)
            end
        | TypeSequence elem =>
            let
              val ssub = ByteBuf.new 32
              val () = writeTypeProto (ssub, 1, elem)
            in
              W.writeFieldBuf (sub, 4, ssub)
            end
        | TypeMap {keyType, valueType} =>
            let
              val msub = ByteBuf.new 32
              val () = W.writeFieldInt (msub, 1, dataTypeToInt keyType)
              val () = writeTypeProto (msub, 2, valueType)
            in
              W.writeFieldBuf (sub, 5, msub)
            end
        | TypeOptional elem =>
            let
              val osub = ByteBuf.new 32
              val () = writeTypeProto (osub, 1, elem)
            in
              W.writeFieldBuf (sub, 9, osub)
            end
      val () = if denotation <> "" then W.writeFieldString (sub, 6, denotation) else ()
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun writeValueInfo (buf : ByteBuf.t, fieldNum : int, {name, typeProto, docString} : value_info) : unit =
    let
      val sub = ByteBuf.new 64
      val () = if name <> "" then W.writeFieldString (sub, 1, name) else ()
      val () =
        case typeProto of
          NONE => ()
        | SOME tp => writeTypeProto (sub, 2, tp)
      val () = if docString <> "" then W.writeFieldString (sub, 3, docString) else ()
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun writePackedSigned64 (buf : ByteBuf.t, fieldNum : int, xs : IntInf.int list) : unit =
    if List.null xs then ()
    else
      let
        val sub = ByteBuf.new (List.length xs * 4)
        val () = List.app (fn x => W.writeSigned64 (sub, x)) xs
      in
        W.writeFieldBuf (buf, fieldNum, sub)
      end

  fun writePackedUnsigned64 (buf : ByteBuf.t, fieldNum : int, xs : IntInf.int list) : unit =
    if List.null xs then ()
    else
      let
        val sub = ByteBuf.new (List.length xs * 4)
        val () = List.app (fn x => W.writeVarint (sub, x)) xs
      in
        W.writeFieldBuf (buf, fieldNum, sub)
      end

  fun writePackedSigned32 (buf : ByteBuf.t, fieldNum : int, xs : int list) : unit =
    if List.null xs then ()
    else
      let
        val sub = ByteBuf.new (List.length xs * 4)
        val () = List.app (fn x => W.writeSigned64 (sub, IntInf.fromInt x)) xs
      in
        W.writeFieldBuf (buf, fieldNum, sub)
      end

  fun writePackedFloat32 (buf : ByteBuf.t, fieldNum : int, xs : real list) : unit =
    if List.null xs then ()
    else
      let
        val sub = ByteBuf.new (List.length xs * 4)
        val () = List.app (fn x => ByteBuf.pushF32LE (sub, x)) xs
      in
        W.writeFieldBuf (buf, fieldNum, sub)
      end

  fun writePackedFloat64 (buf : ByteBuf.t, fieldNum : int, xs : real list) : unit =
    if List.null xs then ()
    else
      let
        val sub = ByteBuf.new (List.length xs * 8)
        val () = List.app (fn x => ByteBuf.pushF64LE (sub, x)) xs
      in
        W.writeFieldBuf (buf, fieldNum, sub)
      end

  fun writeTensorProto (buf : ByteBuf.t, fieldNum : int, tp : tensor_proto) : unit =
    let
      val sub = ByteBuf.new 128
      val () = writePackedSigned64 (sub, 1, #dims tp)
      val () =
        if #dataType tp <> DT_UNDEFINED then
          W.writeFieldInt (sub, 2, dataTypeToInt (#dataType tp))
        else ()
      val () = writePackedFloat32 (sub, 4, #floatData tp)
      val () = writePackedSigned32 (sub, 5, #int32Data tp)
      val () = List.app (fn v => W.writeFieldBytes (sub, 6, v)) (#stringData tp)
      val () = writePackedSigned64 (sub, 7, #int64Data tp)
      val () = if #name tp <> "" then W.writeFieldString (sub, 8, #name tp) else ()
      val () =
        case #rawData tp of
          NONE => ()
        | SOME v => W.writeFieldBytes (sub, 9, v)
      val () = writePackedFloat64 (sub, 10, #doubleData tp)
      val () = writePackedUnsigned64 (sub, 11, #uint64Data tp)
      val () = if #docString tp <> "" then W.writeFieldString (sub, 12, #docString tp) else ()
      val () = List.app (fn kv => writeStringEntry (sub, 13, kv)) (#externalData tp)
      val () =
        case #dataLocation tp of
          LOC_DEFAULT => ()
        | LOC_EXTERNAL => W.writeFieldInt (sub, 14, 1)
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun writeGraph (buf : ByteBuf.t, fieldNum : int, g : graph) : unit =
    let
      val sub = ByteBuf.new 256

      fun writeAttribute (nbuf : ByteBuf.t, afnum : int, {name, value, docString} : attribute) : unit =
        let
          val asub = ByteBuf.new 64
          val () = if name <> "" then W.writeFieldString (asub, 1, name) else ()
          val () =
            case value of
              AttrFloat r => (W.writeFieldInt (asub, 20, 1); W.writeFieldFloat32 (asub, 2, r))
            | AttrInt i => (W.writeFieldInt (asub, 20, 2); W.writeFieldSigned64 (asub, 3, i))
            | AttrString s => (W.writeFieldInt (asub, 20, 3); W.writeFieldString (asub, 4, s))
            | AttrTensor t => (W.writeFieldInt (asub, 20, 4); writeTensorProto (asub, 5, t))
            | AttrGraph gr => (W.writeFieldInt (asub, 20, 5); writeGraph (asub, 6, gr))
            | AttrFloats rs => (W.writeFieldInt (asub, 20, 6); writePackedFloat32 (asub, 7, rs))
            | AttrInts is => (W.writeFieldInt (asub, 20, 7); writePackedSigned64 (asub, 8, is))
            | AttrStrings ss => (W.writeFieldInt (asub, 20, 8); List.app (fn s => W.writeFieldString (asub, 9, s)) ss)
            | AttrTensors ts => (W.writeFieldInt (asub, 20, 9); List.app (fn t => writeTensorProto (asub, 10, t)) ts)
            | AttrGraphs gs => (W.writeFieldInt (asub, 20, 10); List.app (fn gr => writeGraph (asub, 11, gr)) gs)
            | AttrTypeProto tp => (W.writeFieldInt (asub, 20, 13); writeTypeProto (asub, 24, tp))
            | AttrTypeProtos tps => (W.writeFieldInt (asub, 20, 14); List.app (fn tp => writeTypeProto (asub, 25, tp)) tps)
          val () = if docString <> "" then W.writeFieldString (asub, 13, docString) else ()
        in
          W.writeFieldBuf (nbuf, afnum, asub)
        end

      fun writeNode (gbuf : ByteBuf.t, nfnum : int, n : node) : unit =
        let
          val nsub = ByteBuf.new 64
          val () = List.app (fn s => W.writeFieldString (nsub, 1, s)) (#input n)
          val () = List.app (fn s => W.writeFieldString (nsub, 2, s)) (#output n)
          val () = if #name n <> "" then W.writeFieldString (nsub, 3, #name n) else ()
          val () = if #opType n <> "" then W.writeFieldString (nsub, 4, #opType n) else ()
          val () = List.app (fn a => writeAttribute (nsub, 5, a)) (#attribute n)
          val () = if #docString n <> "" then W.writeFieldString (nsub, 6, #docString n) else ()
          val () = if #domain n <> "" then W.writeFieldString (nsub, 7, #domain n) else ()
        in
          W.writeFieldBuf (gbuf, nfnum, nsub)
        end

      val () = List.app (fn n => writeNode (sub, 1, n)) (#node g)
      val () = if #name g <> "" then W.writeFieldString (sub, 2, #name g) else ()
      val () = List.app (fn t => writeTensorProto (sub, 5, t)) (#initializer g)
      val () = if #docString g <> "" then W.writeFieldString (sub, 10, #docString g) else ()
      val () = List.app (fn vi => writeValueInfo (sub, 11, vi)) (#input g)
      val () = List.app (fn vi => writeValueInfo (sub, 12, vi)) (#output g)
      val () = List.app (fn vi => writeValueInfo (sub, 13, vi)) (#valueInfo g)
    in
      W.writeFieldBuf (buf, fieldNum, sub)
    end

  fun encode (m : model) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
      val () =
        if #irVersion m <> IntInf.fromInt 0 then
          W.writeFieldSigned64 (buf, 1, #irVersion m)
        else ()
      val () = if #producerName m <> "" then W.writeFieldString (buf, 2, #producerName m) else ()
      val () = if #producerVersion m <> "" then W.writeFieldString (buf, 3, #producerVersion m) else ()
      val () = if #domain m <> "" then W.writeFieldString (buf, 4, #domain m) else ()
      val () =
        if #modelVersion m <> IntInf.fromInt 0 then
          W.writeFieldSigned64 (buf, 5, #modelVersion m)
        else ()
      val () = if #docString m <> "" then W.writeFieldString (buf, 6, #docString m) else ()
      val () =
        case #graph m of
          NONE => ()
        | SOME g => writeGraph (buf, 7, g)
      val () = List.app (fn os => writeOpsetId (buf, 8, os)) (#opsetImport m)
      val () = List.app (fn kv => writeStringEntry (buf, 14, kv)) (#metadataProps m)
    in
      ByteBuf.toVector buf
    end

  fun readFile (lim : L.limits) (path : string) : model =
    let
      val src =
        ByteSource.fromFile path
        handle IO.Io {cause, ...} =>
          E.ioError ("Onnx.readFile", "failed to open '" ^ path ^ "': " ^ exnMessage cause)
      val m = decodeSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      m
    end

  fun writeFile (path : string, m : model) : unit =
    let
      val bytes = encode m
    in
      FileIo.writeBytesAtomic (path, bytes)
      handle IO.Io {cause, ...} =>
        E.ioError ("Onnx.writeFile", "failed to write '" ^ path ^ "': " ^ exnMessage cause)
    end

  (* ---- External Data Resolution with Canonical Path-Traversal Guard ---- *)

  fun hasNulByte (s : string) : bool =
    CharVector.exists (fn c => c = #"\000") s

  fun hasBackslash (s : string) : bool =
    CharVector.exists (fn c => c = #"\\") s

  fun parseNonNegIntInf (field : string, s : string) : IntInf.int =
    if s = "" orelse not (CharVector.all Char.isDigit s) then
      E.formatError ("Onnx.resolveExternalData", "invalid non-negative integer for external_data " ^ field)
    else
      case IntInf.fromString s of
        SOME n => n
      | NONE => E.formatError ("Onnx.resolveExternalData", "invalid integer for external_data " ^ field)

  fun stripTrailingSlash (p : string) : string =
    if String.size p > 1 andalso String.sub (p, String.size p - 1) = #"/" then
      stripTrailingSlash (String.substring (p, 0, String.size p - 1))
    else p

  fun resolveExternalData {baseDir : string, limits : L.limits} (tp : tensor_proto) : Word8Vector.vector =
    let
      val opName = "Onnx.resolveExternalData"
      val () =
        if #dataLocation tp <> LOC_EXTERNAL then
          E.formatError (opName, "tensor '" ^ #name tp ^ "' does not have LOC_EXTERNAL")
        else ()
      val () =
        if baseDir = "" orelse hasNulByte baseDir then
          E.formatError (opName, "invalid baseDir")
        else ()
      fun findExt key =
        case List.find (fn (k, _) => k = key) (#externalData tp) of
          SOME (_, v) => SOME v
        | NONE => NONE
      val locRaw =
        case findExt "location" of
          SOME s => s
        | NONE => E.formatError (opName, "missing external_data 'location'")
      val () =
        if locRaw = "" orelse hasNulByte locRaw orelse hasBackslash locRaw then
          E.formatError (opName, "invalid external_data location '" ^ locRaw ^ "'")
        else ()
      val parsed =
        OS.Path.fromString locRaw
        handle OS.Path.Path => E.formatError (opName, "malformed external_data location")
      val () =
        if #isAbs parsed orelse #vol parsed <> "" then
          E.formatError (opName, "external_data location must be relative: '" ^ locRaw ^ "'")
        else if List.null (#arcs parsed) then
          E.formatError (opName, "empty external_data location")
        else if List.exists (fn a => a = OS.Path.parentArc orelse a = "") (#arcs parsed) then
          E.formatError (opName, "path traversal or empty arc rejected in location '" ^ locRaw ^ "'")
        else ()

      val canonBaseRaw =
        OS.FileSys.fullPath baseDir
        handle OS.SysErr (msg, _) =>
          E.ioError (opName, "cannot resolve baseDir '" ^ baseDir ^ "': " ^ msg)
      val canonBase = stripTrailingSlash canonBaseRaw
      val () =
        if not (OS.FileSys.isDir canonBase handle OS.SysErr _ => false) then
          E.ioError (opName, "baseDir is not a directory: '" ^ baseDir ^ "'")
        else ()

      val joined = OS.Path.concat (canonBase, locRaw)
      fun checkAnySymlinkEscaping () =
        let
          fun walk (_, []) = false
            | walk (cur, a :: rest) =
                let
                  val next = OS.Path.concat (cur, a)
                  val isLnk = (OS.FileSys.isLink next) handle OS.SysErr _ => false
                in
                  if isLnk then true else walk (next, rest)
                end
        in
          walk (canonBase, #arcs parsed)
        end

      val canonTarget =
        (OS.FileSys.fullPath joined)
        handle OS.SysErr (msg, _) =>
          if checkAnySymlinkEscaping () then
            E.formatError (opName, "external_data symlink escapes baseDir or is dangling")
          else
            E.ioError (opName, "cannot resolve external_data file '" ^ locRaw ^ "': " ^ msg)

      val prefix = if canonBase = "/" then "/" else canonBase ^ "/"
      val () =
        if canonTarget = canonBase orelse not (String.isPrefix prefix canonTarget) then
          E.formatError (opName, "external_data path '" ^ locRaw ^ "' escapes baseDir")
        else if (OS.FileSys.isDir canonTarget handle OS.SysErr _ => false) then
          E.formatError (opName, "external_data target is a directory")
        else ()

      val offsetInf =
        case findExt "offset" of
          NONE => IntInf.fromInt 0
        | SOME s => parseNonNegIntInf ("offset", s)
      val lengthOpt =
        case findExt "length" of
          NONE => NONE
        | SOME s => SOME (parseNonNegIntInf ("length", s))

      val () =
        case dataTypeByteSize (#dataType tp) of
          SOME bsz =>
            let
              val intDims =
                List.map (fn d =>
                  if IntInf.< (d, IntInf.fromInt 0) then
                    E.formatError (opName, "negative external tensor dimension " ^ IntInf.toString d)
                  else
                    IntInf.toInt d
                    handle Overflow => E.limitError (opName, "external tensor dimension overflow")) (#dims tp)
            in
              L.validateTensorSize limits intDims bsz
            end
        | NONE => ()

      val src =
        ByteSource.fromFile canonTarget
        handle IO.Io {cause, ...} =>
          E.ioError (opName, "cannot open external_data file: " ^ exnMessage cause)
      val bytes =
        (let
           val fsize = ByteSource.size src
           val () =
             if IntInf.> (offsetInf, fsize) then
               E.formatError (opName, "external_data offset exceeds file size")
             else ()
           val avail = IntInf.- (fsize, offsetInf)
           val wantInf =
             case lengthOpt of
               NONE => avail
             | SOME l =>
                 if IntInf.> (l, avail) then
                   E.formatError (opName, "external_data length exceeds available bytes")
                 else l
           val wantInt = W.checkIntRange (opName, wantInf, #maxTensorBytes limits)
         in
           if wantInt = 0 then Word8Vector.fromList []
           else
             ByteSource.readExact (src, offsetInf, wantInt)
             handle IO.Io {cause, ...} =>
               E.ioError (opName, "failed reading external_data: " ^ exnMessage cause)
         end)
        handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      bytes
    end

  (* ---- Graph & Model Validation ---- *)

  fun validate (lim : L.limits) (m : model) : unit =
    let
      val opName = "Onnx.validate"
      val () =
        if IntInf.< (#irVersion m, IntInf.fromInt 3) orelse IntInf.> (#irVersion m, IntInf.fromInt 10) then
          E.formatError (opName,
            "ir_version " ^ IntInf.toString (#irVersion m) ^ " outside supported ONNX range [3, 10]")
        else ()
      val () =
        if List.null (#opsetImport m) then
          E.formatError (opName, "opset_import must not be empty")
        else
          List.app (fn {domain, version} =>
            if domain = "" orelse domain = "ai.onnx" then
              if IntInf.< (version, IntInf.fromInt 11) orelse IntInf.> (version, IntInf.fromInt 21) then
                E.formatError (opName,
                  "standard ONNX opset version " ^ IntInf.toString version ^ " outside supported range [11, 21]")
              else ()
            else if IntInf.< (version, IntInf.fromInt 1) then
              E.formatError (opName, "opset version must be positive")
            else ()) (#opsetImport m)
      val g =
        case #graph m of
          SOME g => g
        | NONE => E.formatError (opName, "model has no computation graph")

      val totalNodes = ref 0
      val totalTensorBytes = ref (IntInf.fromInt 0)

      fun validateTensor (tp : tensor_proto) : unit =
        let
          val elems = validateTensorDimsPreAlloc (lim, #dims tp, #dataType tp)
          val hasRaw = Option.isSome (#rawData tp)
          val typedCount =
            List.length (#floatData tp) + List.length (#doubleData tp)
            + List.length (#int32Data tp) + List.length (#int64Data tp)
            + List.length (#uint64Data tp) + List.length (#stringData tp)
          val () =
            if hasRaw andalso typedCount > 0 then
              E.formatError (opName, "tensor '" ^ #name tp ^ "' specifies both raw_data and typed data")
            else if #dataLocation tp = LOC_EXTERNAL andalso (hasRaw orelse typedCount > 0) then
              E.formatError (opName, "external tensor '" ^ #name tp ^ "' must not also carry inline data")
            else ()
          val byteSz =
            case #rawData tp of
              SOME v =>
                let
                  val vlen = IntInf.fromInt (Word8Vector.length v)
                  val () =
                    case dataTypeByteSize (#dataType tp) of
                      SOME bsz =>
                        let val expected = IntInf.* (elems, IntInf.fromInt bsz)
                        in
                          if vlen <> expected then
                            E.formatError (opName,
                              "tensor '" ^ #name tp ^ "' raw_data byte count "
                              ^ IntInf.toString vlen ^ " does not match dims * itemSize "
                              ^ IntInf.toString expected)
                          else ()
                        end
                    | NONE => ()
                in
                  vlen
                end
            | NONE =>
                if typedCount > 0 then
                  let
                    val expected =
                      case #dataType tp of
                        DT_COMPLEX64 => IntInf.* (elems, IntInf.fromInt 2)
                      | DT_COMPLEX128 => IntInf.* (elems, IntInf.fromInt 2)
                      | _ => elems
                    val () =
                      if IntInf.fromInt typedCount <> expected then
                        E.formatError (opName,
                          "tensor '" ^ #name tp ^ "' typed data count "
                          ^ Int.toString typedCount ^ " does not match dims count "
                          ^ IntInf.toString expected)
                      else ()
                  in
                    case dataTypeByteSize (#dataType tp) of
                      SOME bsz => IntInf.* (elems, IntInf.fromInt bsz)
                    | NONE => IntInf.fromInt 0
                  end
                else
                  case dataTypeByteSize (#dataType tp) of
                    SOME bsz => IntInf.* (elems, IntInf.fromInt bsz)
                  | NONE => IntInf.fromInt 0
          val () =
            if IntInf.> (byteSz, #maxTensorBytes lim) then
              E.limitError (opName, "tensor '" ^ #name tp ^ "' exceeds maxTensorBytes")
            else ()
        in
          if #dataLocation tp = LOC_DEFAULT then
            let val next = IntInf.+ (!totalTensorBytes, byteSz)
            in
              if IntInf.> (next, #maxTensorBytes lim) then
                E.limitError (opName, "cumulative tensor bytes exceed maxTensorBytes")
              else totalTensorBytes := next
            end
          else ()
        end

      fun validateType (depth : int, {kind, ...} : type_proto) : unit =
        let
          val () = W.checkDepth (lim, depth)
        in
          case kind of
            TypeUndefined => ()
          | TypeTensor {shape, ...} =>
              (case shape of
                 NONE => ()
               | SOME shp =>
                   if List.length shp > #maxRank lim then
                     E.limitError (opName, "value_info rank exceeds maxRank")
                   else
                     List.app (fn DimValue v =>
                       if IntInf.< (v, IntInf.fromInt 0) then
                         E.formatError (opName, "negative dim_value in value_info")
                       else () | _ => ()) shp)
          | TypeSequence inner => validateType (depth + 1, inner)
          | TypeMap {valueType, ...} => validateType (depth + 1, valueType)
          | TypeOptional inner => validateType (depth + 1, inner)
        end

      fun validateGraph (depth : int, gr : graph) : unit =
        let
          val () = W.checkDepth (lim, depth)
          val () = List.app validateTensor (#initializer gr)
          val () =
            List.app (fn vi =>
              case #typeProto vi of
                NONE => ()
              | SOME tp => validateType (depth + 1, tp))
              (#input gr @ #output gr @ #valueInfo gr)

          val nodes = #node gr
          val nCount = List.length nodes
          val () = totalNodes := !totalNodes + nCount
          val () =
            if !totalNodes > #maxNodes lim then
              E.limitError (opName, "graph node count exceeds maxNodes")
            else ()

          fun buildProducers ([], _, pmap) = pmap
            | buildProducers (nd :: rest, idx, pmap) =
                let
                  val pmap' =
                    List.foldl (fn (outName, acc) =>
                      if outName = "" then acc
                      else
                        case StringMap.find (acc, outName) of
                          SOME _ =>
                            E.formatError (opName, "duplicate output name '" ^ outName ^ "' in graph")
                        | NONE => StringMap.insert (acc, outName, idx)) pmap (#output nd)
                in
                  buildProducers (rest, idx + 1, pmap')
                end
          val prodMap = buildProducers (nodes, 0, StringMap.empty)
          fun collectGraphRefs (sg : graph) : StringSet.set =
            let
              fun walkN (n0 : node, acc : StringSet.set) : StringSet.set =
                let
                  val acc1 = List.foldl (fn (s, a) => if s = "" then a else StringSet.add (a, s)) acc (#input n0)
                in
                  List.foldl (fn ({value, ...}, a) =>
                    case value of
                      AttrGraph g1 => StringSet.union (a, collectGraphRefs g1)
                    | AttrGraphs gs => List.foldl (fn (g1, sa) => StringSet.union (sa, collectGraphRefs g1)) a gs
                    | _ => a) acc1 (#attribute n0)
                end
            in
              List.foldl walkN
                (List.foldl (fn (vi, a) => if #name vi = "" then a else StringSet.add (a, #name vi))
                  StringSet.empty (#output sg))
                (#node sg)
            end
          fun collectFreeRefs (sg : graph) : StringSet.set =
            let
              val refs = collectGraphRefs sg
              val loc0 = List.foldl (fn (vi, a) => if #name vi = "" then a else StringSet.add (a, #name vi))
                StringSet.empty (#input sg)
              val loc1 = List.foldl (fn (tp, a) => if #name tp = "" then a else StringSet.add (a, #name tp))
                loc0 (#initializer sg)
              val loc = List.foldl (fn (n0, a) =>
                List.foldl (fn (oName, s) => if oName = "" then s else StringSet.add (s, oName)) a (#output n0))
                loc1 (#node sg)
            in
              StringSet.difference (refs, loc)
            end
          val adj = Array.array (nCount, ([] : int list))
          val () =
            let
              fun walkEdges (_, []) = ()
                | walkEdges (dstIdx, nd :: rest) =
                    let
                      fun addEdge inName =
                        if inName = "" then ()
                        else
                          case StringMap.find (prodMap, inName) of
                            NONE => ()
                          | SOME srcIdx => Array.update (adj, srcIdx, dstIdx :: Array.sub (adj, srcIdx))
                      val () = List.app addEdge (#input nd)
                      val () =
                        List.app (fn {value, ...} =>
                          case value of
                            AttrGraph sg => StringSet.app addEdge (collectFreeRefs sg)
                          | AttrGraphs sgs => List.app (fn sg => StringSet.app addEdge (collectFreeRefs sg)) sgs
                          | _ => ()) (#attribute nd)
                    in
                      walkEdges (dstIdx + 1, rest)
                    end
            in
              walkEdges (0, nodes)
            end
          val () =
            case DigraphOrder.topoSortInt (nCount, fn u => Array.sub (adj, u)) of
              DigraphOrder.TopoOrder _ => ()
            | DigraphOrder.TopoCycle _ =>
                E.formatError (opName, "cyclic dependency detected in ONNX graph '" ^ #name gr ^ "'")
        in
          List.app (fn nd =>
            List.app (fn {value, ...} =>
              case value of
                AttrTensor t => validateTensor t
              | AttrTensors ts => List.app validateTensor ts
              | AttrGraph sg => validateGraph (depth + 1, sg)
              | AttrGraphs sgs => List.app (fn sg => validateGraph (depth + 1, sg)) sgs
              | AttrTypeProto tp => validateType (depth + 1, tp)
              | AttrTypeProtos tps => List.app (fn tp => validateType (depth + 1, tp)) tps
              | _ => ()) (#attribute nd)) nodes
        end
    in
      validateGraph (1, g)
    end

  (* ---- DynTensor.t Conversion ---- *)

  fun dimsToInts (opName : string, dims : IntInf.int list) : int list * int =
    let
      val shape =
        List.map (fn d =>
          if IntInf.< (d, IntInf.fromInt 0) then
            E.shapeError (opName, "negative tensor dimension " ^ IntInf.toString d)
          else
            IntInf.toInt d
            handle Overflow => E.limitError (opName, "tensor dimension exceeds platform int")) dims
      val elems =
        List.foldl (fn (d, acc) =>
          IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shape
        handle Overflow => E.limitError (opName, "tensor size overflow")
      val elemsInt =
        IntInf.toInt elems
        handle Overflow => E.limitError (opName, "tensor element count exceeds platform int")
    in
      (shape, elemsInt)
    end

  fun normalizeBoolBytes (v : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.tabulate (Word8Vector.length v, fn i =>
      if Word8Vector.sub (v, i) = 0w0 then 0w0 else 0w1)

  val maxU32Inf : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 32), IntInf.fromInt 1)
  val maxU64Inf : IntInf.int = IntInf.- (IntInf.pow (IntInf.fromInt 2, 64), IntInf.fromInt 1)

  fun toDynTensor (tp : tensor_proto) : DynTensor.t =
    let
      val opName = "Onnx.toDynTensor"
      val () =
        if #dataLocation tp = LOC_EXTERNAL then
          E.formatError (opName, "cannot convert unresolved LOC_EXTERNAL tensor '" ^ #name tp ^ "'")
        else ()
      val (shape, elems) = dimsToInts (opName, #dims tp)
      val elemsInf = IntInf.fromInt elems
      val dt = #dataType tp
    in
      case #rawData tp of
        SOME bytes =>
          let
            val bsz =
              case dataTypeByteSize dt of
                SOME b => b
              | NONE => E.unsupportedError (opName, "unsupported raw_data dtype " ^ dataTypeToString dt)
            val expectedInf = IntInf.* (elemsInf, IntInf.fromInt bsz)
            val actualInf = IntInf.fromInt (Word8Vector.length bytes)
            val () =
              if actualInf <> expectedInf then
                E.formatError (opName,
                  "raw_data byte length " ^ IntInf.toString actualInf
                  ^ " does not match expected " ^ IntInf.toString expectedInf)
              else ()
          in
            case dt of
              DT_FLOAT => DynTensor.F32 (Tensor.fromBytes TensorDtype.f32 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_DOUBLE => DynTensor.F64 (Tensor.fromBytes TensorDtype.f64 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_FLOAT16 => DynTensor.F16 (Tensor.fromBytes TensorDtype.f16 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_BFLOAT16 => DynTensor.BF16 (Tensor.fromBytes TensorDtype.bf16 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_INT8 => DynTensor.I8 (Tensor.fromBytes TensorDtype.i8 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_UINT8 => DynTensor.U8 (Tensor.fromBytes TensorDtype.u8 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_INT16 => DynTensor.I16 (Tensor.fromBytes TensorDtype.i16 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_UINT16 => DynTensor.U16 (Tensor.fromBytes TensorDtype.u16 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_INT32 => DynTensor.I32 (Tensor.fromBytes TensorDtype.i32 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_UINT32 => DynTensor.U32 (Tensor.fromBytes TensorDtype.u32 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_INT64 => DynTensor.I64 (Tensor.fromBytes TensorDtype.i64 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_UINT64 => DynTensor.U64 (Tensor.fromBytes TensorDtype.u64 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_BOOL => DynTensor.Bool (Tensor.fromBytes TensorDtype.bool {shape = shape, order = Tensor.COrder, bytes = normalizeBoolBytes bytes})
            | DT_COMPLEX64 => DynTensor.C64 (Tensor.fromBytes TensorDtype.c64 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | DT_COMPLEX128 => DynTensor.C128 (Tensor.fromBytes TensorDtype.c128 {shape = shape, order = Tensor.COrder, bytes = bytes})
            | _ => E.unsupportedError (opName, "unsupported dtype " ^ dataTypeToString dt)
          end
      | NONE =>
          let
            fun checkLen (xs : 'a list, expected : IntInf.int, field : string) =
              let val got = IntInf.fromInt (List.length xs)
              in
                if got <> expected then
                  E.formatError (opName,
                    field ^ " length " ^ IntInf.toString got
                    ^ " does not match expected " ^ IntInf.toString expected)
                else ()
              end
            fun toHalfWord (n : int) : Word16.word =
              if n < ~32768 orelse n > 65535 then
                E.formatError (opName, "int32_data element out of 16-bit float range: " ^ Int.toString n)
              else Word16.fromInt n
            fun toI8 (n : int) : Int8.int =
              Int8.fromInt n
              handle Overflow => E.formatError (opName, "int32_data element out of INT8 range: " ^ Int.toString n)
            fun toU8 (n : int) : Word8.word =
              if n < 0 orelse n > 255 then
                E.formatError (opName, "int32_data element out of UINT8 range: " ^ Int.toString n)
              else Word8.fromInt n
            fun toI16 (n : int) : Int16.int =
              Int16.fromInt n
              handle Overflow => E.formatError (opName, "int32_data element out of INT16 range: " ^ Int.toString n)
            fun toU16 (n : int) : Word16.word =
              if n < 0 orelse n > 65535 then
                E.formatError (opName, "int32_data element out of UINT16 range: " ^ Int.toString n)
              else Word16.fromInt n
            fun toI32 (n : int) : Int32.int =
              Int32.fromInt n
              handle Overflow => E.formatError (opName, "int32_data element out of INT32 range: " ^ Int.toString n)
            fun toU32 (n : IntInf.int) : Word32.word =
              if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, maxU32Inf) then
                E.formatError (opName, "uint64_data element out of UINT32 range: " ^ IntInf.toString n)
              else Word32.fromLargeInt n
            fun toI64 (n : IntInf.int) : Int64.int =
              Int64.fromLarge n
              handle Overflow => E.formatError (opName, "int64_data element out of INT64 range: " ^ IntInf.toString n)
            fun toU64 (n : IntInf.int) : Word64.word =
              if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.> (n, maxU64Inf) then
                E.formatError (opName, "uint64_data element out of UINT64 range: " ^ IntInf.toString n)
              else Word64.fromLargeInt n
          in
            case dt of
              DT_FLOAT =>
                (checkLen (#floatData tp, elemsInf, "float_data");
                 DynTensor.F32 (Tensor.fromList TensorDtype.f32
                   (shape, List.map (fn r => Real32.fromLarge IEEEReal.TO_NEAREST r) (#floatData tp))))
            | DT_DOUBLE =>
                (checkLen (#doubleData tp, elemsInf, "double_data");
                 DynTensor.F64 (Tensor.fromList TensorDtype.f64 (shape, #doubleData tp)))
            | DT_FLOAT16 =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.F16 (Tensor.fromList TensorDtype.f16
                   (shape, List.map (fn n => TensorDtype.Float16.fromBits (toHalfWord n)) (#int32Data tp))))
            | DT_BFLOAT16 =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.BF16 (Tensor.fromList TensorDtype.bf16
                   (shape, List.map (fn n => TensorDtype.BFloat16.fromBits (toHalfWord n)) (#int32Data tp))))
            | DT_INT8 =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.I8 (Tensor.fromList TensorDtype.i8 (shape, List.map toI8 (#int32Data tp))))
            | DT_UINT8 =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.U8 (Tensor.fromList TensorDtype.u8 (shape, List.map toU8 (#int32Data tp))))
            | DT_INT16 =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.I16 (Tensor.fromList TensorDtype.i16 (shape, List.map toI16 (#int32Data tp))))
            | DT_UINT16 =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.U16 (Tensor.fromList TensorDtype.u16 (shape, List.map toU16 (#int32Data tp))))
            | DT_INT32 =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.I32 (Tensor.fromList TensorDtype.i32 (shape, List.map toI32 (#int32Data tp))))
            | DT_UINT32 =>
                (checkLen (#uint64Data tp, elemsInf, "uint64_data");
                 DynTensor.U32 (Tensor.fromList TensorDtype.u32 (shape, List.map toU32 (#uint64Data tp))))
            | DT_INT64 =>
                (checkLen (#int64Data tp, elemsInf, "int64_data");
                 DynTensor.I64 (Tensor.fromList TensorDtype.i64 (shape, List.map toI64 (#int64Data tp))))
            | DT_UINT64 =>
                (checkLen (#uint64Data tp, elemsInf, "uint64_data");
                 DynTensor.U64 (Tensor.fromList TensorDtype.u64 (shape, List.map toU64 (#uint64Data tp))))
            | DT_BOOL =>
                (checkLen (#int32Data tp, elemsInf, "int32_data");
                 DynTensor.Bool (Tensor.fromList TensorDtype.bool (shape, List.map (fn n => n <> 0) (#int32Data tp))))
            | DT_COMPLEX64 =>
                let
                  val () = checkLen (#floatData tp, IntInf.* (elemsInf, IntInf.fromInt 2), "float_data")
                  fun pairs [] = []
                    | pairs (r :: i :: rest) =
                        {re = Real32.fromLarge IEEEReal.TO_NEAREST r,
                         im = Real32.fromLarge IEEEReal.TO_NEAREST i} :: pairs rest
                    | pairs _ = E.formatError (opName, "odd float_data length for COMPLEX64")
                in
                  DynTensor.C64 (Tensor.fromList TensorDtype.c64 (shape, pairs (#floatData tp)))
                end
            | DT_COMPLEX128 =>
                let
                  val () = checkLen (#doubleData tp, IntInf.* (elemsInf, IntInf.fromInt 2), "double_data")
                  fun pairs [] = []
                    | pairs (r :: i :: rest) = {re = r, im = i} :: pairs rest
                    | pairs _ = E.formatError (opName, "odd double_data length for COMPLEX128")
                in
                  DynTensor.C128 (Tensor.fromList TensorDtype.c128 (shape, pairs (#doubleData tp)))
                end
            | _ => E.unsupportedError (opName, "unsupported dtype " ^ dataTypeToString dt)
          end
    end

  fun fromDynTensor (name : string) (dyn : DynTensor.t) : tensor_proto =
    let
      val (dt, bytes) =
        case dyn of
          DynTensor.F64 t => (DT_DOUBLE, Tensor.toCompactBytes t)
        | DynTensor.F32 t => (DT_FLOAT, Tensor.toCompactBytes t)
        | DynTensor.F16 t => (DT_FLOAT16, Tensor.toCompactBytes t)
        | DynTensor.BF16 t => (DT_BFLOAT16, Tensor.toCompactBytes t)
        | DynTensor.I64 t => (DT_INT64, Tensor.toCompactBytes t)
        | DynTensor.I32 t => (DT_INT32, Tensor.toCompactBytes t)
        | DynTensor.I16 t => (DT_INT16, Tensor.toCompactBytes t)
        | DynTensor.I8 t => (DT_INT8, Tensor.toCompactBytes t)
        | DynTensor.U64 t => (DT_UINT64, Tensor.toCompactBytes t)
        | DynTensor.U32 t => (DT_UINT32, Tensor.toCompactBytes t)
        | DynTensor.U16 t => (DT_UINT16, Tensor.toCompactBytes t)
        | DynTensor.U8 t => (DT_UINT8, Tensor.toCompactBytes t)
        | DynTensor.Bool t => (DT_BOOL, Tensor.toCompactBytes t)
        | DynTensor.C64 t => (DT_COMPLEX64, Tensor.toCompactBytes t)
        | DynTensor.C128 t => (DT_COMPLEX128, Tensor.toCompactBytes t)
        | d =>
            E.unsupportedError ("Onnx.fromDynTensor",
              "unsupported DynTensor dtype " ^ TensorDtype.idName (DynTensor.dtypeId d))
      val dims = List.map IntInf.fromInt (DynTensor.shape dyn)
    in
      {
        dims = dims,
        dataType = dt,
        name = name,
        rawData = SOME bytes,
        floatData = [],
        doubleData = [],
        int32Data = [],
        int64Data = [],
        uint64Data = [],
        stringData = [],
        dataLocation = LOC_DEFAULT,
        externalData = [],
        docString = ""
      }
    end
end
