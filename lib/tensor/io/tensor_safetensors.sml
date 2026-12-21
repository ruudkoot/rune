(* Pure-SML HuggingFace `.safetensors` codec with strict JSON header validation,
   zero-overlap/no-hole span verification, and pre-allocation bomb bounds.

   Implements: TENSOR_SAFETENSORS *)
structure TensorSafetensors :> TENSOR_SAFETENSORS =
struct
  type entry_info = {
    name : string,
    dtype : TensorDtype.dtype_id,
    shape : int list,
    startOffset : IntInf.int,
    endOffset : IntInf.int
  }

  type file_header = {
    metadata : (string * string) list,
    entries : entry_info list
  }

  (* ---- Dtype Mapping ---- *)

  fun parseDtypeStr (s : string) : TensorDtype.dtype_id * int =
    let
      val id =
        case s of
          "F64" => TensorDtype.F64
        | "F32" => TensorDtype.F32
        | "F16" => TensorDtype.F16
        | "BF16" => TensorDtype.BF16
        | "I64" => TensorDtype.I64
        | "I32" => TensorDtype.I32
        | "I16" => TensorDtype.I16
        | "I8" => TensorDtype.I8
        | "U64" => TensorDtype.U64
        | "U32" => TensorDtype.U32
        | "U16" => TensorDtype.U16
        | "U8" => TensorDtype.U8
        | "BOOL" => TensorDtype.Bool
        | _ => TensorError.fail (TensorError.UnsupportedDtype,
                 "safetensors: unsupported dtype '" ^ s ^ "'")
      val sz =
        case TensorDtype.itemSize id of
          SOME k => k
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "safetensors: boxed dtype unsupported")
    in
      (id, sz)
    end

  fun dtypeToStr (id : TensorDtype.dtype_id) : string =
    case id of
      TensorDtype.F64 => "F64"
    | TensorDtype.F32 => "F32"
    | TensorDtype.F16 => "F16"
    | TensorDtype.BF16 => "BF16"
    | TensorDtype.I64 => "I64"
    | TensorDtype.I32 => "I32"
    | TensorDtype.I16 => "I16"
    | TensorDtype.I8 => "I8"
    | TensorDtype.U64 => "U64"
    | TensorDtype.U32 => "U32"
    | TensorDtype.U16 => "U16"
    | TensorDtype.U8 => "U8"
    | TensorDtype.Bool => "BOOL"
    | _ => TensorError.fail (TensorError.UnsupportedDtype,
             "safetensors: unsupported dtype " ^ TensorDtype.idName id)

  (* ---- Header Parsing & Validation ---- *)

  fun sortEntriesByStart (xs : entry_info list) : entry_info list =
    let
      fun cmp (a : entry_info, b : entry_info) =
        case IntInf.compare (#startOffset a, #startOffset b) of
          EQUAL => IntInf.compare (#endOffset a, #endOffset b)
        | ord => ord
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmp (x, y) <> GREATER then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let val mid = List.length ys div 2
            in merge (msort (List.take (ys, mid)), msort (List.drop (ys, mid))) end
    in
      msort xs
    end

  fun validateHeaderLen (lim : TensorError.limits, totalSize : IntInf.int, lenBytes : Word8Vector.vector) : int =
    let
      val hdrLenInf = Binary.getU64LE (lenBytes, 0)
      val () =
        if IntInf.<= (hdrLenInf, IntInf.fromInt 0) then
          TensorError.fail (TensorError.InvalidFormat, "safetensors: header size must be positive")
        else if IntInf.> (hdrLenInf, IntInf.fromInt (#maxHeaderBytes lim)) then
          TensorError.fail (TensorError.LimitExceeded,
            "safetensors: header size " ^ IntInf.toString hdrLenInf ^ " exceeds maxHeaderBytes "
            ^ Int.toString (#maxHeaderBytes lim))
        else if IntInf.< (totalSize, IntInf.+ (IntInf.fromInt 8, hdrLenInf)) then
          TensorError.fail (TensorError.InvalidFormat, "safetensors: truncated JSON header")
        else ()
    in
      IntInf.toInt hdrLenInf
    end

  fun parseAndValidateJson (lim : TensorError.limits, hdrLen : int, totalBytes : IntInf.int,
                            hdrBytes : Word8Vector.vector) : file_header =
    let
      val jsonVal =
        Json.parseBytes JsonConfig.default hdrBytes
        handle JsonPos.JsonError err =>
          TensorError.fail (TensorError.InvalidFormat,
            "safetensors: malformed JSON header: " ^ #message err)
      val members =
        case Json.toObject jsonVal of
          SOME ms => ms
        | NONE => TensorError.fail (TensorError.InvalidFormat, "safetensors: top-level JSON must be an object")

      val payloadAvail = IntInf.- (totalBytes, IntInf.fromInt (8 + hdrLen))
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823

      fun parseMetadata (v : Json.value) : (string * string) list =
        case Json.toObject v of
          NONE => TensorError.fail (TensorError.InvalidFormat, "safetensors: __metadata__ must be an object")
        | SOME kvs =>
            List.map (fn (k, mv) =>
              case Json.toStringVal mv of
                SOME s => (k, s)
              | NONE => TensorError.fail (TensorError.InvalidFormat,
                          "safetensors: __metadata__ value for '" ^ k ^ "' must be a string")) kvs

      fun parseEntry (name : string, v : Json.value) : entry_info * IntInf.int =
        let
          val _ =
            case Json.toObject v of
              SOME _ => ()
            | NONE => TensorError.fail (TensorError.InvalidFormat,
                        "safetensors: tensor '" ^ name ^ "' descriptor must be an object")
          val dtypeStr =
            case Option.mapPartial Json.toStringVal (Json.member ("dtype", v)) of
              SOME s => s
            | NONE => TensorError.fail (TensorError.InvalidFormat,
                        "safetensors: tensor '" ^ name ^ "' missing string 'dtype'")
          val (dtId, itemSz) = parseDtypeStr dtypeStr
          val shapeVals =
            case Option.mapPartial Json.toArray (Json.member ("shape", v)) of
              SOME xs => xs
            | NONE => TensorError.fail (TensorError.InvalidFormat,
                        "safetensors: tensor '" ^ name ^ "' missing array 'shape'")
          val rk = List.length shapeVals
          val () =
            if rk > #maxRank lim then
              TensorError.fail (TensorError.LimitExceeded,
                "safetensors: tensor '" ^ name ^ "' rank exceeds maxRank")
            else ()
          val shape =
            List.map (fn sv =>
              case Json.toIntInf sv of
                NONE => TensorError.fail (TensorError.InvalidFormat,
                          "safetensors: tensor '" ^ name ^ "' has non-integer shape dimension")
              | SOME d =>
                  if IntInf.< (d, IntInf.fromInt 0) then
                    TensorError.fail (TensorError.InvalidFormat,
                      "safetensors: tensor '" ^ name ^ "' has negative dimension")
                  else if IntInf.> (d, #maxElements lim) orelse IntInf.> (d, maxIntInf) then
                    TensorError.fail (TensorError.LimitExceeded,
                      "safetensors: tensor '" ^ name ^ "' dimension exceeds limits")
                  else IntInf.toInt d) shapeVals
          val numElems =
            List.foldl (fn (d, acc) =>
              let val p = IntInf.* (acc, IntInf.fromInt d)
              in
                if IntInf.> (p, #maxElements lim) then
                  TensorError.fail (TensorError.LimitExceeded,
                    "safetensors: tensor '" ^ name ^ "' element count exceeds maxElements")
                else p
              end) (IntInf.fromInt 1) shape
          val expectedBytes = IntInf.* (numElems, IntInf.fromInt itemSz)
          val () =
            if IntInf.> (expectedBytes, #maxBytes lim) then
              TensorError.fail (TensorError.LimitExceeded,
                "safetensors: tensor '" ^ name ^ "' byte size exceeds maxBytes")
            else ()
          val (startOff, endOff) =
            case Option.mapPartial Json.toArray (Json.member ("data_offsets", v)) of
              SOME [sVal, eVal] =>
                (case (Json.toIntInf sVal, Json.toIntInf eVal) of
                   (SOME s, SOME e) => (s, e)
                 | _ => TensorError.fail (TensorError.InvalidFormat,
                          "safetensors: tensor '" ^ name ^ "' data_offsets must be integers"))
            | _ => TensorError.fail (TensorError.InvalidFormat,
                     "safetensors: tensor '" ^ name ^ "' data_offsets must be a 2-element array")
          val () =
            if IntInf.< (startOff, IntInf.fromInt 0) orelse IntInf.< (endOff, startOff) then
              TensorError.fail (TensorError.InvalidFormat,
                "safetensors: tensor '" ^ name ^ "' has invalid data_offsets ordering")
            else if IntInf.- (endOff, startOff) <> expectedBytes then
              TensorError.fail (TensorError.InvalidFormat,
                "safetensors: tensor '" ^ name ^ "' byte span does not match shape * itemSize")
            else if IntInf.> (endOff, payloadAvail) then
              TensorError.fail (TensorError.InvalidFormat,
                "safetensors: tensor '" ^ name ^ "' data_offsets exceed file payload size")
            else ()
        in
          ({name = name, dtype = dtId, shape = shape, startOffset = startOff, endOffset = endOff}, numElems)
        end

      fun walk ([], seenKeys, metaOpt, entriesAcc, totalElems) =
            (case metaOpt of NONE => [] | SOME m => m, List.rev entriesAcc, totalElems)
        | walk ((k, v) :: rest, seenKeys, metaOpt, entriesAcc, totalElems) =
            let
              val () =
                if List.exists (fn s => s = k) seenKeys then
                  TensorError.fail (TensorError.InvalidFormat,
                    "safetensors: duplicate header key '" ^ k ^ "'")
                else ()
            in
              if k = "__metadata__" then
                walk (rest, k :: seenKeys, SOME (parseMetadata v), entriesAcc, totalElems)
              else
                let
                  val () =
                    if List.length entriesAcc >= #maxEntries lim then
                      TensorError.fail (TensorError.LimitExceeded,
                        "safetensors: entry count exceeds maxEntries " ^ Int.toString (#maxEntries lim))
                    else ()
                  val (info, elems) = parseEntry (k, v)
                  val totalElems' = IntInf.+ (totalElems, elems)
                  val () =
                    if IntInf.> (totalElems', #maxElements lim) then
                      TensorError.fail (TensorError.LimitExceeded,
                        "safetensors: cumulative element count exceeds maxElements")
                    else ()
                in
                  walk (rest, k :: seenKeys, metaOpt, info :: entriesAcc, totalElems')
                end
            end

      val (metadata, entries, _) = walk (members, [], NONE, [], IntInf.fromInt 0)
      val sorted = sortEntriesByStart entries

      (* Verify contiguous, non-overlapping, gap-free spans covering [0, payloadAvail] *)
      fun verifySpans ([], cursor) =
            if cursor <> payloadAvail then
              TensorError.fail (TensorError.InvalidFormat,
                "safetensors: unindexed trailing payload bytes")
            else ()
        | verifySpans (e :: rest, cursor) =
            if IntInf.< (#startOffset e, cursor) then
              TensorError.fail (TensorError.InvalidFormat,
                "safetensors: overlapping data_offsets for tensor '" ^ #name e ^ "'")
            else if IntInf.> (#startOffset e, cursor) then
              TensorError.fail (TensorError.InvalidFormat,
                "safetensors: unindexed gap before tensor '" ^ #name e ^ "'")
            else
              verifySpans (rest, #endOffset e)
      val () = verifySpans (sorted, IntInf.fromInt 0)
      val () =
        if IntInf.> (payloadAvail, #maxBytes lim) then
          TensorError.fail (TensorError.LimitExceeded,
            "safetensors: total payload bytes " ^ IntInf.toString payloadAvail ^ " exceeds maxBytes")
        else ()
    in
      {metadata = metadata, entries = entries}
    end

  fun inspectHeader (lim : TensorError.limits) (bytes : Word8Vector.vector) : file_header =
    let
      val len = Word8Vector.length bytes
      val () =
        if len < 8 then
          TensorError.fail (TensorError.InvalidFormat, "safetensors: buffer shorter than 8-byte header size")
        else ()
      val lenVec = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 0, SOME 8))
      val hdrLen = validateHeaderLen (lim, IntInf.fromInt len, lenVec)
      val hdrBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 8, SOME hdrLen))
    in
      parseAndValidateJson (lim, hdrLen, IntInf.fromInt len, hdrBytes)
    end

  fun inspectSourceAndOffset (lim : TensorError.limits) (src : ByteSource.source) : file_header * IntInf.int =
    let
      val totalSize = ByteSource.size src
      val lenVec =
        ByteSource.readExact (src, IntInf.fromInt 0, 8)
        handle IO.Io _ => TensorError.fail (TensorError.InvalidFormat, "safetensors: truncated 8-byte header size")
      val hdrLen = validateHeaderLen (lim, totalSize, lenVec)
      val hdrBytes =
        ByteSource.readExact (src, IntInf.fromInt 8, hdrLen)
        handle IO.Io _ => TensorError.fail (TensorError.InvalidFormat, "safetensors: truncated JSON header")
      val hdr = parseAndValidateJson (lim, hdrLen, totalSize, hdrBytes)
    in
      (hdr, IntInf.fromInt (8 + hdrLen))
    end

  fun inspectSource (lim : TensorError.limits) (src : ByteSource.source) : file_header =
    #1 (inspectSourceAndOffset lim src)

  fun rawToDyn (dtId : TensorDtype.dtype_id, shape : int list, bytes : Word8Vector.vector) : DynTensor.t =
    case dtId of
      TensorDtype.F64 => DynTensor.F64 (Tensor.fromBytes TensorDtype.f64 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.F32 => DynTensor.F32 (Tensor.fromBytes TensorDtype.f32 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.F16 => DynTensor.F16 (Tensor.fromBytes TensorDtype.f16 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.BF16 => DynTensor.BF16 (Tensor.fromBytes TensorDtype.bf16 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.I64 => DynTensor.I64 (Tensor.fromBytes TensorDtype.i64 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.I32 => DynTensor.I32 (Tensor.fromBytes TensorDtype.i32 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.I16 => DynTensor.I16 (Tensor.fromBytes TensorDtype.i16 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.I8 => DynTensor.I8 (Tensor.fromBytes TensorDtype.i8 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.U64 => DynTensor.U64 (Tensor.fromBytes TensorDtype.u64 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.U32 => DynTensor.U32 (Tensor.fromBytes TensorDtype.u32 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.U16 => DynTensor.U16 (Tensor.fromBytes TensorDtype.u16 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.U8 => DynTensor.U8 (Tensor.fromBytes TensorDtype.u8 {shape = shape, order = Tensor.COrder, bytes = bytes})
    | TensorDtype.Bool => DynTensor.Bool (Tensor.fromBytes TensorDtype.bool {shape = shape, order = Tensor.COrder, bytes = bytes})
    | _ => TensorError.fail (TensorError.UnsupportedDtype,
             "safetensors: unsupported dtype " ^ TensorDtype.idName dtId)

  fun decode (lim : TensorError.limits) (bytes : Word8Vector.vector)
    : {metadata : (string * string) list, tensors : (string * DynTensor.t) list} =
    let
      val hdr = inspectHeader lim bytes
      (* Recompute data base offset from 8-byte header size *)
      val hdrLen = IntInf.toInt (Binary.getU64LE (bytes, 0))
      val dataBase = 8 + hdrLen
      val tensors =
        List.map (fn e =>
          let
            val s = dataBase + IntInf.toInt (#startOffset e)
            val nBytes = IntInf.toInt (IntInf.- (#endOffset e, #startOffset e))
            val slice = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, s, SOME nBytes))
          in
            (#name e, rawToDyn (#dtype e, #shape e, slice))
          end) (#entries hdr)
    in
      {metadata = #metadata hdr, tensors = tensors}
    end

  fun readSource (lim : TensorError.limits) (src : ByteSource.source)
    : {metadata : (string * string) list, tensors : (string * DynTensor.t) list} =
    let
      val (hdr, dataBase) = inspectSourceAndOffset lim src
      val tensors =
        List.map (fn e =>
          let
            val nBytes = IntInf.toInt (IntInf.- (#endOffset e, #startOffset e))
            val slice =
              if nBytes = 0 then Word8Vector.fromList []
              else
                ByteSource.readExact (src, IntInf.+ (dataBase, #startOffset e), nBytes)
                handle IO.Io _ => TensorError.fail (TensorError.InvalidFormat, "safetensors: truncated tensor data")
          in
            (#name e, rawToDyn (#dtype e, #shape e, slice))
          end) (#entries hdr)
    in
      {metadata = #metadata hdr, tensors = tensors}
    end

  fun readFile (lim : TensorError.limits) (path : string)
    : {metadata : (string * string) list, tensors : (string * DynTensor.t) list} =
    let
      val src = ByteSource.fromFile path
      val res = readSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  (* ---- Encoding ---- *)

  fun dynCompactBytes (dyn : DynTensor.t) : Word8Vector.vector =
    case dyn of
      DynTensor.F64 t => Tensor.toCompactBytes t
    | DynTensor.F32 t => Tensor.toCompactBytes t
    | DynTensor.F16 t => Tensor.toCompactBytes t
    | DynTensor.BF16 t => Tensor.toCompactBytes t
    | DynTensor.I64 t => Tensor.toCompactBytes t
    | DynTensor.I32 t => Tensor.toCompactBytes t
    | DynTensor.I16 t => Tensor.toCompactBytes t
    | DynTensor.I8 t => Tensor.toCompactBytes t
    | DynTensor.U64 t => Tensor.toCompactBytes t
    | DynTensor.U32 t => Tensor.toCompactBytes t
    | DynTensor.U16 t => Tensor.toCompactBytes t
    | DynTensor.U8 t => Tensor.toCompactBytes t
    | DynTensor.Bool t => Tensor.toCompactBytes t
    | d => TensorError.fail (TensorError.UnsupportedDtype,
             "safetensors: unsupported dtype " ^ TensorDtype.idName (DynTensor.dtypeId d))

  fun encode {metadata : (string * string) list, tensors : (string * DynTensor.t) list} : Word8Vector.vector =
    let
      fun build ([], _, off, jsonAcc, payloadAcc) =
            (List.rev jsonAcc, List.rev payloadAcc, off)
        | build ((nm, dyn) :: rest, seen, off, jsonAcc, payloadAcc) =
            let
              val () =
                if nm = "__metadata__" then
                  TensorError.fail (TensorError.InvalidFormat,
                    "safetensors: '__metadata__' cannot be used as a tensor name")
                else if List.exists (fn s => s = nm) seen then
                  TensorError.fail (TensorError.InvalidFormat,
                    "safetensors: duplicate tensor name '" ^ nm ^ "'")
                else ()
              val dtStr = dtypeToStr (DynTensor.dtypeId dyn)
              val payload = dynCompactBytes dyn
              val len = IntInf.fromInt (Word8Vector.length payload)
              val endOff = IntInf.+ (off, len)
              val entryObj = Json.Object [
                ("dtype", Json.String dtStr),
                ("shape", Json.Array (List.map Json.int (DynTensor.shape dyn))),
                ("data_offsets", Json.Array [Json.intInf off, Json.intInf endOff])
              ]
            in
              build (rest, nm :: seen, endOff, (nm, entryObj) :: jsonAcc, payload :: payloadAcc)
            end

      val (entryMembers, payloads, _) = build (tensors, [], IntInf.fromInt 0, [], [])
      val metaMember =
        if List.null metadata then []
        else
          let
            fun checkMeta ([], _) = ()
              | checkMeta ((k, _) :: rest, seen) =
                  if List.exists (fn s => s = k) seen then
                    TensorError.fail (TensorError.InvalidFormat,
                      "safetensors: duplicate __metadata__ key '" ^ k ^ "'")
                  else checkMeta (rest, k :: seen)
            val () = checkMeta (metadata, [])
          in
            [("__metadata__", Json.Object (List.map (fn (k, v) => (k, Json.String v)) metadata))]
          end
      val hdrJson = Json.encode (Json.Object (metaMember @ entryMembers))
      val rawHdrBytes = Byte.stringToBytes hdrJson
      val rawLen = Word8Vector.length rawHdrBytes
      val pad = (8 - (rawLen mod 8)) mod 8
      val hdrLen = rawLen + pad
      val paddedHdr =
        if pad = 0 then rawHdrBytes
        else Word8Vector.concat [rawHdrBytes, Word8Vector.tabulate (pad, fn _ => 0wx20)]
      val lenBuf = Word8Array.array (8, 0w0)
      val () = Binary.setU64LE (lenBuf, 0, IntInf.fromInt hdrLen)
    in
      Word8Vector.concat (Word8Array.vector lenBuf :: paddedHdr :: payloads)
    end

  fun writeFile (path : string, data : {metadata : (string * string) list, tensors : (string * DynTensor.t) list}) : unit =
    let
      val bytes = encode data
      val sink = ByteSink.toFile path
      val () = ByteSink.writeBytes (sink, bytes) handle ex => (ByteSink.close sink; raise ex)
    in
      ByteSink.close sink
    end
end
