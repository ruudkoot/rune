(* Pure-SML NumPy `.npy` v1.0/v2.0/v3.0 codec with pre-allocation resource
   bomb protection, big/little-endian byte swapping, and C/Fortran order
   preservation across all 15 unboxed dtypes.

   Implements: TENSOR_NPY *)
structure TensorNpy :> TENSOR_NPY =
struct
  type header = {
    version : int * int,
    dtype : TensorDtype.dtype_id,
    fortranOrder : bool,
    byteOrder : Binary.order,
    shape : int list,
    dataOffset : IntInf.int,
    dataBytes : IntInf.int
  }

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  (* ---- Magic & Version Preamble ---- *)

  val magicBytes : Word8.word list = [0wx93, 0wx4E, 0wx55, 0wx4D, 0wx50, 0wx59]

  fun checkMagic (v : Word8Vector.vector) : unit =
    if Word8Vector.length v < 8 then
      TensorError.fail (TensorError.InvalidFormat, "npy: file shorter than 8-byte preamble")
    else
      let
        fun check (i, []) = ()
          | check (i, b :: bs) =
              if Word8Vector.sub (v, i) = b then check (i + 1, bs)
              else TensorError.fail (TensorError.InvalidFormat, "npy: invalid magic header (expected \\x93NUMPY)")
      in
        check (0, magicBytes)
      end

  (* ---- Dtype Descriptor Mapping ---- *)

  fun parseDescr (s : string) : TensorDtype.dtype_id * Binary.order * int =
    let
      val n = String.size s
      val () =
        if n < 2 then
          TensorError.fail (TensorError.UnsupportedDtype, "npy: invalid dtype descriptor '" ^ s ^ "'")
        else ()
      val c0 = String.sub (s, 0)
      val (ord, rest) =
        case c0 of
          #"<" => (Binary.LittleEndian, String.extract (s, 1, NONE))
        | #">" => (Binary.BigEndian, String.extract (s, 1, NONE))
        | #"|" => (Binary.LittleEndian, String.extract (s, 1, NONE))
        | #"=" => (Binary.LittleEndian, String.extract (s, 1, NONE))
        | _ => (Binary.LittleEndian, s)
      val dtId =
        case rest of
          "f8" => TensorDtype.F64
        | "f4" => TensorDtype.F32
        | "f2" => TensorDtype.F16
        | "bf2" => TensorDtype.BF16
        | "c16" => TensorDtype.C128
        | "c8" => TensorDtype.C64
        | "i8" => TensorDtype.I64
        | "i4" => TensorDtype.I32
        | "i2" => TensorDtype.I16
        | "i1" => TensorDtype.I8
        | "u8" => TensorDtype.U64
        | "u4" => TensorDtype.U32
        | "u2" => TensorDtype.U16
        | "u1" => TensorDtype.U8
        | "b1" => TensorDtype.Bool
        | _ => TensorError.fail (TensorError.UnsupportedDtype,
                 "npy: unsupported dtype descriptor '" ^ s ^ "'")
      val sz =
        case TensorDtype.itemSize dtId of
          SOME k => k
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "npy: boxed dtype unsupported")
    in
      (dtId, ord, sz)
    end

  fun dtypeToDescr (dtId : TensorDtype.dtype_id) : string =
    case dtId of
      TensorDtype.F64 => "<f8"
    | TensorDtype.F32 => "<f4"
    | TensorDtype.F16 => "<f2"
    | TensorDtype.BF16 => "<bf2"
    | TensorDtype.C128 => "<c16"
    | TensorDtype.C64 => "<c8"
    | TensorDtype.I64 => "<i8"
    | TensorDtype.I32 => "<i4"
    | TensorDtype.I16 => "<i2"
    | TensorDtype.I8 => "|i1"
    | TensorDtype.U64 => "<u8"
    | TensorDtype.U32 => "<u4"
    | TensorDtype.U16 => "<u2"
    | TensorDtype.U8 => "|u1"
    | TensorDtype.Bool => "|b1"
    | _ => TensorError.fail (TensorError.UnsupportedDtype,
             "npy: cannot serialize exact/boxed dtype " ^ TensorDtype.idName dtId)

  (* ---- Strict Python-Literal Header Dictionary Parser ---- *)

  datatype py_val =
      PyStr of string
    | PyBool of bool
    | PyTuple of IntInf.int list

  fun parseHeaderDict (hdrStr : string) : {descr : string, fortranOrder : bool, shape : IntInf.int list} =
    let
      val n = String.size hdrStr
      fun skipWs i =
        if i < n andalso Char.isSpace (String.sub (hdrStr, i)) then skipWs (i + 1) else i
      fun expect (i, ch, msg) =
        let val j = skipWs i
        in
          if j < n andalso String.sub (hdrStr, j) = ch then j + 1
          else TensorError.fail (TensorError.InvalidFormat, "npy header: " ^ msg)
        end

      fun parseString i =
        let
          val j = skipWs i
        in
          if j >= n then TensorError.fail (TensorError.InvalidFormat, "npy header: expected string")
          else
            let
              val quote = String.sub (hdrStr, j)
              val () =
                if quote = #"'" orelse quote = #"\"" then ()
                else TensorError.fail (TensorError.InvalidFormat, "npy header: expected quoted string")
              fun loop (k, acc) =
                if k >= n then
                  TensorError.fail (TensorError.InvalidFormat, "npy header: unterminated string")
                else
                  let val c = String.sub (hdrStr, k)
                  in
                    if c = quote then (String.implode (List.rev acc), k + 1)
                    else if c = #"\\" then
                      if k + 1 >= n then
                        TensorError.fail (TensorError.InvalidFormat, "npy header: dangling escape")
                      else
                        let
                          val esc = String.sub (hdrStr, k + 1)
                          val ch =
                            case esc of
                              #"n" => #"\n"
                            | #"t" => #"\t"
                            | #"r" => #"\r"
                            | #"\\" => #"\\"
                            | #"'" => #"'"
                            | #"\"" => #"\""
                            | _ => esc
                        in
                          loop (k + 2, ch :: acc)
                        end
                    else loop (k + 1, c :: acc)
                  end
            in
              loop (j + 1, [])
            end
        end

      fun parseIntInf i =
        let
          val j = skipWs i
          val (neg, k0) =
            if j < n andalso String.sub (hdrStr, j) = #"-" then (true, j + 1)
            else if j < n andalso String.sub (hdrStr, j) = #"+" then (false, j + 1)
            else (false, j)
          fun skipZeros k =
            if k < n andalso String.sub (hdrStr, k) = #"0" then skipZeros (k + 1) else k
          val kSig = skipZeros k0
          val hasLeadingZero = kSig > k0
          fun collect (k, cnt, acc) =
            if k < n andalso Char.isDigit (String.sub (hdrStr, k)) then
              if cnt >= 40 then
                if neg then
                  TensorError.fail (TensorError.InvalidFormat, "npy header: negative dimension")
                else
                  TensorError.fail (TensorError.LimitExceeded, "npy header: dimension exceeds limits")
              else
                collect (k + 1, cnt + 1, String.sub (hdrStr, k) :: acc)
            else (acc, k)
          val (digs, kEnd) = collect (kSig, 0, [])
        in
          if List.null digs then
            if hasLeadingZero then (IntInf.fromInt 0, kEnd)
            else TensorError.fail (TensorError.InvalidFormat, "npy header: expected integer in shape tuple")
          else
            let
              val s = String.implode (List.rev digs)
              val v =
                case IntInf.fromString s of
                  SOME x => if neg then IntInf.~ x else x
                | NONE => TensorError.fail (TensorError.InvalidFormat, "npy header: malformed integer")
            in
              (v, kEnd)
            end
        end

      fun parseTuple i =
        let
          val j = expect (i, #"(", "expected '('")
          val k = skipWs j
        in
          if k < n andalso String.sub (hdrStr, k) = #")" then ([], k + 1)
          else
            let
              val (d0, k1) = parseIntInf k
              val k2 = skipWs k1
              fun tailLoop (pos, acc) =
                if pos >= n then
                  TensorError.fail (TensorError.InvalidFormat, "npy header: unterminated tuple")
                else
                  case String.sub (hdrStr, pos) of
                    #")" => (List.rev acc, pos + 1)
                  | #"," =>
                      let val pNext = skipWs (pos + 1)
                      in
                        if pNext < n andalso String.sub (hdrStr, pNext) = #")" then
                          (List.rev acc, pNext + 1)
                        else
                          let val (dv, pAfter) = parseIntInf pNext
                          in tailLoop (skipWs pAfter, dv :: acc) end
                      end
                  | _ => TensorError.fail (TensorError.InvalidFormat, "npy header: expected ',' or ')' in shape")
            in
              if k2 < n andalso String.sub (hdrStr, k2) = #")" then
                TensorError.fail (TensorError.InvalidFormat, "npy header: 1-tuple requires trailing comma '(n,)'")
              else
                tailLoop (k2, [d0])
            end
        end

      fun parseBool i =
        let val j = skipWs i
        in
          if j + 4 <= n andalso String.substring (hdrStr, j, 4) = "True" then
            let val k = j + 4
            in
              if k < n andalso (Char.isAlphaNum (String.sub (hdrStr, k)) orelse String.sub (hdrStr, k) = #"_") then
                TensorError.fail (TensorError.InvalidFormat, "npy header: invalid boolean literal")
              else (true, k)
            end
          else if j + 5 <= n andalso String.substring (hdrStr, j, 5) = "False" then
            let val k = j + 5
            in
              if k < n andalso (Char.isAlphaNum (String.sub (hdrStr, k)) orelse String.sub (hdrStr, k) = #"_") then
                TensorError.fail (TensorError.InvalidFormat, "npy header: invalid boolean literal")
              else (false, k)
            end
          else
            TensorError.fail (TensorError.InvalidFormat, "npy header: expected True or False")
        end

      fun parseValue i =
        let val j = skipWs i
        in
          if j >= n then TensorError.fail (TensorError.InvalidFormat, "npy header: expected value")
          else
            case String.sub (hdrStr, j) of
              #"'" => let val (s, k) = parseString j in (PyStr s, k) end
            | #"\"" => let val (s, k) = parseString j in (PyStr s, k) end
            | #"(" => let val (tup, k) = parseTuple j in (PyTuple tup, k) end
            | _ => let val (b, k) = parseBool j in (PyBool b, k) end
        end

      val start = expect (0, #"{", "expected '{'")
      fun parseEntries (pos, descrOpt, fortranOpt, shapeOpt) =
        let val p = skipWs pos
        in
          if p < n andalso String.sub (hdrStr, p) = #"}" then
            (p + 1, descrOpt, fortranOpt, shapeOpt)
          else
            let
              val (key, p1) = parseString p
              val p2 = expect (p1, #":", "expected ':'")
              val (value, p3) = parseValue p2
              val (descr', fortran', shape') =
                case (key, value) of
                  ("descr", PyStr s) =>
                    if isSome descrOpt then TensorError.fail (TensorError.InvalidFormat, "npy header: duplicate 'descr'")
                    else (SOME s, fortranOpt, shapeOpt)
                | ("fortran_order", PyBool b) =>
                    if isSome fortranOpt then TensorError.fail (TensorError.InvalidFormat, "npy header: duplicate 'fortran_order'")
                    else (descrOpt, SOME b, shapeOpt)
                | ("shape", PyTuple shp) =>
                    if isSome shapeOpt then TensorError.fail (TensorError.InvalidFormat, "npy header: duplicate 'shape'")
                    else (descrOpt, fortranOpt, SOME shp)
                | ("descr", _) => TensorError.fail (TensorError.InvalidFormat, "npy header: 'descr' must be string")
                | ("fortran_order", _) => TensorError.fail (TensorError.InvalidFormat, "npy header: 'fortran_order' must be bool")
                | ("shape", _) => TensorError.fail (TensorError.InvalidFormat, "npy header: 'shape' must be tuple")
                | _ => TensorError.fail (TensorError.InvalidFormat, "npy header: unexpected key '" ^ key ^ "'")
              val p4 = skipWs p3
            in
              if p4 < n andalso String.sub (hdrStr, p4) = #"," then
                parseEntries (p4 + 1, descr', fortran', shape')
              else if p4 < n andalso String.sub (hdrStr, p4) = #"}" then
                (p4 + 1, descr', fortran', shape')
              else
                TensorError.fail (TensorError.InvalidFormat, "npy header: expected ',' or '}'")
            end
        end

      val (endPos, descrOpt, fortranOpt, shapeOpt) = parseEntries (start, NONE, NONE, NONE)
      val tailPos = skipWs endPos
      val () =
        if tailPos <> n then
          TensorError.fail (TensorError.InvalidFormat, "npy header: trailing tokens after dictionary")
        else ()
    in
      case (descrOpt, fortranOpt, shapeOpt) of
        (SOME d, SOME f, SOME s) => {descr = d, fortranOrder = f, shape = s}
      | _ => TensorError.fail (TensorError.InvalidFormat,
               "npy header: missing required key ('descr', 'fortran_order', or 'shape')")
    end

  fun validateAndBuildHeader (lim : TensorError.limits, version : int * int,
                              dataOffset : IntInf.int, totalBytes : IntInf.int,
                              hdrBytes : Word8Vector.vector) : header =
    let
      val hdrStr = Byte.bytesToString hdrBytes
      val {descr, fortranOrder, shape = rawShape} = parseHeaderDict hdrStr
      val (dtId, byteOrd, itemSz) = parseDescr descr
      val rk = List.length rawShape
      val () =
        if rk > #maxRank lim then
          TensorError.fail (TensorError.LimitExceeded,
            "npy: rank " ^ Int.toString rk ^ " exceeds maxRank " ^ Int.toString (#maxRank lim))
        else ()
      val shape =
        List.map (fn d =>
          if IntInf.< (d, IntInf.fromInt 0) then
            TensorError.fail (TensorError.InvalidFormat,
              "npy: negative dimension " ^ IntInf.toString d)
          else if IntInf.> (d, #maxElements lim) orelse IntInf.> (d, maxIntInf) then
            TensorError.fail (TensorError.LimitExceeded,
              "npy: dimension " ^ IntInf.toString d ^ " exceeds limits")
          else IntInf.toInt d) rawShape
      val numElems =
        if List.exists (fn d => d = 0) shape then IntInf.fromInt 0
        else
          List.foldl (fn (d, acc) =>
            let val p = IntInf.* (acc, IntInf.fromInt d)
            in
              if IntInf.> (p, #maxElements lim) then
                TensorError.fail (TensorError.LimitExceeded,
                  "npy: element count exceeds maxElements " ^ IntInf.toString (#maxElements lim))
              else p
            end) (IntInf.fromInt 1) shape
      val dataBytes = IntInf.* (numElems, IntInf.fromInt itemSz)
      val () =
        if IntInf.> (dataBytes, #maxBytes lim) then
          TensorError.fail (TensorError.LimitExceeded,
            "npy: data size " ^ IntInf.toString dataBytes ^ " exceeds maxBytes "
            ^ IntInf.toString (#maxBytes lim))
        else ()
      val requiredTotal = IntInf.+ (dataOffset, dataBytes)
      val () =
        if IntInf.< (totalBytes, requiredTotal) then
          TensorError.fail (TensorError.InvalidFormat,
            "npy: truncated payload (expected " ^ IntInf.toString requiredTotal
            ^ " bytes, got " ^ IntInf.toString totalBytes ^ ")")
        else ()
    in
      {
        version = version,
        dtype = dtId,
        fortranOrder = fortranOrder,
        byteOrder = byteOrd,
        shape = shape,
        dataOffset = dataOffset,
        dataBytes = dataBytes
      }
    end

  (* ---- Byte-Swapping for BigEndian Inputs ---- *)

  fun swapChunkBytes (bytes : Word8Vector.vector, chunkSize : int) : Word8Vector.vector =
    if chunkSize <= 1 then bytes
    else
      let
        val len = Word8Vector.length bytes
        val arr = Word8Array.array (len, 0w0)
        fun loop i =
          if i >= len then ()
          else
            let
              fun swapJ j =
                if j >= chunkSize then ()
                else
                  (Word8Array.update (arr, i + j, Word8Vector.sub (bytes, i + (chunkSize - 1 - j)));
                   swapJ (j + 1))
            in
              swapJ 0;
              loop (i + chunkSize)
            end
        val () = loop 0
      in
        Word8Array.vector arr
      end

  fun normalizeEndianness (hdr : header, payload : Word8Vector.vector) : Word8Vector.vector =
    case #byteOrder hdr of
      Binary.LittleEndian => payload
    | Binary.BigEndian =>
        (case #dtype hdr of
           TensorDtype.C128 => swapChunkBytes (payload, 8)
         | TensorDtype.C64 => swapChunkBytes (payload, 4)
         | dtId =>
             case TensorDtype.itemSize dtId of
               SOME sz => swapChunkBytes (payload, sz)
             | NONE => payload)

  fun payloadToTyped (dt : 'a TensorDtype.dtype, hdr : header, leBytes : Word8Vector.vector) : 'a Tensor.t =
    let
      val ord = if #fortranOrder hdr then Tensor.FOrder else Tensor.COrder
    in
      Tensor.fromBytes dt {shape = #shape hdr, order = ord, bytes = leBytes}
    end

  fun payloadToDyn (hdr : header, leBytes : Word8Vector.vector) : DynTensor.t =
    case #dtype hdr of
      TensorDtype.F64 => DynTensor.F64 (payloadToTyped (TensorDtype.f64, hdr, leBytes))
    | TensorDtype.F32 => DynTensor.F32 (payloadToTyped (TensorDtype.f32, hdr, leBytes))
    | TensorDtype.F16 => DynTensor.F16 (payloadToTyped (TensorDtype.f16, hdr, leBytes))
    | TensorDtype.BF16 => DynTensor.BF16 (payloadToTyped (TensorDtype.bf16, hdr, leBytes))
    | TensorDtype.C128 => DynTensor.C128 (payloadToTyped (TensorDtype.c128, hdr, leBytes))
    | TensorDtype.C64 => DynTensor.C64 (payloadToTyped (TensorDtype.c64, hdr, leBytes))
    | TensorDtype.I64 => DynTensor.I64 (payloadToTyped (TensorDtype.i64, hdr, leBytes))
    | TensorDtype.I32 => DynTensor.I32 (payloadToTyped (TensorDtype.i32, hdr, leBytes))
    | TensorDtype.I16 => DynTensor.I16 (payloadToTyped (TensorDtype.i16, hdr, leBytes))
    | TensorDtype.I8 => DynTensor.I8 (payloadToTyped (TensorDtype.i8, hdr, leBytes))
    | TensorDtype.U64 => DynTensor.U64 (payloadToTyped (TensorDtype.u64, hdr, leBytes))
    | TensorDtype.U32 => DynTensor.U32 (payloadToTyped (TensorDtype.u32, hdr, leBytes))
    | TensorDtype.U16 => DynTensor.U16 (payloadToTyped (TensorDtype.u16, hdr, leBytes))
    | TensorDtype.U8 => DynTensor.U8 (payloadToTyped (TensorDtype.u8, hdr, leBytes))
    | TensorDtype.Bool => DynTensor.Bool (payloadToTyped (TensorDtype.bool, hdr, leBytes))
    | d => TensorError.fail (TensorError.UnsupportedDtype,
             "npy: unsupported dtype " ^ TensorDtype.idName d)

  (* ---- Inspect & Decode ---- *)

  fun parsePreambleAndHeaderLen (lim : TensorError.limits, pre : Word8Vector.vector,
                                 readExtra2 : unit -> Word8Vector.vector)
    : (int * int) * int * int =
    let
      val () = TensorLimits.validate lim
      val () = checkMagic pre
      val major = Word8.toInt (Word8Vector.sub (pre, 6))
      val minor = Word8.toInt (Word8Vector.sub (pre, 7))
      val (preambleLen, hdrLenInf) =
        case (major, minor) of
          (1, 0) =>
            (10, IntInf.fromInt (Binary.getU16LE (pre, 8)))
        | (2, 0) =>
            let
              val ext = readExtra2 ()
              val pre12 = Word8Vector.concat [pre, ext]
            in
              (12, Word32.toLargeInt (Binary.getU32LE (pre12, 8)))
            end
        | (3, 0) =>
            let
              val ext = readExtra2 ()
              val pre12 = Word8Vector.concat [pre, ext]
            in
              (12, Word32.toLargeInt (Binary.getU32LE (pre12, 8)))
            end
        | _ =>
            TensorError.fail (TensorError.InvalidFormat,
              "npy: unsupported format version " ^ Int.toString major ^ "." ^ Int.toString minor)
      val () =
        if IntInf.<= (hdrLenInf, IntInf.fromInt 0) then
          TensorError.fail (TensorError.InvalidFormat, "npy: header length must be positive")
        else if IntInf.> (hdrLenInf, IntInf.fromInt (#maxHeaderBytes lim)) orelse IntInf.> (hdrLenInf, maxIntInf) then
          TensorError.fail (TensorError.LimitExceeded,
            "npy: header length " ^ IntInf.toString hdrLenInf ^ " exceeds maxHeaderBytes "
            ^ Int.toString (#maxHeaderBytes lim))
        else ()
    in
      ((major, minor), preambleLen, IntInf.toInt hdrLenInf)
    end

  fun inspectHeader (lim : TensorError.limits) (bytes : Word8Vector.vector) : header =
    let
      val () = TensorLimits.validate lim
      val len = Word8Vector.length bytes
      val () =
        if len < 10 then
          TensorError.fail (TensorError.InvalidFormat, "npy: buffer too short for header")
        else ()
      val pre = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 0, SOME 10))
      fun extra2 () =
        if len < 12 then
          TensorError.fail (TensorError.InvalidFormat, "npy: buffer too short for v2/v3 header length")
        else
          Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 10, SOME 2))
      val (version, preambleLen, hdrLen) = parsePreambleAndHeaderLen (lim, pre, extra2)
      val dataOffsetInf = IntInf.+ (IntInf.fromInt preambleLen, IntInf.fromInt hdrLen)
      val () =
        if IntInf.< (IntInf.fromInt len, dataOffsetInf) then
          TensorError.fail (TensorError.InvalidFormat, "npy: buffer shorter than header length")
        else ()
      val hdrBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, preambleLen, SOME hdrLen))
    in
      validateAndBuildHeader (lim, version, dataOffsetInf, IntInf.fromInt len, hdrBytes)
    end

  fun inspectSource (lim : TensorError.limits) (src : ByteSource.source) : header =
    let
      val () = TensorLimits.validate lim
      val totalBytes = ByteSource.size src
      val pre =
        ByteSource.readExact (src, IntInf.fromInt 0, 10)
        handle IO.Io _ => TensorError.fail (TensorError.InvalidFormat, "npy: truncated preamble")
      fun extra2 () =
        ByteSource.readExact (src, IntInf.fromInt 10, 2)
        handle IO.Io _ => TensorError.fail (TensorError.InvalidFormat, "npy: truncated v2/v3 header length")
      val (version, preambleLen, hdrLen) = parsePreambleAndHeaderLen (lim, pre, extra2)
      val hdrBytes =
        ByteSource.readExact (src, IntInf.fromInt preambleLen, hdrLen)
        handle IO.Io _ => TensorError.fail (TensorError.InvalidFormat, "npy: truncated header dictionary")
      val dataOffset = IntInf.+ (IntInf.fromInt preambleLen, IntInf.fromInt hdrLen)
    in
      validateAndBuildHeader (lim, version, dataOffset, totalBytes, hdrBytes)
    end

  fun decode (lim : TensorError.limits) (bytes : Word8Vector.vector) : DynTensor.t =
    let
      val hdr = inspectHeader lim bytes
      val () =
        if IntInf.> (#dataBytes hdr, maxIntInf) then
          TensorError.fail (TensorError.LimitExceeded, "npy: payload exceeds int range")
        else ()
      val off = IntInf.toInt (#dataOffset hdr)
      val nBytes = IntInf.toInt (#dataBytes hdr)
      val rawPayload = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, off, SOME nBytes))
      val leBytes = normalizeEndianness (hdr, rawPayload)
    in
      payloadToDyn (hdr, leBytes)
    end

  fun decodeAs (lim : TensorError.limits) (dt : 'a TensorDtype.dtype) (bytes : Word8Vector.vector) : 'a Tensor.t =
    let
      val hdr = inspectHeader lim bytes
      val () =
        if #dtype hdr = TensorDtype.id dt then ()
        else TensorError.fail (TensorError.DtypeMismatch,
               "npy: expected dtype " ^ TensorDtype.name dt ^ ", got " ^ TensorDtype.idName (#dtype hdr))
      val () =
        if IntInf.> (#dataBytes hdr, maxIntInf) then
          TensorError.fail (TensorError.LimitExceeded, "npy: payload exceeds int range")
        else ()
      val off = IntInf.toInt (#dataOffset hdr)
      val nBytes = IntInf.toInt (#dataBytes hdr)
      val rawPayload = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, off, SOME nBytes))
      val leBytes = normalizeEndianness (hdr, rawPayload)
    in
      payloadToTyped (dt, hdr, leBytes)
    end

  fun readSource (lim : TensorError.limits) (src : ByteSource.source) : DynTensor.t =
    let
      val hdr = inspectSource lim src
      val () =
        if IntInf.> (#dataBytes hdr, maxIntInf) then
          TensorError.fail (TensorError.LimitExceeded, "npy: payload exceeds int range")
        else ()
      val nBytes = IntInf.toInt (#dataBytes hdr)
      val rawPayload =
        if nBytes = 0 then Word8Vector.fromList []
        else
          ByteSource.readExact (src, #dataOffset hdr, nBytes)
          handle IO.Io _ => TensorError.fail (TensorError.InvalidFormat, "npy: truncated payload")
      val leBytes = normalizeEndianness (hdr, rawPayload)
    in
      payloadToDyn (hdr, leBytes)
    end

  fun readFile (lim : TensorError.limits) (path : string) : DynTensor.t =
    let
      val src = ByteSource.fromFile path
      val res = readSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  (* ---- Encoding ---- *)

  fun formatShapeTuple (shp : int list) : string =
    case shp of
      [] => "()"
    | [d] => "(" ^ Int.toString d ^ ",)"
    | _ => "(" ^ String.concatWith ", " (List.map Int.toString shp) ^ ")"

  fun buildHeaderBytes (dtId : TensorDtype.dtype_id, fortranOrder : bool, shp : int list) : Word8Vector.vector =
    let
      val descr = dtypeToDescr dtId
      val fStr = if fortranOrder then "True" else "False"
      val sStr = formatShapeTuple shp
      val baseDict =
        "{'descr': '" ^ descr ^ "', 'fortran_order': " ^ fStr ^ ", 'shape': " ^ sStr ^ ", }"
      val baseLen = String.size baseDict
      (* Try v1.0 (preamble 10 bytes) if fits in 65535, else v2.0 (preamble 12 bytes).
         Pad to 64-byte alignment ending with '\n'. *)
      val minTotal1 = 10 + baseLen + 1
      val pad1 = (64 - (minTotal1 mod 64)) mod 64
      val hdrLen1 = baseLen + pad1 + 1
    in
      if hdrLen1 <= 65535 then
        let
          val hdrStr = baseDict ^ CharVector.tabulate (pad1, fn _ => #" ") ^ "\n"
          val hdrVec = Byte.stringToBytes hdrStr
          val pre = Word8Array.array (10, 0w0)
          val () =
            let
              fun setM (_, []) = ()
                | setM (i, b :: bs) = (Word8Array.update (pre, i, b); setM (i + 1, bs))
            in setM (0, magicBytes) end
          val () = Word8Array.update (pre, 6, 0w1)
          val () = Word8Array.update (pre, 7, 0w0)
          val () = Binary.setU16LE (pre, 8, hdrLen1)
        in
          Word8Vector.concat [Word8Array.vector pre, hdrVec]
        end
      else
        let
          val minTotal2 = 12 + baseLen + 1
          val pad2 = (64 - (minTotal2 mod 64)) mod 64
          val hdrLen2 = baseLen + pad2 + 1
          val hdrStr = baseDict ^ CharVector.tabulate (pad2, fn _ => #" ") ^ "\n"
          val hdrVec = Byte.stringToBytes hdrStr
          val pre = Word8Array.array (12, 0w0)
          val () =
            let
              fun setM (_, []) = ()
                | setM (i, b :: bs) = (Word8Array.update (pre, i, b); setM (i + 1, bs))
            in setM (0, magicBytes) end
          val () = Word8Array.update (pre, 6, 0w2)
          val () = Word8Array.update (pre, 7, 0w0)
          val () = Binary.setU32LE (pre, 8, Word32.fromInt hdrLen2)
        in
          Word8Vector.concat [Word8Array.vector pre, hdrVec]
        end
    end

  fun encodeTypedBytes (t : 'a Tensor.t) : Word8Vector.vector * Word8Vector.vector =
    let
      val dtId = Tensor.dtypeId t
      val isFortran =
        Tensor.rank t >= 2 andalso Tensor.isFContiguous t andalso not (Tensor.isCContiguous t)
      val hdrBytes = buildHeaderBytes (dtId, isFortran, Tensor.shape t)
      val payload =
        if isFortran then Tensor.toCompactBytes (Tensor.transpose t)
        else Tensor.toCompactBytes t
    in
      (hdrBytes, payload)
    end

  fun encodeParts (dyn : DynTensor.t) : Word8Vector.vector * Word8Vector.vector =
    case dyn of
      DynTensor.F64 t => encodeTypedBytes t
    | DynTensor.F32 t => encodeTypedBytes t
    | DynTensor.F16 t => encodeTypedBytes t
    | DynTensor.BF16 t => encodeTypedBytes t
    | DynTensor.C128 t => encodeTypedBytes t
    | DynTensor.C64 t => encodeTypedBytes t
    | DynTensor.I64 t => encodeTypedBytes t
    | DynTensor.I32 t => encodeTypedBytes t
    | DynTensor.I16 t => encodeTypedBytes t
    | DynTensor.I8 t => encodeTypedBytes t
    | DynTensor.U64 t => encodeTypedBytes t
    | DynTensor.U32 t => encodeTypedBytes t
    | DynTensor.U16 t => encodeTypedBytes t
    | DynTensor.U8 t => encodeTypedBytes t
    | DynTensor.Bool t => encodeTypedBytes t
    | DynTensor.IntInf _ =>
        TensorError.fail (TensorError.UnsupportedDtype, "npy: IntInf tensors cannot be encoded in .npy format")
    | DynTensor.Rational _ =>
        TensorError.fail (TensorError.UnsupportedDtype, "npy: Rational tensors cannot be encoded in .npy format")
    | DynTensor.Boxed _ =>
        TensorError.fail (TensorError.UnsupportedDtype, "npy: boxed tensors cannot be encoded in .npy format")

  fun encode (dyn : DynTensor.t) : Word8Vector.vector =
    let
      val (hdr, payload) = encodeParts dyn
    in
      Word8Vector.concat [hdr, payload]
    end

  fun encodeTyped (t : 'a Tensor.t) : Word8Vector.vector =
    encode (DynTensor.pack t)

  fun writeSink (sink : ByteSink.sink, dyn : DynTensor.t) : unit =
    let
      val (hdr, payload) = encodeParts dyn
    in
      ByteSink.writeBytes (sink, hdr);
      ByteSink.writeBytes (sink, payload)
    end

  fun writeFile (path : string, dyn : DynTensor.t) : unit =
    let
      val sink = ByteSink.toFile path
      val () = writeSink (sink, dyn) handle ex => (ByteSink.close sink; raise ex)
    in
      ByteSink.close sink
    end
end
