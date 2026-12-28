(* Bomb-bounded single-file JSON + `.safetensors` model container codec with a
   fixed 24-byte header (`4-byte magic | u32 version | u64 jsonLen | u64 safetensorsLen`),
   RFC 8785 JCS canonical JSON metadata, and streaming header inspection.

   Implements: TENSOR_BUNDLE *)
structure TensorBundle :> TENSOR_BUNDLE =
struct
  type format_spec = {
    magic : string,
    version : int,
    formatName : string
  }

  type header = {
    magic : string,
    version : int,
    jsonBytes : IntInf.int,
    safetensorsBytes : IntInf.int
  }

  type payload = {
    meta : Json.value,
    tensors : (string * DynTensor.t) list
  }

  val headerFixedBytes = 24

  val maxIntInf =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  val u32Bound = IntInf.pow (IntInf.fromInt 2, 32)

  fun validateSpec (spec : format_spec) : unit =
    let
      val m = #magic spec
      val v = #version spec
      val vInf = IntInf.fromInt v
      val isAscii4 =
        String.size m = 4
        andalso CharVector.all (fn c => Char.ord c < 128) m
    in
      if not isAscii4 then
        TensorError.fail (TensorError.InvalidFormat,
          #formatName spec ^ ": magic must be exactly 4 ASCII bytes")
      else if IntInf.< (vInf, IntInf.fromInt 1) orelse IntInf.>= (vInf, u32Bound) then
        TensorError.fail (TensorError.InvalidFormat,
          #formatName spec ^ ": format version must be in [1, 2^32 - 1]")
      else ()
    end

  fun jsonLimitsFor (lim : TensorError.limits, metaLen : int) : JsonConfig.config =
    let
      val maxIn =
        if IntInf.< (#maxBytes lim, IntInf.fromInt metaLen) then
          IntInf.toInt (#maxBytes lim)
        else metaLen
      val maxInPos = Int.max (1, maxIn)
      val defLim = JsonConfig.defaultLimits
      val jlim : JsonConfig.limits = {
        maxDepth = #maxDepth defLim,
        maxStringBytes = SOME maxInPos,
        maxNumberBytes = #maxNumberBytes defLim,
        maxArrayItems = #maxArrayItems defLim,
        maxObjectMembers = #maxObjectMembers defLim,
        maxInputBytes = SOME maxInPos,
        maxPatchCopyNodes = NONE
      }
    in
      JsonConfig.withLimits jlim JsonConfig.default
    end

  fun encode (spec : format_spec) ({meta, tensors} : payload) : Word8Vector.vector =
    let
      val () = validateSpec spec
      val metaStr =
        Json.encodeCanonical meta
        handle JsonPos.JsonError err =>
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": canonical JSON encoding failed: " ^ #message err)
      val metaBytes = Byte.stringToBytes metaStr
      val stBytes =
        if List.null tensors then Word8Vector.fromList []
        else
          TensorSafetensors.encode {
            metadata = [
              ("format", #formatName spec),
              ("version", Int.toString (#version spec))
            ],
            tensors = tensors
          }
      val hdr = Word8Array.array (headerFixedBytes, 0w0)
      val mBytes = Byte.stringToBytes (#magic spec)
      fun copyMagic i =
        if i >= 4 then ()
        else (Word8Array.update (hdr, i, Word8Vector.sub (mBytes, i)); copyMagic (i + 1))
      val () = copyMagic 0
      val () = Binary.setU32LE (hdr, 4, Word32.fromLargeInt (IntInf.fromInt (#version spec)))
      val () = Binary.setU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length metaBytes))
      val () = Binary.setU64LE (hdr, 16, IntInf.fromInt (Word8Vector.length stBytes))
    in
      Word8Vector.concat [Word8Array.vector hdr, metaBytes, stBytes]
    end

  fun inspectSource (spec : format_spec) (lim : TensorError.limits) (src : ByteSource.source) : header =
    let
      val () = validateSpec spec
      val () = TensorLimits.validate lim
      val totalSize = ByteSource.size src
      val () =
        if IntInf.> (totalSize, #maxBytes lim) then
          TensorError.fail (TensorError.LimitExceeded,
            #formatName spec ^ ": payload size " ^ IntInf.toString totalSize ^ " exceeds maxBytes")
        else if IntInf.< (totalSize, IntInf.fromInt headerFixedBytes) then
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": payload shorter than 24-byte header")
        else ()
      val hdrBytes =
        ByteSource.readExact (src, IntInf.fromInt 0, headerFixedBytes)
        handle IO.Io _ =>
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": truncated 24-byte header")
      val magic = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (hdrBytes, 0, SOME 4)))
      val verInf = Word32.toLargeInt (Binary.getU32LE (hdrBytes, 4))
      val jsonBytes = Binary.getU64LE (hdrBytes, 8)
      val stBytes = Binary.getU64LE (hdrBytes, 16)
      val () =
        if magic <> #magic spec then
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": invalid magic bytes")
        else if verInf <> IntInf.fromInt (#version spec) then
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": unsupported format version " ^ IntInf.toString verInf)
        else if IntInf.<= (jsonBytes, IntInf.fromInt 0) then
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": JSON metadata length must be positive")
        else if IntInf.< (stBytes, IntInf.fromInt 0) then
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": safetensors length cannot be negative")
        else if IntInf.> (jsonBytes, #maxBytes lim) orelse IntInf.> (stBytes, #maxBytes lim) then
          TensorError.fail (TensorError.LimitExceeded,
            #formatName spec ^ ": section length exceeds maxBytes")
        else if IntInf.+ (IntInf.fromInt headerFixedBytes, IntInf.+ (jsonBytes, stBytes)) <> totalSize then
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": header lengths do not match total size")
        else ()
    in
      {
        magic = magic,
        version = #version spec,
        jsonBytes = jsonBytes,
        safetensorsBytes = stBytes
      }
    end

  fun readSource (spec : format_spec) (lim : TensorError.limits) (src : ByteSource.source) : payload =
    let
      val hdr = inspectSource spec lim src
      val jsonBytes = #jsonBytes hdr
      val stBytes = #safetensorsBytes hdr
      val () =
        if IntInf.> (jsonBytes, maxIntInf) then
          TensorError.fail (TensorError.LimitExceeded,
            #formatName spec ^ ": JSON metadata length exceeds int range")
        else ()
      val metaLen = IntInf.toInt jsonBytes
      val metaBytes =
        ByteSource.readExact (src, IntInf.fromInt headerFixedBytes, metaLen)
        handle IO.Io _ =>
          TensorError.fail (TensorError.InvalidFormat,
            #formatName spec ^ ": truncated JSON metadata")
      val jsonCfg = jsonLimitsFor (lim, metaLen)
      val meta =
        Json.parseBytes jsonCfg metaBytes
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            TensorError.fail (TensorError.LimitExceeded,
              #formatName spec ^ ": JSON limit exceeded: " ^ #message err)
          else
            TensorError.fail (TensorError.InvalidFormat,
              #formatName spec ^ ": malformed JSON metadata: " ^ #message err)
      val tensors =
        if stBytes = IntInf.fromInt 0 then []
        else
          let
            val baseOff = IntInf.+ (IntInf.fromInt headerFixedBytes, jsonBytes)
            val subSrc = ByteSource.fromReader {
              size = stBytes,
              readAt = fn (off, n) =>
                if IntInf.< (off, IntInf.fromInt 0) orelse n < 0 then raise Subscript
                else if IntInf.>= (off, stBytes) then Word8Vector.fromList []
                else
                  let
                    val avail = IntInf.- (stBytes, off)
                    val takeN = if IntInf.< (IntInf.fromInt n, avail) then n else IntInf.toInt avail
                  in
                    ByteSource.readAt (src, IntInf.+ (baseOff, off), takeN)
                  end,
              close = fn () => ()
            }
            val _ = TensorSafetensors.inspectSource lim subSrc
            val () =
              if IntInf.> (stBytes, maxIntInf) then
                TensorError.fail (TensorError.LimitExceeded,
                  #formatName spec ^ ": safetensors section exceeds int range")
              else ()
            val stLen = IntInf.toInt stBytes
            val stRaw =
              ByteSource.readExact (src, baseOff, stLen)
              handle IO.Io _ =>
                TensorError.fail (TensorError.InvalidFormat,
                  #formatName spec ^ ": truncated safetensors payload")
            val decoded = TensorSafetensors.decode lim stRaw
          in
            #tensors decoded
          end
    in
      {meta = meta, tensors = tensors}
    end

  fun decode (spec : format_spec) (lim : TensorError.limits) (bytes : Word8Vector.vector) : payload =
    let
      val src = ByteSource.fromBytes bytes
      val res = readSource spec lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun readFile (spec : format_spec) (lim : TensorError.limits) (path : string) : payload =
    let
      val src = ByteSource.fromFile path
      val res = readSource spec lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun writeAtomic (spec : format_spec) (path : string, p : payload) : unit =
    FileIo.writeBytesAtomic (path, encode spec p)
end
