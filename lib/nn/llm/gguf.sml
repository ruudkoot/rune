(* Pure Standard ML GGUF v2/v3 binary format codec with O(header) streaming
   inspection, pre-allocation bomb limits, endianness handling, and typed
   metadata/tensor queries.

   Implements: GGUF *)
structure Gguf :> GGUF =
struct
  structure Q = GgufQuant
  structure D = TensorDtype

  datatype ggml_type = datatype Q.ggml_type

  datatype kv_type =
      KvTypeUInt8
    | KvTypeInt8
    | KvTypeUInt16
    | KvTypeInt16
    | KvTypeUInt32
    | KvTypeInt32
    | KvTypeFloat32
    | KvTypeBool
    | KvTypeString
    | KvTypeArray
    | KvTypeUInt64
    | KvTypeInt64
    | KvTypeFloat64

  datatype kv_value =
      KvUInt8 of int
    | KvInt8 of int
    | KvUInt16 of int
    | KvInt16 of int
    | KvUInt32 of Word32.word
    | KvInt32 of Int32.int
    | KvFloat32 of Real32.real
    | KvBool of bool
    | KvString of string
    | KvArray of {elemType : kv_type, items : kv_value list}
    | KvUInt64 of IntInf.int
    | KvInt64 of IntInf.int
    | KvFloat64 of real

  type tensor_info = {
    name : string,
    dims : int list,
    ggmlType : ggml_type,
    offset : IntInf.int
  }

  type header = {
    version : int,
    order : Binary.order,
    alignment : int,
    dataOffset : IntInf.int,
    metadata : (string * kv_value) list,
    tensors : tensor_info list
  }

  type encode_opts = {
    version : int,
    order : Binary.order,
    alignment : int
  }

  val defaultEncodeOpts : encode_opts = {
    version = 3,
    order = Binary.LittleEndian,
    alignment = 32
  }

  val maxAlignment : int = 1048576

  (* ---- Metadata Value Type Helpers ---- *)

  fun kvTypeToId (t : kv_type) : int =
    case t of
      KvTypeUInt8 => 0
    | KvTypeInt8 => 1
    | KvTypeUInt16 => 2
    | KvTypeInt16 => 3
    | KvTypeUInt32 => 4
    | KvTypeInt32 => 5
    | KvTypeFloat32 => 6
    | KvTypeBool => 7
    | KvTypeString => 8
    | KvTypeArray => 9
    | KvTypeUInt64 => 10
    | KvTypeInt64 => 11
    | KvTypeFloat64 => 12

  fun idToKvType (id : int) : kv_type =
    case id of
      0 => KvTypeUInt8
    | 1 => KvTypeInt8
    | 2 => KvTypeUInt16
    | 3 => KvTypeInt16
    | 4 => KvTypeUInt32
    | 5 => KvTypeInt32
    | 6 => KvTypeFloat32
    | 7 => KvTypeBool
    | 8 => KvTypeString
    | 9 => KvTypeArray
    | 10 => KvTypeUInt64
    | 11 => KvTypeInt64
    | 12 => KvTypeFloat64
    | _ => NnError.formatError ("Gguf.idToKvType",
             "invalid GGUF metadata value type ID " ^ Int.toString id)

  fun kvTypeName (t : kv_type) : string =
    case t of
      KvTypeUInt8 => "UINT8"
    | KvTypeInt8 => "INT8"
    | KvTypeUInt16 => "UINT16"
    | KvTypeInt16 => "INT16"
    | KvTypeUInt32 => "UINT32"
    | KvTypeInt32 => "INT32"
    | KvTypeFloat32 => "FLOAT32"
    | KvTypeBool => "BOOL"
    | KvTypeString => "STRING"
    | KvTypeArray => "ARRAY"
    | KvTypeUInt64 => "UINT64"
    | KvTypeInt64 => "INT64"
    | KvTypeFloat64 => "FLOAT64"

  fun kvValueType (v : kv_value) : kv_type =
    case v of
      KvUInt8 _ => KvTypeUInt8
    | KvInt8 _ => KvTypeInt8
    | KvUInt16 _ => KvTypeUInt16
    | KvInt16 _ => KvTypeInt16
    | KvUInt32 _ => KvTypeUInt32
    | KvInt32 _ => KvTypeInt32
    | KvFloat32 _ => KvTypeFloat32
    | KvBool _ => KvTypeBool
    | KvString _ => KvTypeString
    | KvArray _ => KvTypeArray
    | KvUInt64 _ => KvTypeUInt64
    | KvInt64 _ => KvTypeInt64
    | KvFloat64 _ => KvTypeFloat64

  fun minKvElemBytes (t : kv_type) : int =
    case t of
      KvTypeUInt8 => 1
    | KvTypeInt8 => 1
    | KvTypeBool => 1
    | KvTypeUInt16 => 2
    | KvTypeInt16 => 2
    | KvTypeUInt32 => 4
    | KvTypeInt32 => 4
    | KvTypeFloat32 => 4
    | KvTypeString => 8
    | KvTypeArray => 12
    | KvTypeUInt64 => 8
    | KvTypeInt64 => 8
    | KvTypeFloat64 => 8

  (* ---- Power-of-Two Alignment Helpers ---- *)

  fun isPowerOfTwo (n : int) : bool =
    n > 0 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun validateAlignment (opName : string, a : int) : unit =
    if a <= 0 orelse not (isPowerOfTwo a) then
      NnError.formatError (opName,
        "GGUF alignment must be a positive power of two, got " ^ Int.toString a)
    else if a > maxAlignment then
      NnError.limitError (opName,
        "GGUF alignment " ^ Int.toString a ^ " exceeds maximum " ^ Int.toString maxAlignment)
    else ()

  fun alignUpInf (x : IntInf.int, a : int) : IntInf.int =
    let
      val aInf = IntInf.fromInt a
      val rem = IntInf.mod (x, aInf)
    in
      if rem = IntInf.fromInt 0 then x
      else IntInf.+ (x, IntInf.- (aInf, rem))
    end

  (* ---- Bounded Streaming Header Reader ---- *)

  type src_cursor = {
    src : ByteSource.source,
    totalSize : IntInf.int,
    maxHeaderBytes : IntInf.int,
    pos : IntInf.int ref,
    buf : Word8Vector.vector ref,
    bufStart : IntInf.int ref
  }

  fun makeCursor (lim : NnLimits.limits, src : ByteSource.source) : src_cursor =
    {
      src = src,
      totalSize = ByteSource.size src,
      maxHeaderBytes = IntInf.fromInt (#maxHeaderBytes lim),
      pos = ref (IntInf.fromInt 0),
      buf = ref (Word8Vector.fromList []),
      bufStart = ref (IntInf.fromInt 0)
    }

  fun checkBudget (opName : string, c : src_cursor, bytesNeeded : IntInf.int) : unit =
    let
      val p = !(#pos c)
      val endPos = IntInf.+ (p, bytesNeeded)
    in
      if IntInf.> (endPos, #maxHeaderBytes c) then
        NnError.limitError (opName,
          "GGUF header exceeds maxHeaderBytes " ^ IntInf.toString (#maxHeaderBytes c))
      else if IntInf.> (endPos, #totalSize c) then
        NnError.formatError (opName, "unexpected EOF while reading GGUF header")
      else ()
    end

  fun takeBytes (opName : string, c : src_cursor, n : int) : Word8Vector.vector * int =
    let
      val () = checkBudget (opName, c, IntInf.fromInt n)
      val p = !(#pos c)
      val bStart = !(#bufStart c)
      val b = !(#buf c)
      val bLen = Word8Vector.length b
      val bEnd = IntInf.+ (bStart, IntInf.fromInt bLen)
      val needEnd = IntInf.+ (p, IntInf.fromInt n)
    in
      if IntInf.>= (p, bStart) andalso IntInf.<= (needEnd, bEnd) then
        let
          val off = IntInf.toInt (IntInf.- (p, bStart))
        in
          (#pos c) := needEnd;
          (b, off)
        end
      else if n > 4096 then
        let
          val vec =
            ByteSource.readExact (#src c, p, n)
            handle IO.Io e =>
              NnError.ioError (opName, "failed reading GGUF header: " ^ #name e)
        in
          (#pos c) := needEnd;
          (vec, 0)
        end
      else
        let
          val maxEnd =
            if IntInf.< (#maxHeaderBytes c, #totalSize c) then #maxHeaderBytes c
            else #totalSize c
          val avail = IntInf.- (maxEnd, p)
          val want =
            if IntInf.< (avail, IntInf.fromInt 4096) then IntInf.toInt avail
            else 4096
          val chunk =
            ByteSource.readExact (#src c, p, want)
            handle IO.Io e =>
              NnError.ioError (opName, "failed reading GGUF header: " ^ #name e)
        in
          (#bufStart c) := p;
          (#buf c) := chunk;
          (#pos c) := needEnd;
          (chunk, 0)
        end
    end

  fun readU8 (opName, c) : int =
    let val (v, off) = takeBytes (opName, c, 1)
    in Binary.getU8 (v, off) end

  fun readI8 (opName, c) : int =
    let val (v, off) = takeBytes (opName, c, 1)
    in Binary.getI8 (v, off) end

  fun readU16 (opName, ord, c) : int =
    let val (v, off) = takeBytes (opName, c, 2)
    in Binary.getU16 ord (v, off) end

  fun readI16 (opName, ord, c) : int =
    let val (v, off) = takeBytes (opName, c, 2)
    in Binary.getI16 ord (v, off) end

  fun readU32 (opName, ord, c) : Word32.word =
    let val (v, off) = takeBytes (opName, c, 4)
    in Binary.getU32 ord (v, off) end

  fun readI32 (opName, ord, c) : Int32.int =
    let val (v, off) = takeBytes (opName, c, 4)
    in Binary.getI32 ord (v, off) end

  fun readU64Inf (opName, ord, c) : IntInf.int =
    let val (v, off) = takeBytes (opName, c, 8)
    in Binary.getU64 ord (v, off) end

  fun readI64Inf (opName, ord, c) : IntInf.int =
    let val (v, off) = takeBytes (opName, c, 8)
    in Binary.getI64 ord (v, off) end

  fun readF32 (opName, ord, c) : Real32.real =
    let val (v, off) = takeBytes (opName, c, 4)
    in Real32.fromLarge IEEEReal.TO_NEAREST (BinaryFloat.getF32 ord (v, off)) end

  fun readF64 (opName, ord, c) : real =
    let val (v, off) = takeBytes (opName, c, 8)
    in BinaryFloat.getF64 ord (v, off) end

  fun readGgufString (opName : string, lim : NnLimits.limits, ord : Binary.order, c : src_cursor) : string =
    let
      val lenInf = readU64Inf (opName, ord, c)
      val maxStr = IntInf.fromInt (#maxStringBytes lim)
      val () =
        if IntInf.< (lenInf, IntInf.fromInt 0) orelse IntInf.> (lenInf, maxStr) then
          NnError.limitError (opName,
            "GGUF string length " ^ IntInf.toString lenInf
            ^ " exceeds maxStringBytes " ^ Int.toString (#maxStringBytes lim))
        else ()
      val () = checkBudget (opName, c, lenInf)
      val len = IntInf.toInt lenInf
    in
      if len = 0 then ""
      else
        let
          val (v, off) = takeBytes (opName, c, len)
        in
          Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len)))
        end
    end

  fun readKvValue (opName : string, lim : NnLimits.limits, ord : Binary.order,
                   c : src_cursor, depth : int, arrUsed : IntInf.int ref, vt : kv_type) : kv_value =
    let
      val () =
        if depth > #maxMetadataDepth lim then
          NnError.limitError (opName,
            "GGUF metadata nesting depth exceeds maxMetadataDepth "
            ^ Int.toString (#maxMetadataDepth lim))
        else ()
    in
      case vt of
        KvTypeUInt8 => KvUInt8 (readU8 (opName, c))
      | KvTypeInt8 => KvInt8 (readI8 (opName, c))
      | KvTypeUInt16 => KvUInt16 (readU16 (opName, ord, c))
      | KvTypeInt16 => KvInt16 (readI16 (opName, ord, c))
      | KvTypeUInt32 => KvUInt32 (readU32 (opName, ord, c))
      | KvTypeInt32 => KvInt32 (readI32 (opName, ord, c))
      | KvTypeFloat32 => KvFloat32 (readF32 (opName, ord, c))
      | KvTypeBool =>
          (case readU8 (opName, c) of
             0 => KvBool false
           | 1 => KvBool true
           | b => NnError.formatError (opName,
                    "invalid GGUF bool byte " ^ Int.toString b ^ " (expected 0 or 1)"))
      | KvTypeString => KvString (readGgufString (opName, lim, ord, c))
      | KvTypeUInt64 => KvUInt64 (readU64Inf (opName, ord, c))
      | KvTypeInt64 => KvInt64 (readI64Inf (opName, ord, c))
      | KvTypeFloat64 => KvFloat64 (readF64 (opName, ord, c))
      | KvTypeArray =>
          let
            val () =
              if depth >= #maxMetadataDepth lim then
                NnError.limitError (opName,
                  "GGUF metadata array depth exceeds maxMetadataDepth "
                  ^ Int.toString (#maxMetadataDepth lim))
              else ()
            val elemTypeW = readU32 (opName, ord, c)
            val elemType =
              case Binary.u32ToInt elemTypeW of
                SOME tid => idToKvType tid
              | NONE => NnError.formatError (opName, "GGUF array element type ID overflow")
            val lenInf = readU64Inf (opName, ord, c)
            val maxArr = IntInf.fromInt (#maxArrayLen lim)
            val nextUsed = IntInf.+ (!arrUsed, lenInf)
            val () =
              if IntInf.< (lenInf, IntInf.fromInt 0) orelse IntInf.> (lenInf, maxArr)
                 orelse IntInf.> (nextUsed, maxArr) then
                NnError.limitError (opName,
                  "GGUF array length " ^ IntInf.toString lenInf
                  ^ " exceeds maxArrayLen " ^ Int.toString (#maxArrayLen lim))
              else ()
            val () = arrUsed := nextUsed
            val minBytes = IntInf.* (lenInf, IntInf.fromInt (minKvElemBytes elemType))
            val () = checkBudget (opName, c, minBytes)
            val len = IntInf.toInt lenInf
            fun loop (i, acc) =
              if i >= len then List.rev acc
              else
                let val item = readKvValue (opName, lim, ord, c, depth + 1, arrUsed, elemType)
                in loop (i + 1, item :: acc) end
          in
            KvArray {elemType = elemType, items = loop (0, [])}
          end
    end

  fun sortTensorsByOffset (xs : (tensor_info * IntInf.int) list) : (tensor_info * IntInf.int) list =
    let
      fun cmp ((a : tensor_info, szA : IntInf.int), (b : tensor_info, szB : IntInf.int)) =
        case IntInf.compare (#offset a, #offset b) of
          EQUAL => IntInf.compare (szA, szB)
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

  fun parseAlignmentFromKv (opName : string, v : kv_value) : int =
    let
      val aInf =
        case v of
          KvUInt8 n => IntInf.fromInt n
        | KvInt8 n => IntInf.fromInt n
        | KvUInt16 n => IntInf.fromInt n
        | KvInt16 n => IntInf.fromInt n
        | KvUInt32 w => Word32.toLargeInt w
        | KvInt32 n => Int32.toLarge n
        | KvUInt64 n => n
        | KvInt64 n => n
        | _ => NnError.formatError (opName, "general.alignment must be an integer value")
      val () =
        if IntInf.<= (aInf, IntInf.fromInt 0) then
          NnError.formatError (opName, "general.alignment must be positive")
        else if IntInf.> (aInf, IntInf.fromInt maxAlignment) then
          NnError.limitError (opName,
            "general.alignment " ^ IntInf.toString aInf ^ " exceeds maximum "
            ^ Int.toString maxAlignment)
        else ()
      val a = IntInf.toInt aInf
      val () = validateAlignment (opName, a)
    in
      a
    end

  fun inspectSource (lim : NnLimits.limits) (src : ByteSource.source) : header =
    let
      val opName = "Gguf.inspectSource"
      val c = makeCursor (lim, src)
      val () =
        if IntInf.< (#totalSize c, IntInf.fromInt 24) then
          NnError.formatError (opName, "GGUF stream shorter than 24-byte header")
        else ()
      val (magicV, magicOff) = takeBytes (opName, c, 4)
      val magic = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (magicV, magicOff, SOME 4)))
      val () =
        if magic <> "GGUF" then
          NnError.formatError (opName, "invalid GGUF magic (expected \"GGUF\")")
        else ()
      val (verV, verOff) = takeBytes (opName, c, 4)
      val verLE = Binary.getU32LE (verV, verOff)
      val verBE = Binary.getU32BE (verV, verOff)
      val (version, ord) =
        if verLE = 0w2 then (2, Binary.LittleEndian)
        else if verLE = 0w3 then (3, Binary.LittleEndian)
        else if verBE = 0w3 then (3, Binary.BigEndian)
        else
          NnError.formatError (opName,
            "unsupported GGUF version (LE=" ^ Word32.toString verLE
            ^ ", BE=" ^ Word32.toString verBE ^ ")")

      val (tensorCountInf, kvCountInf) =
        if version >= 2 then
          (readU64Inf (opName, ord, c), readU64Inf (opName, ord, c))
        else
          (IntInf.fromInt 0, IntInf.fromInt 0)

      val maxEnt = IntInf.fromInt (#maxEntries lim)
      val () =
        if IntInf.< (tensorCountInf, IntInf.fromInt 0) orelse IntInf.> (tensorCountInf, maxEnt) then
          NnError.limitError (opName,
            "GGUF tensor_count " ^ IntInf.toString tensorCountInf
            ^ " exceeds maxEntries " ^ Int.toString (#maxEntries lim))
        else if IntInf.< (kvCountInf, IntInf.fromInt 0) orelse IntInf.> (kvCountInf, maxEnt) then
          NnError.limitError (opName,
            "GGUF metadata_kv_count " ^ IntInf.toString kvCountInf
            ^ " exceeds maxEntries " ^ Int.toString (#maxEntries lim))
        else ()

      val () = checkBudget (opName, c,
                 IntInf.+ (IntInf.* (kvCountInf, IntInf.fromInt 12),
                           IntInf.* (tensorCountInf, IntInf.fromInt 24)))

      val kvCount = IntInf.toInt kvCountInf
      val tensorCount = IntInf.toInt tensorCountInf

      fun readKvs (i, seen, acc, alignOpt) =
        if i >= kvCount then (List.rev acc, alignOpt)
        else
          let
            val key = readGgufString (opName, lim, ord, c)
            val () =
              if StringSet.member (seen, key) then
                NnError.formatError (opName, "duplicate GGUF metadata key '" ^ key ^ "'")
              else ()
            val vtW = readU32 (opName, ord, c)
            val vt =
              case Binary.u32ToInt vtW of
                SOME tid => idToKvType tid
              | NONE => NnError.formatError (opName, "GGUF metadata value type ID overflow")
            val v = readKvValue (opName, lim, ord, c, 0, ref (IntInf.fromInt 0), vt)
            val alignOpt' =
              if key = "general.alignment" then SOME (parseAlignmentFromKv (opName, v))
              else alignOpt
          in
            readKvs (i + 1, StringSet.add (seen, key), (key, v) :: acc, alignOpt')
          end

      val (metadata, alignOpt) = readKvs (0, StringSet.empty, [], NONE)
      val alignment = case alignOpt of SOME a => a | NONE => 32
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823

      fun readTensors (i, seen, acc, cumElems) =
        if i >= tensorCount then List.rev acc
        else
          let
            val name = readGgufString (opName, lim, ord, c)
            val () =
              if StringSet.member (seen, name) then
                NnError.formatError (opName, "duplicate GGUF tensor name '" ^ name ^ "'")
              else ()
            val nDimsW = readU32 (opName, ord, c)
            val nDims =
              case Binary.u32ToInt nDimsW of
                SOME d => d
              | NONE => NnError.limitError (opName, "tensor n_dims overflow")
            val () =
              if nDims > #maxRank lim then
                NnError.limitError (opName,
                  "GGUF tensor '" ^ name ^ "' n_dims " ^ Int.toString nDims
                  ^ " exceeds maxRank " ^ Int.toString (#maxRank lim))
              else ()
            val () = checkBudget (opName, c, IntInf.* (IntInf.fromInt nDims, IntInf.fromInt 8))
            fun readDims (k, dAcc, elems) =
              if k >= nDims then (dAcc, elems)
              else
                let
                  val dInf = readU64Inf (opName, ord, c)
                  val () =
                    if IntInf.< (dInf, IntInf.fromInt 0) then
                      NnError.formatError (opName,
                        "GGUF tensor '" ^ name ^ "' has negative dimension")
                    else if IntInf.> (dInf, #maxElements lim) orelse IntInf.> (dInf, maxIntInf) then
                      NnError.limitError (opName,
                        "GGUF tensor '" ^ name ^ "' dimension exceeds limits")
                    else ()
                  val d = IntInf.toInt dInf
                  val elems' = IntInf.* (elems, dInf)
                  val () =
                    if IntInf.> (elems', #maxElements lim) then
                      NnError.limitError (opName,
                        "GGUF tensor '" ^ name ^ "' element count exceeds maxElements")
                    else ()
                in
                  readDims (k + 1, d :: dAcc, elems')
                end
            (* GGUF on-disk dims are innermost-first; reverse to row-major *)
            val (rowMajorDims, elems) = readDims (0, [], IntInf.fromInt 1)
            val cumElems' = IntInf.+ (cumElems, elems)
            val () =
              if IntInf.> (cumElems', #maxElements lim) then
                NnError.limitError (opName,
                  "cumulative GGUF tensor element count exceeds maxElements")
              else ()
            val typeIdW = readU32 (opName, ord, c)
            val gType =
              case Binary.u32ToInt typeIdW of
                SOME tid => Q.idToType tid
              | NONE => NnError.unsupportedError (opName, "GGUF tensor type ID overflow")
            val bs = Q.blockSize gType
            val bb = Q.blockBytes gType
            val () =
              if elems <> IntInf.fromInt 0
                 andalso IntInf.mod (elems, IntInf.fromInt bs) <> IntInf.fromInt 0 then
                NnError.formatError (opName,
                  "GGUF tensor '" ^ name ^ "' element count " ^ IntInf.toString elems
                  ^ " is not a multiple of block size " ^ Int.toString bs)
              else ()
            val tBytes = IntInf.* (IntInf.div (elems, IntInf.fromInt bs), IntInf.fromInt bb)
            val () =
              if IntInf.> (tBytes, #maxTensorBytes lim) then
                NnError.limitError (opName,
                  "GGUF tensor '" ^ name ^ "' byte size " ^ IntInf.toString tBytes
                  ^ " exceeds maxTensorBytes " ^ IntInf.toString (#maxTensorBytes lim))
              else ()
            val offset = readU64Inf (opName, ord, c)
            val () =
              if IntInf.< (offset, IntInf.fromInt 0) then
                NnError.formatError (opName,
                  "GGUF tensor '" ^ name ^ "' has negative offset")
              else if alignment > 1 andalso IntInf.mod (offset, IntInf.fromInt alignment) <> IntInf.fromInt 0 then
                NnError.formatError (opName,
                  "GGUF tensor '" ^ name ^ "' offset " ^ IntInf.toString offset
                  ^ " is not aligned to " ^ Int.toString alignment)
              else ()
            val info : tensor_info = {
              name = name,
              dims = rowMajorDims,
              ggmlType = gType,
              offset = offset
            }
          in
            readTensors (i + 1, StringSet.add (seen, name), (info, tBytes) :: acc, cumElems')
          end

      val tensorWithSizes = readTensors (0, StringSet.empty, [], IntInf.fromInt 0)
      val hdrEnd = !(#pos c)
      val paddedDataOff = alignUpInf (hdrEnd, alignment)
      val dataOffset =
        if tensorCount = 0 then
          if IntInf.<= (paddedDataOff, #totalSize c) then paddedDataOff else hdrEnd
        else
          let
            val () =
              if IntInf.> (paddedDataOff, #totalSize c) then
                NnError.formatError (opName, "GGUF header padding exceeds file size")
              else ()
            val sorted = sortTensorsByOffset tensorWithSizes
            fun checkSpans ([], _) = ()
              | checkSpans ((info, sz) :: rest, prevEnd) =
                  let
                    val st = #offset info
                    val en = IntInf.+ (st, sz)
                    val absEnd = IntInf.+ (paddedDataOff, en)
                  in
                    if IntInf.< (st, prevEnd) then
                      NnError.formatError (opName,
                        "GGUF tensor '" ^ #name info ^ "' overlaps preceding tensor data")
                    else if IntInf.> (absEnd, #totalSize c) then
                      NnError.formatError (opName,
                        "GGUF tensor '" ^ #name info ^ "' payload exceeds file size")
                    else
                      checkSpans (rest, en)
                  end
            val () = checkSpans (sorted, IntInf.fromInt 0)
          in
            paddedDataOff
          end
    in
      {
        version = version,
        order = ord,
        alignment = alignment,
        dataOffset = dataOffset,
        metadata = metadata,
        tensors = List.map #1 tensorWithSizes
      }
    end

  fun readHeaderFile (lim : NnLimits.limits) (path : string) : header =
    let
      val src =
        ByteSource.fromFile path
        handle IO.Io e => NnError.ioError ("Gguf.readHeaderFile", "cannot open '" ^ path ^ "': " ^ #name e)
      val hdr =
        inspectSource lim src
        handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      hdr
    end

  (* ---- Endianness Swap for Tensor Payloads (BE GGUF v3 <-> LE Internal) ---- *)

  fun swapRange (a : Word8Array.array, off : int, len : int) : unit =
    let
      fun loop i =
        if i >= len div 2 then ()
        else
          let
            val lo = Word8Array.sub (a, off + i)
            val hi = Word8Array.sub (a, off + len - 1 - i)
          in
            Word8Array.update (a, off + i, hi);
            Word8Array.update (a, off + len - 1 - i, lo);
            loop (i + 1)
          end
    in
      loop 0
    end

  fun swapBlockEndian (qt : ggml_type, a : Word8Array.array, bOff : int) : unit =
    case qt of
      I8 => ()
    | F16 => swapRange (a, bOff, 2)
    | BF16 => swapRange (a, bOff, 2)
    | I16 => swapRange (a, bOff, 2)
    | F32 => swapRange (a, bOff, 4)
    | I32 => swapRange (a, bOff, 4)
    | F64 => swapRange (a, bOff, 8)
    | I64 => swapRange (a, bOff, 8)
    | Q4_0 => swapRange (a, bOff, 2)
    | Q4_1 => (swapRange (a, bOff, 2); swapRange (a, bOff + 2, 2))
    | Q5_0 => (swapRange (a, bOff, 2); swapRange (a, bOff + 2, 4))
    | Q5_1 => (swapRange (a, bOff, 2); swapRange (a, bOff + 2, 2); swapRange (a, bOff + 4, 4))
    | Q8_0 => swapRange (a, bOff, 2)
    | Q8_1 => (swapRange (a, bOff, 2); swapRange (a, bOff + 2, 2))
    | Q2_K => (swapRange (a, bOff + 80, 2); swapRange (a, bOff + 82, 2))
    | Q3_K => swapRange (a, bOff + 108, 2)
    | Q4_K => (swapRange (a, bOff, 2); swapRange (a, bOff + 2, 2))
    | Q5_K => (swapRange (a, bOff, 2); swapRange (a, bOff + 2, 2))
    | Q6_K => swapRange (a, bOff + 208, 2)
    | Q8_K =>
        let
          val () = swapRange (a, bOff, 4)
          fun loopG g =
            if g >= 16 then ()
            else (swapRange (a, bOff + 260 + 2 * g, 2); loopG (g + 1))
        in
          loopG 0
        end
    | IQ4_NL => swapRange (a, bOff, 2)
    | IQ4_XS => (swapRange (a, bOff, 2); swapRange (a, bOff + 2, 2))
    | TQ1_0 => swapRange (a, bOff + 52, 2)
    | TQ2_0 => swapRange (a, bOff + 64, 2)

  fun swapPayloadEndian (qt : ggml_type, v : Word8Vector.vector) : Word8Vector.vector =
    let
      val len = Word8Vector.length v
      val bb = Q.blockBytes qt
    in
      if len = 0 orelse qt = I8 then v
      else
        let
          val a = Word8Array.tabulate (len, fn i => Word8Vector.sub (v, i))
          val nBlocks = len div bb
          fun loop b =
            if b >= nBlocks then ()
            else (swapBlockEndian (qt, a, b * bb); loop (b + 1))
          val () = loop 0
        in
          Word8Array.vector a
        end
    end

  (* ---- Typed Metadata & Tensor Queries ---- *)

  fun findMetadata (hdr : header) (key : string) : kv_value option =
    case List.find (fn (k, _) => k = key) (#metadata hdr) of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun getString (hdr : header) (key : string) : string option =
    case findMetadata hdr key of
      SOME (KvString s) => SOME s
    | _ => NONE

  fun kvToIntInf (v : kv_value) : IntInf.int option =
    case v of
      KvUInt8 n => SOME (IntInf.fromInt n)
    | KvInt8 n => SOME (IntInf.fromInt n)
    | KvUInt16 n => SOME (IntInf.fromInt n)
    | KvInt16 n => SOME (IntInf.fromInt n)
    | KvUInt32 w => SOME (Word32.toLargeInt w)
    | KvInt32 n => SOME (Int32.toLarge n)
    | KvUInt64 n => SOME n
    | KvInt64 n => SOME n
    | _ => NONE

  fun getIntInf (hdr : header) (key : string) : IntInf.int option =
    case findMetadata hdr key of
      SOME v => kvToIntInf v
    | NONE => NONE

  fun intInfToIntOpt (n : IntInf.int) : int option =
    let
      val minI = case Int.minInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt ~1073741824
      val maxI = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
    in
      if IntInf.< (n, minI) orelse IntInf.> (n, maxI) then NONE
      else SOME (IntInf.toInt n)
    end

  fun getInt (hdr : header) (key : string) : int option =
    case getIntInf hdr key of
      SOME n => intInfToIntOpt n
    | NONE => NONE

  fun kvToReal (v : kv_value) : real option =
    case v of
      KvFloat32 r => SOME (Real32.toLarge r)
    | KvFloat64 r => SOME r
    | _ => Option.map Real.fromLargeInt (kvToIntInf v)

  fun getReal (hdr : header) (key : string) : real option =
    case findMetadata hdr key of
      SOME v => kvToReal v
    | NONE => NONE

  fun getBool (hdr : header) (key : string) : bool option =
    case findMetadata hdr key of
      SOME (KvBool b) => SOME b
    | _ => NONE

  fun getStringArray (hdr : header) (key : string) : string list option =
    case findMetadata hdr key of
      SOME (KvArray {elemType = KvTypeString, items}) =>
        let
          fun collect ([], acc) = SOME (List.rev acc)
            | collect (KvString s :: rest, acc) = collect (rest, s :: acc)
            | collect _ = NONE
        in
          collect (items, [])
        end
    | _ => NONE

  fun isIntKvType (t : kv_type) : bool =
    case t of
      KvTypeUInt8 => true
    | KvTypeInt8 => true
    | KvTypeUInt16 => true
    | KvTypeInt16 => true
    | KvTypeUInt32 => true
    | KvTypeInt32 => true
    | KvTypeUInt64 => true
    | KvTypeInt64 => true
    | _ => false

  fun isNumericKvType (t : kv_type) : bool =
    isIntKvType t orelse t = KvTypeFloat32 orelse t = KvTypeFloat64

  fun getIntArray (hdr : header) (key : string) : int list option =
    case findMetadata hdr key of
      SOME (KvArray {elemType, items}) =>
        if not (isIntKvType elemType) then NONE
        else
          let
            fun collect ([], acc) = SOME (List.rev acc)
              | collect (v :: rest, acc) =
                  (case Option.mapPartial intInfToIntOpt (kvToIntInf v) of
                     SOME n => collect (rest, n :: acc)
                   | NONE => NONE)
          in
            collect (items, [])
          end
    | _ => NONE

  fun getRealArray (hdr : header) (key : string) : real list option =
    case findMetadata hdr key of
      SOME (KvArray {elemType, items}) =>
        if not (isNumericKvType elemType) then NONE
        else
          let
            fun collect ([], acc) = SOME (List.rev acc)
              | collect (v :: rest, acc) =
                  (case kvToReal v of
                     SOME r => collect (rest, r :: acc)
                   | NONE => NONE)
          in
            collect (items, [])
          end
    | _ => NONE

  fun findTensor (hdr : header) (name : string) : tensor_info option =
    List.find (fn t => #name t = name) (#tensors hdr)

  (* ---- Reading & Decoding Tensor Payloads ---- *)

  fun readTensorBytesAndInfo (opName : string, lim : NnLimits.limits, src : ByteSource.source,
                              hdr : header, name : string) : tensor_info * Word8Vector.vector =
    let
      val info =
        case findTensor hdr name of
          SOME t => t
        | NONE => NnError.paramError (opName, "tensor '" ^ name ^ "' not found in GGUF header")
      val nBytesInf = Q.tensorBytes (#ggmlType info) (#dims info)
      val () =
        if IntInf.> (nBytesInf, #maxTensorBytes lim) then
          NnError.limitError (opName,
            "tensor '" ^ name ^ "' byte size " ^ IntInf.toString nBytesInf
            ^ " exceeds maxTensorBytes " ^ IntInf.toString (#maxTensorBytes lim))
        else ()
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val () =
        if IntInf.> (nBytesInf, maxIntInf) then
          NnError.limitError (opName, "tensor '" ^ name ^ "' byte size exceeds addressable int range")
        else ()
      val nBytes = IntInf.toInt nBytesInf
      val absOff = IntInf.+ (#dataOffset hdr, #offset info)
      val totalSize = ByteSource.size src
      val () =
        if IntInf.< (#dataOffset hdr, IntInf.fromInt 0) orelse
           IntInf.< (#offset info, IntInf.fromInt 0) orelse
           IntInf.< (absOff, IntInf.fromInt 0) orelse
           IntInf.> (IntInf.+ (absOff, nBytesInf), totalSize) then
          NnError.formatError (opName,
            "tensor '" ^ name ^ "' offset/size exceeds source length")
        else ()
      val raw =
        if nBytes = 0 then Word8Vector.fromList []
        else
          ByteSource.readExact (src, absOff, nBytes)
          handle IO.Io e =>
            NnError.ioError (opName, "failed reading tensor '" ^ name ^ "': " ^ #name e)
    in
      (info, raw)
    end

  fun readTensorBytes (lim : NnLimits.limits) (src : ByteSource.source) (hdr : header) (name : string)
    : Word8Vector.vector =
    #2 (readTensorBytesAndInfo ("Gguf.readTensorBytes", lim, src, hdr, name))

  fun readTensorBytesFile (lim : NnLimits.limits) (path : string) (hdr : header) (name : string)
    : Word8Vector.vector =
    let
      val src =
        ByteSource.fromFile path
        handle IO.Io e => NnError.ioError ("Gguf.readTensorBytesFile", "cannot open '" ^ path ^ "': " ^ #name e)
      val bytes =
        readTensorBytes lim src hdr name
        handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      bytes
    end

  fun decodeTensorQuant (lim : NnLimits.limits) (src : ByteSource.source) (hdr : header) (name : string)
    : Q.qtensor =
    let
      val (info, raw) = readTensorBytesAndInfo ("Gguf.decodeTensorQuant", lim, src, hdr, name)
      val leBytes =
        case #order hdr of
          Binary.LittleEndian => raw
        | Binary.BigEndian => swapPayloadEndian (#ggmlType info, raw)
    in
      {qtype = #ggmlType info, shape = #dims info, bytes = leBytes}
    end

  fun decodeTensorF32 (lim : NnLimits.limits) (src : ByteSource.source) (hdr : header) (name : string)
    : Tensor.f32 =
    Q.dequantizeF32 (decodeTensorQuant lim src hdr name)

  fun decodeTensorF64 (lim : NnLimits.limits) (src : ByteSource.source) (hdr : header) (name : string)
    : Tensor.f64 =
    Q.dequantizeF64 (decodeTensorQuant lim src hdr name)

  (* ---- Encoding & Writing ---- *)

  fun writeGgufString (ord : Binary.order, b : ByteBuf.t, s : string) : unit =
    let
      val len = String.size s
    in
      ByteBuf.pushU64 ord (b, IntInf.fromInt len);
      ByteBuf.pushString (b, s)
    end

  fun writeKvValue (opName : string, ord : Binary.order, b : ByteBuf.t, v : kv_value) : unit =
    case v of
      KvUInt8 n =>
        if n < 0 orelse n > 255 then NnError.argError (opName, "UINT8 out of range")
        else ByteBuf.pushIntByte (b, n)
    | KvInt8 n =>
        if n < ~128 orelse n > 127 then NnError.argError (opName, "INT8 out of range")
        else ByteBuf.pushIntByte (b, n)
    | KvUInt16 n =>
        if n < 0 orelse n > 65535 then NnError.argError (opName, "UINT16 out of range")
        else ByteBuf.pushU16 ord (b, n)
    | KvInt16 n =>
        if n < ~32768 orelse n > 32767 then NnError.argError (opName, "INT16 out of range")
        else ByteBuf.pushU16 ord (b, n)
    | KvUInt32 w => ByteBuf.pushU32 ord (b, w)
    | KvInt32 n => ByteBuf.pushU32 ord (b, Word32.fromLargeInt (Int32.toLarge n))
    | KvFloat32 r => ByteBuf.pushF32 ord (b, Real32.toLarge r)
    | KvBool flag => ByteBuf.pushIntByte (b, if flag then 1 else 0)
    | KvString s => writeGgufString (ord, b, s)
    | KvUInt64 n =>
        let
          val maxU64 = IntInf.<< (IntInf.fromInt 1, 0w64)
        in
          if IntInf.< (n, IntInf.fromInt 0) orelse IntInf.>= (n, maxU64) then
            NnError.argError (opName, "UINT64 out of range")
          else ByteBuf.pushU64 ord (b, n)
        end
    | KvInt64 n =>
        let
          val minI64 = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w63))
          val maxI64 = IntInf.<< (IntInf.fromInt 1, 0w63)
        in
          if IntInf.< (n, minI64) orelse IntInf.>= (n, maxI64) then
            NnError.argError (opName, "INT64 out of range")
          else ByteBuf.pushU64 ord (b, n)
        end
    | KvFloat64 r => ByteBuf.pushF64 ord (b, r)
    | KvArray {elemType, items} =>
        let
          val () = ByteBuf.pushU32 ord (b, Word32.fromInt (kvTypeToId elemType))
          val () = ByteBuf.pushU64 ord (b, IntInf.fromInt (List.length items))
          fun checkAndWrite item =
            if kvValueType item <> elemType then
              NnError.argError (opName,
                "GGUF array element type mismatch: expected " ^ kvTypeName elemType
                ^ ", got " ^ kvTypeName (kvValueType item))
            else
              writeKvValue (opName, ord, b, item)
        in
          List.app checkAndWrite items
        end

  fun encodeHeaderAndValidate (opName : string, opts : encode_opts,
                               metadata : (string * kv_value) list,
                               tensors : (string * Q.qtensor) list)
    : Word8Vector.vector * (string * Q.qtensor * IntInf.int) list * IntInf.int =
    let
      val ver = #version opts
      val ord = #order opts
      val align = #alignment opts
      val () =
        if ver <> 2 andalso ver <> 3 then
          NnError.argError (opName, "unsupported GGUF version " ^ Int.toString ver ^ " (expected 2 or 3)")
        else if ver = 2 andalso ord = Binary.BigEndian then
          NnError.argError (opName, "GGUF v2 only supports LittleEndian; use version 3 for BigEndian")
        else ()
      val () = validateAlignment (opName, align)

      (* Check duplicate metadata keys and normalize general.alignment *)
      fun checkMeta ([], seen, alignMetaOpt) = alignMetaOpt
        | checkMeta ((k, v) :: rest, seen, alignMetaOpt) =
            if StringSet.member (seen, k) then
              NnError.argError (opName, "duplicate metadata key '" ^ k ^ "'")
            else if k = "general.alignment" then
              let val a = parseAlignmentFromKv (opName, v)
              in
                if a <> align then
                  NnError.argError (opName,
                    "general.alignment metadata (" ^ Int.toString a
                    ^ ") conflicts with encode_opts alignment (" ^ Int.toString align ^ ")")
                else checkMeta (rest, StringSet.add (seen, k), SOME a)
              end
            else checkMeta (rest, StringSet.add (seen, k), alignMetaOpt)
      val alignMetaOpt = checkMeta (metadata, StringSet.empty, NONE)
      val fullMeta =
        case alignMetaOpt of
          SOME _ => metadata
        | NONE =>
            if align = 32 then metadata
            else metadata @ [("general.alignment", KvUInt32 (Word32.fromInt align))]

      (* Validate tensors and compute aligned offsets in IntInf *)
      fun prepTensors ([], _, curOff, acc) = (List.rev acc, curOff)
        | prepTensors ((name, qt) :: rest, seen, curOff, acc) =
            let
              val () =
                if StringSet.member (seen, name) then
                  NnError.argError (opName, "duplicate tensor name '" ^ name ^ "'")
                else ()
              val expectedInf = Q.tensorBytes (#qtype qt) (#shape qt)
              val actual = Word8Vector.length (#bytes qt)
              val actualInf = IntInf.fromInt actual
              val () =
                if expectedInf <> actualInf then
                  NnError.shapeError (opName,
                    "tensor '" ^ name ^ "' byte length mismatch: expected "
                    ^ IntInf.toString expectedInf ^ ", got " ^ Int.toString actual)
                else ()
              val padded = alignUpInf (actualInf, align)
            in
              prepTensors (rest, StringSet.add (seen, name), IntInf.+ (curOff, padded), (name, qt, curOff) :: acc)
            end
      val (prepped, totalPayloadBytes) = prepTensors (tensors, StringSet.empty, IntInf.fromInt 0, [])

      val buf = ByteBuf.new 1024
      val () = ByteBuf.pushString (buf, "GGUF")
      val () = ByteBuf.pushU32 ord (buf, Word32.fromInt ver)
      val () = ByteBuf.pushU64 ord (buf, IntInf.fromInt (List.length prepped))
      val () = ByteBuf.pushU64 ord (buf, IntInf.fromInt (List.length fullMeta))
      val () =
        List.app (fn (k, v) =>
          (writeGgufString (ord, buf, k);
           ByteBuf.pushU32 ord (buf, Word32.fromInt (kvTypeToId (kvValueType v)));
           writeKvValue (opName, ord, buf, v))) fullMeta
      val () =
        List.app (fn (name, qt, off) =>
          let
            val diskDims = List.rev (#shape qt)
          in
            writeGgufString (ord, buf, name);
            ByteBuf.pushU32 ord (buf, Word32.fromInt (List.length diskDims));
            List.app (fn d => ByteBuf.pushU64 ord (buf, IntInf.fromInt d)) diskDims;
            ByteBuf.pushU32 ord (buf, Word32.fromInt (Q.typeToId (#qtype qt)));
            ByteBuf.pushU64 ord (buf, off)
          end) prepped
      val () = ByteBuf.padAlign (buf, align)
    in
      (ByteBuf.toVector buf, prepped, totalPayloadBytes)
    end

  fun encodeWith (opts : encode_opts) {metadata, tensors} : Word8Vector.vector =
    let
      val opName = "Gguf.encodeWith"
      val (hdrBytes, prepped, totalPayloadBytes) = encodeHeaderAndValidate (opName, opts, metadata, tensors)
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val totalInf = IntInf.+ (IntInf.fromInt (Word8Vector.length hdrBytes), totalPayloadBytes)
      val () =
        if IntInf.> (totalInf, maxIntInf) then
          NnError.limitError (opName, "encoded GGUF size exceeds addressable vector length")
        else ()
      val align = #alignment opts
      val ord = #order opts
      val out = ByteBuf.new (Word8Vector.length hdrBytes + 64)
      val () = ByteBuf.pushBytes (out, hdrBytes)
      val () =
        List.app (fn (_, qt, _) =>
          let
            val payload =
              case ord of
                Binary.LittleEndian => #bytes qt
              | Binary.BigEndian => swapPayloadEndian (#qtype qt, #bytes qt)
          in
            ByteBuf.pushBytes (out, payload);
            ByteBuf.padAlign (out, align)
          end) prepped
    in
      ByteBuf.toVector out
    end

  fun encode payload : Word8Vector.vector =
    encodeWith defaultEncodeOpts payload

  fun writeFileWith (opts : encode_opts) (path : string, {metadata, tensors}) : unit =
    let
      val opName = "Gguf.writeFileWith"
      val (hdrBytes, prepped, _) = encodeHeaderAndValidate (opName, opts, metadata, tensors)
      val align = #alignment opts
      val ord = #order opts
      fun padBytes n = Word8Vector.tabulate (n, fn _ => 0w0)
    in
      FileIo.withAtomicFile path (fn sink =>
        (ByteSink.writeBytes (sink, hdrBytes);
         List.app (fn (_, qt, _) =>
           let
             val payload =
               case ord of
                 Binary.LittleEndian => #bytes qt
               | Binary.BigEndian => swapPayloadEndian (#qtype qt, #bytes qt)
             val len = Word8Vector.length payload
             val rem = len mod align
             val pad = if rem = 0 then 0 else align - rem
           in
             ByteSink.writeBytes (sink, payload);
             if pad > 0 then ByteSink.writeBytes (sink, padBytes pad) else ()
           end) prepped))
      handle IO.Io e => NnError.ioError (opName, "failed writing '" ^ path ^ "': " ^ #name e)
    end

  fun writeFile (path, payload) : unit =
    writeFileWith defaultEncodeOpts (path, payload)
end
