(* Complete Khronos glTF 2.0 and GLB reader, validator, and writer supporting
   all accessor types, sparse accessors, embedded/external PNG and JPEG textures,
   PBR Metallic-Roughness + Khronos material/lighting/quantization/instancing
   extensions, `EXT_meshopt_compression`, and `KHR_draco_mesh_compression`. *)

(* Implements: MESH_GLTF *)
structure MeshGltf :> MESH_GLTF =
struct
  type resolver = string -> Word8Vector.vector option

  datatype image_codec =
      EncodePng
    | EncodeJpeg of {quality : int}

  datatype compression_mode =
      CompressNone
    | CompressMeshopt of {filterNormals : bool}
    | CompressDraco of MeshDraco.encode_options

  type read_options = {
    limits : MeshIoLimits.limits,
    resolver : resolver,
    decodeImages : bool,
    decodeCompressed : bool,
    strictSpec : bool
  }

  type write_options = {
    binaryGlb : bool,
    embedDataUris : bool,
    prettyJson : bool,
    imageCodec : image_codec,
    compression : compression_mode,
    quantizePositions : bool,
    generator : string
  }

  type gltf_asset = {
    scene : MeshScene.scene,
    images : Image.t option vector,
    extensionsUsed : string list,
    extensionsRequired : string list,
    assetVersion : string,
    generator : string option,
    copyright : string option,
    extras : Json.value option
  }

  type validation_issue = {
    severity : string,
    code : string,
    pointer : string,
    message : string
  }

  (* ---- Error helpers ---- *)

  fun failFmt (code, msg) = MeshError.fail (MeshError.Format, code, msg)
  fun failSyn (code, msg) = MeshError.fail (MeshError.Syntax, code, msg)
  fun failUnsup (code, msg) = MeshError.fail (MeshError.Unsupported, code, msg)
  fun failAttr (code, msg) = MeshError.fail (MeshError.InvalidAttribute, code, msg)
  fun failIdx (code, msg) = MeshError.fail (MeshError.InvalidIndex, code, msg)
  fun failLim (code, msg) = MeshError.fail (MeshError.LimitExceeded, code, msg)
  fun failExt (code, msg) = MeshError.fail (MeshError.ExternalRef, code, msg)
  fun failComp (code, msg) = MeshError.fail (MeshError.Compression, code, msg)
  fun failIo (code, msg) = MeshError.fail (MeshError.IoError, code, msg)

  (* ---- String and path helpers ---- *)

  fun asciiLower (s : string) : string = String.map Char.toLower s

  (* ---- Resolvers ---- *)

  fun denyExternal (uri : string) : Word8Vector.vector option =
    failExt ("GLTF_EXTERNAL_DENIED",
      "external glTF URI '" ^ uri ^ "' denied by policy")

  val sandboxDirResolver : string -> resolver =
    MeshIoUtil.sandboxDirResolver {
      prefix = "GLTF",
      percentDecode = true,
      rejectUriScheme = true
    }

  val defaultReadOptions : read_options = {
    limits = MeshIoLimits.default,
    resolver = denyExternal,
    decodeImages = true,
    decodeCompressed = true,
    strictSpec = false
  }

  val defaultWriteOptions : write_options = {
    binaryGlb = true,
    embedDataUris = true,
    prettyJson = false,
    imageCodec = EncodePng,
    compression = CompressNone,
    quantizePositions = false,
    generator = "Rune MeshGltf 2.0"
  }

  (* ---- Data URI parsing ---- *)

  fun isDataUri (uri : string) : bool =
    String.size uri >= 5 andalso asciiLower (String.substring (uri, 0, 5)) = "data:"

  fun decodeDataUri (uri : string, maxBytes : IntInf.int) : Word8Vector.vector * string option =
    let
      val rest = String.extract (uri, 5, NONE)
      val (beforeComma, afterComma) = Substring.splitl (fn c => c <> #",") (Substring.full rest)
    in
      if Substring.isEmpty afterComma then
        failFmt ("GLTF_DATA_URI", "malformed data URI missing comma separator")
      else
        let
          val meta = Substring.string beforeComma
          val payload = Substring.string (Substring.triml 1 afterComma)
          val parts = String.fields (fn c => c = #";") meta
          val isBase64 =
            case List.rev parts of
              last :: _ => asciiLower last = "base64"
            | [] => false
          val mimeOpt =
            case parts of
              [] => NONE
            | p0 :: _ =>
                if p0 = "" orelse asciiLower p0 = "base64" orelse String.isSubstring "=" p0 then NONE
                else SOME (asciiLower p0)
          val bytes =
            if isBase64 then
              let
                val est =
                  IntInf.+ (
                    IntInf.div (IntInf.* (IntInf.fromInt (String.size payload), IntInf.fromInt 3), IntInf.fromInt 4),
                    IntInf.fromInt 4)
                val () =
                  if IntInf.> (est, IntInf.+ (maxBytes, IntInf.fromInt 16)) then
                    failLim ("GLTF_DATA_URI_LIMIT",
                      "base64 data URI exceeds resource limit (" ^ IntInf.toString maxBytes ^ " bytes)")
                  else ()
              in
                case Base64.decodeWith Base64.standardLenient payload of
                  SOME v =>
                    if IntInf.> (IntInf.fromInt (Word8Vector.length v), maxBytes) then
                      failLim ("GLTF_DATA_URI_LIMIT", "decoded data URI exceeds resource limit")
                    else v
                | NONE =>
                    failFmt ("GLTF_DATA_URI_B64", "invalid base64 payload in data URI")
              end
            else
              MeshIoUtil.percentDecodeBytes (payload, maxBytes)
        in
          (bytes, mimeOpt)
        end
    end

  (* ---- GLB binary parsing ---- *)

  val glbMagic : Word32.word = 0wx46546C67 (* "glTF" LE *)
  val glbJsonType : Word32.word = 0wx4E4F534A (* "JSON" LE *)
  val glbBinType : Word32.word = 0wx004E4942 (* "BIN\0" LE *)

  fun isGlb (bytes : Word8Vector.vector) : bool =
    Word8Vector.length bytes >= 12
    andalso Binary.getU32LE (bytes, 0) = glbMagic

  fun sliceBytes (bytes : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, off, SOME len))

  fun parseGlb (opts : read_options, bytes : Word8Vector.vector) : Word8Vector.vector * Word8Vector.vector option =
    let
      val len = Word8Vector.length bytes
      val limits = #limits opts
    in
      if len < 20 then
        failFmt ("GLB_TRUNCATED", "GLB buffer shorter than minimum 20-byte header + chunk")
      else
        let
          val magic = Binary.getU32LE (bytes, 0)
          val version = Binary.getU32LE (bytes, 4)
          val declaredLenInf = Word32.toLargeInt (Binary.getU32LE (bytes, 8))
        in
          if magic <> glbMagic then
            failFmt ("GLB_MAGIC", "invalid GLB magic header")
          else if version <> 0w2 then
            failUnsup ("GLB_VERSION", "unsupported GLB version " ^ Word32.fmt StringCvt.DEC version)
          else if declaredLenInf < IntInf.fromInt 20 orelse declaredLenInf > IntInf.fromInt len then
            failFmt ("GLB_LENGTH", "GLB declared length out of bounds")
          else if #strictSpec opts andalso declaredLenInf <> IntInf.fromInt len then
            failFmt ("GLB_TRAILING", "GLB length does not match buffer size")
          else
            let
              val () = MeshIoLimits.checkBufferBytes (limits, declaredLenInf)
              val totalLen = IntInf.toInt declaredLenInf
              val jsonLenInf = Word32.toLargeInt (Binary.getU32LE (bytes, 12))
              val jsonType = Binary.getU32LE (bytes, 16)
              val () = MeshIoLimits.checkBufferBytes (limits, jsonLenInf)
              val () =
                if jsonType <> glbJsonType then
                  failFmt ("GLB_FIRST_CHUNK", "first GLB chunk must be JSON")
                else if jsonLenInf mod IntInf.fromInt 4 <> IntInf.fromInt 0 then
                  failFmt ("GLB_CHUNK_ALIGN", "GLB JSON chunk length is not 4-byte aligned")
                else if IntInf.+ (IntInf.fromInt 20, jsonLenInf) > declaredLenInf then
                  failFmt ("GLB_JSON_TRUNCATED", "GLB JSON chunk extends past container length")
                else ()
              val jsonLen = IntInf.toInt jsonLenInf
              val jsonChunk = sliceBytes (bytes, 20, jsonLen)
              val () =
                if #strictSpec opts andalso jsonLen >= 3
                   andalso Word8Vector.sub (jsonChunk, 0) = 0wxEF
                   andalso Word8Vector.sub (jsonChunk, 1) = 0wxBB
                   andalso Word8Vector.sub (jsonChunk, 2) = 0wxBF
                then failFmt ("GLB_JSON_BOM", "GLB JSON chunk must not start with UTF-8 BOM")
                else ()
              fun scanChunks (pos, binOpt) =
                if pos = totalLen then binOpt
                else if pos + 8 > totalLen then
                  failFmt ("GLB_CHUNK_HDR_TRUNC", "truncated GLB chunk header")
                else
                  let
                    val cLenInf = Word32.toLargeInt (Binary.getU32LE (bytes, pos))
                    val cType = Binary.getU32LE (bytes, pos + 4)
                    val () = MeshIoLimits.checkBufferBytes (limits, cLenInf)
                    val () =
                      if cLenInf mod IntInf.fromInt 4 <> IntInf.fromInt 0 then
                        failFmt ("GLB_CHUNK_ALIGN", "GLB chunk length is not 4-byte aligned")
                      else if IntInf.+ (IntInf.fromInt (pos + 8), cLenInf) > declaredLenInf then
                        failFmt ("GLB_CHUNK_TRUNC", "GLB chunk extends past container length")
                      else if #strictSpec opts andalso cType = glbJsonType then
                        failFmt ("GLB_DUP_JSON", "duplicate JSON chunk in GLB")
                      else ()
                    val cLen = IntInf.toInt cLenInf
                    val binOpt' =
                      if cType = glbBinType then
                        case binOpt of
                          NONE => SOME (sliceBytes (bytes, pos + 8, cLen))
                        | SOME _ =>
                            if #strictSpec opts then
                              failFmt ("GLB_DUP_BIN", "duplicate BIN chunk in GLB")
                            else binOpt
                      else binOpt
                  in
                    scanChunks (pos + 8 + cLen, binOpt')
                  end
              val binChunkOpt = scanChunks (20 + jsonLen, NONE)
            in
              (jsonChunk, binChunkOpt)
            end
        end
    end

  (* ---- JSON helpers ---- *)

  fun parseJsonBytes (opts : read_options, bytes : Word8Vector.vector) : Json.value =
    let
      val limits = #limits opts
      val n = Word8Vector.length bytes
      val clean =
        if n >= 3
           andalso Word8Vector.sub (bytes, 0) = 0wxEF
           andalso Word8Vector.sub (bytes, 1) = 0wxBB
           andalso Word8Vector.sub (bytes, 2) = 0wxBF
        then sliceBytes (bytes, 3, n - 3)
        else bytes
      val maxBytesCap = IntInf.toInt (IntInf.min (MeshIoUtil.maxIntInf, #maxBufferBytes limits))
      val maxInput = Int.max (Word8Vector.length clean, maxBytesCap)
      val maxDepth = Int.max (64, Int.min (512, #maxSceneDepth (MeshIoLimits.core limits) * 4))
      val baseLim = JsonConfig.defaultLimits
      val jsonLim : JsonConfig.limits = {
        maxDepth = SOME maxDepth,
        maxStringBytes = SOME maxInput,
        maxNumberBytes = #maxNumberBytes baseLim,
        maxArrayItems = #maxArrayItems baseLim,
        maxObjectMembers = #maxObjectMembers baseLim,
        maxInputBytes = SOME maxInput,
        maxPatchCopyNodes = #maxPatchCopyNodes baseLim
      }
      val cfg =
        JsonConfig.withLimits jsonLim
          (JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate JsonConfig.default)
    in
      Json.parseBytes cfg clean
      handle JsonPos.JsonError err =>
        let val msg = JsonPos.formatError err
        in
          case #category err of
            JsonPos.Limit => failLim ("GLTF_JSON_LIMIT", msg)
          | JsonPos.DuplicateKey => failFmt ("GLTF_JSON_DUP_KEY", msg)
          | JsonPos.Utf8 => failFmt ("GLTF_JSON_UTF8", msg)
          | _ => failSyn ("GLTF_JSON_PARSE", msg)
        end
    end

  fun asObject (whereStr : string, v : Json.value) : (string * Json.value) list =
    case Json.toObject v of
      SOME ms => ms
    | NONE => failFmt ("GLTF_JSON_OBJECT", whereStr ^ " must be a JSON object")

  fun asArray (whereStr : string, v : Json.value) : Json.value list =
    case Json.toArray v of
      SOME xs => xs
    | NONE => failFmt ("GLTF_JSON_ARRAY", whereStr ^ " must be a JSON array")

  fun asString (whereStr : string, v : Json.value) : string =
    case Json.toStringVal v of
      SOME s => s
    | NONE => failFmt ("GLTF_JSON_STRING", whereStr ^ " must be a JSON string")

  fun asBool (whereStr : string, v : Json.value) : bool =
    case Json.toBool v of
      SOME b => b
    | NONE => failFmt ("GLTF_JSON_BOOL", whereStr ^ " must be a JSON boolean")

  fun asInt (whereStr : string, v : Json.value) : int =
    case Json.toInt v of
      SOME i => i
    | NONE =>
        (case Json.toIntInf v of
           SOME _ => failLim ("GLTF_INT_OVERFLOW", whereStr ^ " integer overflows host range")
         | NONE => failFmt ("GLTF_JSON_INT", whereStr ^ " must be an integer"))

  fun asReal (whereStr : string, v : Json.value) : real =
    case Json.toReal v of
      SOME x =>
        if Real.isFinite x then x
        else failFmt ("GLTF_JSON_NONFINITE", whereStr ^ " must be finite")
    | NONE => failFmt ("GLTF_JSON_NUMBER", whereStr ^ " must be a JSON number")

  fun optField (k : string, obj : Json.value) : Json.value option =
    Json.getField (k, obj)

  fun reqField (whereStr : string, k : string, obj : Json.value) : Json.value =
    case Json.getField (k, obj) of
      SOME v => v
    | NONE => failFmt ("GLTF_MISSING_FIELD", whereStr ^ " missing required field '" ^ k ^ "'")

  fun optString (whereStr, k, obj) : string option =
    Option.map (fn v => asString (whereStr ^ "." ^ k, v)) (optField (k, obj))

  fun optInt (whereStr, k, obj) : int option =
    Option.map (fn v => asInt (whereStr ^ "." ^ k, v)) (optField (k, obj))

  fun optBool (whereStr, k, obj, def) : bool =
    case optField (k, obj) of
      NONE => def
    | SOME v => asBool (whereStr ^ "." ^ k, v)

  fun optReal (whereStr, k, obj, def) : real =
    case optField (k, obj) of
      NONE => def
    | SOME v => asReal (whereStr ^ "." ^ k, v)

  fun optRealOpt (whereStr, k, obj) : real option =
    Option.map (fn v => asReal (whereStr ^ "." ^ k, v)) (optField (k, obj))

  fun optStringList (whereStr, k, obj) : string list =
    case optField (k, obj) of
      NONE => []
    | SOME v => List.map (fn x => asString (whereStr ^ "." ^ k ^ "[]", x)) (asArray (whereStr ^ "." ^ k, v))

  fun optObjArray (whereStr, k, obj) : Json.value vector =
    case optField (k, obj) of
      NONE => Vector.fromList []
    | SOME v => Vector.fromList (asArray (whereStr ^ "." ^ k, v))

  fun optIntVec (whereStr, k, obj) : int vector =
    case optField (k, obj) of
      NONE => Vector.fromList []
    | SOME v =>
        Vector.fromList (List.map (fn x => asInt (whereStr ^ "." ^ k ^ "[]", x)) (asArray (whereStr ^ "." ^ k, v)))

  fun readVec3 (whereStr, v) : real * real * real =
    case asArray (whereStr, v) of
      [a, b, c] => (asReal (whereStr ^ "[0]", a), asReal (whereStr ^ "[1]", b), asReal (whereStr ^ "[2]", c))
    | _ => failFmt ("GLTF_VEC3_LEN", whereStr ^ " must have 3 elements")

  fun readVec4 (whereStr, v) : real * real * real * real =
    case asArray (whereStr, v) of
      [a, b, c, d] =>
        (asReal (whereStr ^ "[0]", a), asReal (whereStr ^ "[1]", b),
         asReal (whereStr ^ "[2]", c), asReal (whereStr ^ "[3]", d))
    | _ => failFmt ("GLTF_VEC4_LEN", whereStr ^ " must have 4 elements")

  fun readVec2 (whereStr, v) : real * real =
    case asArray (whereStr, v) of
      [a, b] => (asReal (whereStr ^ "[0]", a), asReal (whereStr ^ "[1]", b))
    | _ => failFmt ("GLTF_VEC2_LEN", whereStr ^ " must have 2 elements")

  (* ---- Supported extensions ---- *)

  val supportedExtensions : string list = [
    "KHR_materials_unlit",
    "KHR_materials_emissive_strength",
    "KHR_materials_ior",
    "KHR_materials_specular",
    "KHR_materials_transmission",
    "KHR_materials_clearcoat",
    "KHR_materials_sheen",
    "KHR_materials_pbrSpecularGlossiness",
    "KHR_texture_transform",
    "KHR_lights_punctual",
    "KHR_mesh_quantization",
    "EXT_mesh_gpu_instancing",
    "EXT_meshopt_compression",
    "KHR_draco_mesh_compression"
  ]

  fun isSupportedExtension (decodeCompressed : bool) (ext : string) : bool =
    if (ext = "EXT_meshopt_compression" orelse ext = "KHR_draco_mesh_compression")
       andalso not decodeCompressed
    then false
    else List.exists (fn e => e = ext) supportedExtensions

  (* ---- Buffers and BufferViews ---- *)

  type decoded_bv = {
    bytes : Word8Vector.vector,
    byteStride : int option
  }

  fun loadBuffers (opts : read_options, root : Json.value, binOpt : Word8Vector.vector option)
      : Word8Vector.vector option vector =
    let
      val limits = #limits opts
      val bufJsons = optObjArray ("gltf", "buffers", root)
      val nBufs = Vector.length bufJsons
      val maxBuffers = #maxBuffers (MeshIoLimits.core limits)
      val () =
        if nBufs > maxBuffers then
          failLim ("GLTF_MAX_BUFFERS",
            "buffer count (" ^ Int.toString nBufs ^ ") exceeds maxBuffers ("
            ^ Int.toString maxBuffers ^ ")")
        else ()
      val totalBytes = ref (IntInf.fromInt 0)
    in
      Vector.tabulate (nBufs, fn i =>
        let
          val pfx = "buffers[" ^ Int.toString i ^ "]"
          val bj = Vector.sub (bufJsons, i)
          val _ = asObject (pfx, bj)
          val byteLen = asInt (pfx ^ ".byteLength", reqField (pfx, "byteLength", bj))
          val () =
            if byteLen < 0 then
              failFmt ("GLTF_NEG_BUFLEN", pfx ^ ".byteLength must be non-negative")
            else ()
          val () = MeshIoLimits.checkBufferBytes (limits, IntInf.fromInt byteLen)
          val isMeshoptFallback =
            case optField ("extensions", bj) of
              SOME exts =>
                (case optField ("EXT_meshopt_compression", exts) of
                   SOME mo => optBool (pfx ^ ".EXT_meshopt_compression", "fallback", mo, false)
                 | NONE => false)
            | NONE => false
        in
          case optString (pfx, "uri", bj) of
            NONE =>
              (case (i, binOpt) of
                 (0, SOME binBytes) =>
                   if Word8Vector.length binBytes < byteLen then
                     failFmt ("GLTF_BIN_SHORT",
                       pfx ^ ".byteLength (" ^ Int.toString byteLen
                       ^ ") exceeds GLB BIN chunk (" ^ Int.toString (Word8Vector.length binBytes) ^ ")")
                   else
                     (totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt byteLen);
                      MeshIoLimits.checkBufferBytes (limits, !totalBytes);
                      SOME (sliceBytes (binBytes, 0, byteLen)))
               | _ =>
                   if isMeshoptFallback then NONE
                   else failFmt ("GLTF_MISSING_BUFFER_URI", pfx ^ " has no uri and no GLB BIN chunk"))
          | SOME uri =>
              let
                val raw =
                  if isDataUri uri then
                    #1 (decodeDataUri (uri, #maxBufferBytes limits))
                  else
                    case #resolver opts uri of
                      SOME bs => bs
                    | NONE =>
                        failExt ("GLTF_MISSING_BUFFER",
                          pfx ^ " external buffer '" ^ uri ^ "' not found")
              in
                if Word8Vector.length raw < byteLen then
                  failFmt ("GLTF_BUFFER_SHORT",
                    pfx ^ " decoded length (" ^ Int.toString (Word8Vector.length raw)
                    ^ ") is smaller than declared byteLength (" ^ Int.toString byteLen ^ ")")
                else
                  (totalBytes := IntInf.+ (!totalBytes, IntInf.fromInt byteLen);
                   MeshIoLimits.checkBufferBytes (limits, !totalBytes);
                   SOME (sliceBytes (raw, 0, byteLen)))
              end
        end)
    end

  fun parseMeshoptMode (s : string) : MeshOptCodec.mode =
    case s of
      "ATTRIBUTES" => MeshOptCodec.ModeAttributes
    | "TRIANGLES" => MeshOptCodec.ModeTriangles
    | "INDICES" => MeshOptCodec.ModeIndices
    | _ => failFmt ("GLTF_MESHOPT_MODE", "unknown EXT_meshopt_compression mode '" ^ s ^ "'")

  fun parseMeshoptFilter (s : string) : MeshOptCodec.filter =
    case s of
      "NONE" => MeshOptCodec.FilterNone
    | "OCTAHEDRAL" => MeshOptCodec.FilterOctahedral
    | "QUATERNION" => MeshOptCodec.FilterQuaternion
    | "EXPONENTIAL" => MeshOptCodec.FilterExponential
    | _ => failFmt ("GLTF_MESHOPT_FILTER", "unknown EXT_meshopt_compression filter '" ^ s ^ "'")

  fun loadBufferViews (opts : read_options, root : Json.value, bufs : Word8Vector.vector option vector)
      : decoded_bv vector =
    let
      val limits = #limits opts
      val coreLim = MeshIoLimits.core limits
      val bvJsons = optObjArray ("gltf", "bufferViews", root)
      val nBufs = Vector.length bufs
      val nBvs = Vector.length bvJsons
      val maxBvs = Int.max (#maxBuffers coreLim * 64, #maxSceneNodes coreLim)
      val () =
        if nBvs > maxBvs then
          failLim ("GLTF_MAX_BUFFERVIEWS",
            "bufferView count (" ^ Int.toString nBvs ^ ") exceeds limit (" ^ Int.toString maxBvs ^ ")")
        else ()
      val totalDecompRef = ref (IntInf.fromInt 0)
      fun accountDecomp (bytesInf : IntInf.int) =
        let
          val () = MeshIoLimits.checkDecompressedBytes (limits, bytesInf)
          val nextTot = IntInf.+ (!totalDecompRef, bytesInf)
        in
          if IntInf.> (nextTot, #maxDecompressedBytes limits) then
            failLim ("GLTF_DECOMP_TOTAL",
              "cumulative decompressed bufferView bytes exceed maxDecompressedBytes")
          else totalDecompRef := nextTot
        end
    in
      Vector.tabulate (nBvs, fn i =>
        let
          val pfx = "bufferViews[" ^ Int.toString i ^ "]"
          val bv = Vector.sub (bvJsons, i)
          val _ = asObject (pfx, bv)
          val strideOpt = optInt (pfx, "byteStride", bv)
          val () =
            case strideOpt of
              NONE => ()
            | SOME st =>
                if st < 4 orelse st > 252 orelse st mod 4 <> 0 then
                  failFmt ("GLTF_BV_STRIDE", pfx ^ ".byteStride must be a multiple of 4 in [4, 252]")
                else ()
          val meshoptExtOpt =
            if not (#decodeCompressed opts) then NONE
            else
              case optField ("extensions", bv) of
                SOME exts => optField ("EXT_meshopt_compression", exts)
              | NONE => NONE
        in
          case meshoptExtOpt of
            SOME mo =>
              let
                val mpfx = pfx ^ ".extensions.EXT_meshopt_compression"
                val srcBufIdx = asInt (mpfx ^ ".buffer", reqField (mpfx, "buffer", mo))
                val srcOff = Option.getOpt (optInt (mpfx, "byteOffset", mo), 0)
                val srcLen = asInt (mpfx ^ ".byteLength", reqField (mpfx, "byteLength", mo))
                val mStride = asInt (mpfx ^ ".byteStride", reqField (mpfx, "byteStride", mo))
                val mCount = asInt (mpfx ^ ".count", reqField (mpfx, "count", mo))
                val mMode = parseMeshoptMode (asString (mpfx ^ ".mode", reqField (mpfx, "mode", mo)))
                val mFilter =
                  case optString (mpfx, "filter", mo) of
                    NONE => MeshOptCodec.FilterNone
                  | SOME f => parseMeshoptFilter f
                val () =
                  if srcBufIdx < 0 orelse srcBufIdx >= nBufs then
                    failIdx ("GLTF_MESHOPT_BUF_OOB", mpfx ^ ".buffer index out of bounds")
                  else ()
                val srcBuf =
                  case Vector.sub (bufs, srcBufIdx) of
                    SOME b => b
                  | NONE => failFmt ("GLTF_MESHOPT_FALLBACK_SRC", mpfx ^ " points to empty fallback buffer")
                val srcBufLen = Word8Vector.length srcBuf
                val () =
                  if srcOff < 0 orelse srcLen < 0
                     orelse IntInf.> (IntInf.+ (IntInf.fromInt srcOff, IntInf.fromInt srcLen), IntInf.fromInt srcBufLen)
                  then
                    failFmt ("GLTF_MESHOPT_BOUNDS", mpfx ^ " range out of buffer bounds")
                  else ()
                val () =
                  if mCount < 0 orelse mStride <= 0 then
                    failFmt ("GLTF_MESHOPT_PARAMS", mpfx ^ " invalid count or byteStride")
                  else ()
                val outBytesInf = IntInf.* (IntInf.fromInt mCount, IntInf.fromInt mStride)
                val () = accountDecomp outBytesInf
                val compressedSlice = sliceBytes (srcBuf, srcOff, srcLen)
                val decompressed = MeshOptCodec.decodeBuffer {
                  limits = limits,
                  count = mCount,
                  byteStride = mStride,
                  mode = mMode,
                  filter = mFilter
                } compressedSlice
              in
                {
                  bytes = decompressed,
                  byteStride =
                    if mMode = MeshOptCodec.ModeAttributes then SOME (Option.getOpt (strideOpt, mStride))
                    else strideOpt
                }
              end
          | NONE =>
              let
                val bufIdx = asInt (pfx ^ ".buffer", reqField (pfx, "buffer", bv))
                val byteOff = Option.getOpt (optInt (pfx, "byteOffset", bv), 0)
                val byteLen = asInt (pfx ^ ".byteLength", reqField (pfx, "byteLength", bv))
                val () =
                  if bufIdx < 0 orelse bufIdx >= nBufs then
                    failIdx ("GLTF_BV_BUF_OOB", pfx ^ ".buffer index out of bounds")
                  else ()
              in
                case Vector.sub (bufs, bufIdx) of
                  NONE =>
                    (* Fallback placeholder bufferView when EXT_meshopt_compression is present on bufferView *)
                    let
                      val () =
                        if byteOff < 0 orelse byteLen < 0 then
                          failFmt ("GLTF_BV_BOUNDS", pfx ^ " negative offset or length")
                        else ()
                      val () = MeshIoLimits.checkBufferBytes (limits, IntInf.fromInt byteLen)
                      val () = accountDecomp (IntInf.fromInt byteLen)
                    in
                      {bytes = Word8Vector.tabulate (byteLen, fn _ => 0w0), byteStride = strideOpt}
                    end
                | SOME buf =>
                    let
                      val bufLen = Word8Vector.length buf
                    in
                      if byteOff < 0 orelse byteLen < 0
                         orelse IntInf.> (IntInf.+ (IntInf.fromInt byteOff, IntInf.fromInt byteLen), IntInf.fromInt bufLen)
                      then
                        failFmt ("GLTF_BV_BOUNDS", pfx ^ " byteOffset + byteLength exceeds buffer length")
                      else
                        {bytes = sliceBytes (buf, byteOff, byteLen), byteStride = strideOpt}
                    end
              end
        end)
    end

  (* ---- Accessor decoding ---- *)

  datatype comp_type =
      CompI8
    | CompU8
    | CompI16
    | CompU16
    | CompU32
    | CompF32

  fun parseCompType (whereStr : string, ct : int) : comp_type =
    case ct of
      5120 => CompI8
    | 5121 => CompU8
    | 5122 => CompI16
    | 5123 => CompU16
    | 5125 => CompU32
    | 5126 => CompF32
    | _ => failFmt ("GLTF_COMP_TYPE", whereStr ^ " unknown componentType " ^ Int.toString ct)

  fun compByteSize (ct : comp_type) : int =
    case ct of
      CompI8 => 1
    | CompU8 => 1
    | CompI16 => 2
    | CompU16 => 2
    | CompU32 => 4
    | CompF32 => 4

  fun typeComponents (whereStr : string, s : string) : int =
    case s of
      "SCALAR" => 1
    | "VEC2" => 2
    | "VEC3" => 3
    | "VEC4" => 4
    | "MAT2" => 4
    | "MAT3" => 9
    | "MAT4" => 16
    | _ => failFmt ("GLTF_ACC_TYPE", whereStr ^ " unknown accessor type '" ^ s ^ "'")

  (* glTF 2.0 spec section 3.6.2.4: matrices of 1-byte or 2-byte components pad each column to 4 bytes *)
  fun matrixStrideInfo (tyStr : string, ct : comp_type) : int * int * int =
    let
      val csz = compByteSize ct
    in
      case tyStr of
        "MAT2" =>
          if csz = 1 then (2, 2, 4) else (2, 2, 2 * csz)
      | "MAT3" =>
          if csz = 1 orelse csz = 2 then (3, 3, 4) else (3, 3, 3 * csz)
      | "MAT4" => (4, 4, 4 * csz)
      | _ => (typeComponents ("accessor", tyStr), 1, typeComponents ("accessor", tyStr) * csz)
    end

  fun readCompAsInt (bytes : Word8Vector.vector, off : int, ct : comp_type) : int =
    case ct of
      CompI8 => Binary.getI8 (bytes, off)
    | CompU8 => Binary.getU8 (bytes, off)
    | CompI16 => Binary.getI16LE (bytes, off)
    | CompU16 => Binary.getU16LE (bytes, off)
    | CompU32 =>
        (case Binary.u32ToInt (Binary.getU32LE (bytes, off)) of
           SOME i => i
         | NONE => failLim ("GLTF_U32_OVERFLOW", "uint32 value overflows SML int"))
    | CompF32 =>
        failAttr ("GLTF_INT_ACC_FLOAT", "expected integer accessor, found FLOAT (5126)")

  datatype acc_data =
      AccReals of RealVector.vector
    | AccInts of int vector

  type parsed_accessor = {
    count : int,
    numComps : int,
    compType : comp_type,
    normalized : bool,
    typeName : string,
    json : Json.value
  }

  fun parseAccessorsMeta (root : Json.value) : parsed_accessor vector =
    let
      val accJsons = optObjArray ("gltf", "accessors", root)
    in
      Vector.tabulate (Vector.length accJsons, fn i =>
        let
          val pfx = "accessors[" ^ Int.toString i ^ "]"
          val aj = Vector.sub (accJsons, i)
          val _ = asObject (pfx, aj)
          val ct = parseCompType (pfx, asInt (pfx ^ ".componentType", reqField (pfx, "componentType", aj)))
          val count = asInt (pfx ^ ".count", reqField (pfx, "count", aj))
          val () =
            if count < 0 then failFmt ("GLTF_ACC_NEG_COUNT", pfx ^ ".count must be non-negative")
            else ()
          val tyName = asString (pfx ^ ".type", reqField (pfx, "type", aj))
          val numComps = typeComponents (pfx, tyName)
          val norm = optBool (pfx, "normalized", aj, false)
        in
          {
            count = count,
            numComps = numComps,
            compType = ct,
            normalized = norm,
            typeName = tyName,
            json = aj
          }
        end)
    end

  fun checkAccessorElementBounds (limits : MeshIoLimits.limits, count : int, numComps : int, csz : int) : unit =
    let
      val rawBytesInf = IntInf.* (IntInf.fromInt count, IntInf.fromInt (numComps * csz))
      val () = MeshIoLimits.checkBufferBytes (limits, rawBytesInf)
      val decodedBytesInf = IntInf.* (IntInf.fromInt count, IntInf.fromInt (numComps * 8))
      val capInf = IntInf.max (#maxBufferBytes limits, #maxDecompressedBytes limits)
    in
      if IntInf.> (decodedBytesInf, capInf) then
        failLim ("LIMIT_BUFFER_BYTES",
          "decoded accessor size (" ^ IntInf.toString decodedBytesInf ^ " bytes) exceeds limit ("
          ^ IntInf.toString capInf ^ " bytes)")
      else ()
    end

  fun decodeAccessorRaw (opts : read_options,
                         bvs : decoded_bv vector,
                         accs : parsed_accessor vector,
                         accIdx : int,
                         asInts : bool) : acc_data * int * int =
    if accIdx < 0 orelse accIdx >= Vector.length accs then
      failIdx ("GLTF_ACCESSOR_OOB", "accessor index " ^ Int.toString accIdx ^ " out of bounds")
    else
      let
        val limits = #limits opts
        val meta = Vector.sub (accs, accIdx)
        val pfx = "accessors[" ^ Int.toString accIdx ^ "]"
        val aj = #json meta
        val count = #count meta
        val numComps = #numComps meta
        val ct = #compType meta
        val csz = compByteSize ct
        val norm = #normalized meta
        val tyName = #typeName meta
        val (rows, cols, colStride) = matrixStrideInfo (tyName, ct)
        val isMatrix = (tyName = "MAT2" orelse tyName = "MAT3" orelse tyName = "MAT4")
        val elemBytes = if isMatrix then cols * colStride else numComps * csz
        val () =
          if #strictSpec opts andalso norm andalso (ct = CompF32 orelse ct = CompU32) then
            failAttr ("GLTF_ACC_NORM_TYPE", pfx ^ " normalized=true is invalid for FLOAT or UNSIGNED_INT")
          else ()
        val () =
          if asInts andalso ct = CompF32 then
            failAttr ("GLTF_INT_ACC_FLOAT", "expected integer accessor, found FLOAT (5126)")
          else ()
        val nBvs = Vector.length bvs

        (* Validate bufferView bounds BEFORE allocating output arrays *)
        val densePlanOpt =
          case optInt (pfx, "bufferView", aj) of
            NONE => NONE
          | SOME bvIdx =>
              if bvIdx < 0 orelse bvIdx >= nBvs then
                failIdx ("GLTF_ACC_BV_OOB", pfx ^ ".bufferView index out of bounds")
              else
                let
                  val bv = Vector.sub (bvs, bvIdx)
                  val bvBytes = #bytes bv
                  val bvLen = Word8Vector.length bvBytes
                  val byteOff = Option.getOpt (optInt (pfx, "byteOffset", aj), 0)
                  val stride = Option.getOpt (#byteStride bv, elemBytes)
                  val () =
                    if byteOff < 0 then
                      failFmt ("GLTF_ACC_NEG_OFF", pfx ^ ".byteOffset must be non-negative")
                    else if #strictSpec opts andalso byteOff mod csz <> 0 then
                      failFmt ("GLTF_ACC_ALIGN", pfx ^ ".byteOffset is not aligned to component size")
                    else if stride < elemBytes then
                      failFmt ("GLTF_ACC_STRIDE", pfx ^ " bufferView byteStride smaller than element size")
                    else if count > 0 then
                      let
                        val lastEnd =
                          IntInf.+ (IntInf.fromInt byteOff,
                            IntInf.+ (IntInf.* (IntInf.fromInt (count - 1), IntInf.fromInt stride),
                                      IntInf.fromInt elemBytes))
                      in
                        if IntInf.> (lastEnd, IntInf.fromInt bvLen) then
                          failFmt ("GLTF_ACC_BOUNDS",
                            pfx ^ " exceeds bufferView[" ^ Int.toString bvIdx ^ "] length")
                        else ()
                      end
                    else ()
                in
                  SOME (bvBytes, byteOff, stride)
                end

        (* Validate sparse metadata & bufferView bounds BEFORE allocating output arrays *)
        val sparsePlanOpt =
          case optField ("sparse", aj) of
            NONE => NONE
          | SOME sp =>
              let
                val spPfx = pfx ^ ".sparse"
                val _ = asObject (spPfx, sp)
                val spCount = asInt (spPfx ^ ".count", reqField (spPfx, "count", sp))
                val () =
                  if spCount < 0 orelse spCount > count then
                    failFmt ("GLTF_SPARSE_COUNT", spPfx ^ ".count out of range [0, accessor.count]")
                  else ()
                val idxObj = reqField (spPfx, "indices", sp)
                val valObj = reqField (spPfx, "values", sp)
                val _ = asObject (spPfx ^ ".indices", idxObj)
                val _ = asObject (spPfx ^ ".values", valObj)
                val idxBvIdx = asInt (spPfx ^ ".indices.bufferView", reqField (spPfx ^ ".indices", "bufferView", idxObj))
                val idxOff = Option.getOpt (optInt (spPfx ^ ".indices", "byteOffset", idxObj), 0)
                val idxCtInt = asInt (spPfx ^ ".indices.componentType", reqField (spPfx ^ ".indices", "componentType", idxObj))
                val idxCt = parseCompType (spPfx ^ ".indices", idxCtInt)
                val () =
                  case idxCt of
                    CompU8 => ()
                  | CompU16 => ()
                  | CompU32 => ()
                  | _ => failFmt ("GLTF_SPARSE_IDX_CT", spPfx ^ ".indices.componentType must be UNSIGNED_BYTE/SHORT/INT")
                val idxCsz = compByteSize idxCt
                val valBvIdx = asInt (spPfx ^ ".values.bufferView", reqField (spPfx ^ ".values", "bufferView", valObj))
                val valOff = Option.getOpt (optInt (spPfx ^ ".values", "byteOffset", valObj), 0)
                val () =
                  if idxBvIdx < 0 orelse idxBvIdx >= nBvs then
                    failIdx ("GLTF_SPARSE_IDX_BV", spPfx ^ ".indices.bufferView out of bounds")
                  else if valBvIdx < 0 orelse valBvIdx >= nBvs then
                    failIdx ("GLTF_SPARSE_VAL_BV", spPfx ^ ".values.bufferView out of bounds")
                  else ()
                val idxBv = Vector.sub (bvs, idxBvIdx)
                val valBv = Vector.sub (bvs, valBvIdx)
                val () =
                  if #strictSpec opts andalso (Option.isSome (#byteStride idxBv) orelse Option.isSome (#byteStride valBv)) then
                    failFmt ("GLTF_SPARSE_STRIDE", spPfx ^ " bufferViews must not define byteStride")
                  else ()
                val idxBytes = #bytes idxBv
                val valBytes = #bytes valBv
                val idxEnd = IntInf.+ (IntInf.fromInt idxOff, IntInf.* (IntInf.fromInt spCount, IntInf.fromInt idxCsz))
                val valEnd = IntInf.+ (IntInf.fromInt valOff, IntInf.* (IntInf.fromInt spCount, IntInf.fromInt elemBytes))
                val () =
                  if idxOff < 0 orelse IntInf.> (idxEnd, IntInf.fromInt (Word8Vector.length idxBytes)) then
                    failFmt ("GLTF_SPARSE_IDX_BOUNDS", spPfx ^ ".indices exceeds bufferView bounds")
                  else if valOff < 0 orelse IntInf.> (valEnd, IntInf.fromInt (Word8Vector.length valBytes)) then
                    failFmt ("GLTF_SPARSE_VAL_BOUNDS", spPfx ^ ".values exceeds bufferView bounds")
                  else ()
              in
                SOME (spPfx, spCount, idxBytes, idxOff, idxCt, idxCsz, valBytes, valOff)
              end

        val () = checkAccessorElementBounds (limits, count, numComps, csz)
        val totalElemsInf = IntInf.* (IntInf.fromInt count, IntInf.fromInt numComps)
        val maxArrInf = IntInf.fromInt Array.maxLen
        val () =
          if IntInf.> (totalElemsInf, maxArrInf) then
            failLim ("GLTF_ACC_ARRAY_MAX", pfx ^ " element count exceeds Array.maxLen")
          else ()
        val totalElems = IntInf.toInt totalElemsInf

        (* Hoisted component readers *)
        fun makeRealReader (bytes : Word8Vector.vector) : int -> real =
          case (ct, norm) of
            (CompF32, _) =>
              (fn off =>
                let val x = BinaryFloat.getF32LE (bytes, off)
                in if Real.isFinite x then x else failFmt ("GLTF_NONFINITE_FLOAT", "non-finite float32 in accessor buffer") end)
          | (CompI8, true) => (fn off => Real.max (Real.fromInt (Binary.getI8 (bytes, off)) / 127.0, ~1.0))
          | (CompI8, false) => (fn off => Real.fromInt (Binary.getI8 (bytes, off)))
          | (CompU8, true) => (fn off => Real.fromInt (Binary.getU8 (bytes, off)) / 255.0)
          | (CompU8, false) => (fn off => Real.fromInt (Binary.getU8 (bytes, off)))
          | (CompI16, true) => (fn off => Real.max (Real.fromInt (Binary.getI16LE (bytes, off)) / 32767.0, ~1.0))
          | (CompI16, false) => (fn off => Real.fromInt (Binary.getI16LE (bytes, off)))
          | (CompU16, true) => (fn off => Real.fromInt (Binary.getU16LE (bytes, off)) / 65535.0)
          | (CompU16, false) => (fn off => Real.fromInt (Binary.getU16LE (bytes, off)))
          | (CompU32, true) => (fn off => Binary.word32ToReal (Binary.getU32LE (bytes, off)) / 4294967295.0)
          | (CompU32, false) => (fn off => Binary.word32ToReal (Binary.getU32LE (bytes, off)))

        fun makeIntReader (bytes : Word8Vector.vector) : int -> int =
          case ct of
            CompI8 => (fn off => Binary.getI8 (bytes, off))
          | CompU8 => (fn off => Binary.getU8 (bytes, off))
          | CompI16 => (fn off => Binary.getI16LE (bytes, off))
          | CompU16 => (fn off => Binary.getU16LE (bytes, off))
          | CompU32 =>
              (fn off =>
                case Binary.u32ToInt (Binary.getU32LE (bytes, off)) of
                  SOME i => i
                | NONE => failLim ("GLTF_U32_OVERFLOW", "uint32 value overflows SML int"))
          | CompF32 =>
              (fn _ => failAttr ("GLTF_INT_ACC_FLOAT", "expected integer accessor, found FLOAT (5126)"))

        fun fillReals (ra : RealArray.array) =
          (case densePlanOpt of
             NONE => ()
           | SOME (bvBytes, byteOff, stride) =>
               let
                 val rd = makeRealReader bvBytes
               in
                 if not isMatrix andalso ct = CompF32 andalso stride = numComps * 4 then
                   (* Tight float32 fast path *)
                   let
                     fun lp (k, srcOff) =
                       if k >= totalElems then ()
                       else
                         let val x = BinaryFloat.getF32LE (bvBytes, srcOff)
                         in
                           if Real.isFinite x then
                             (RealArray.update (ra, k, x); lp (k + 1, srcOff + 4))
                           else
                             failFmt ("GLTF_NONFINITE_FLOAT", "non-finite float32 in accessor buffer")
                         end
                   in
                     lp (0, byteOff)
                   end
                 else if not isMatrix then
                   let
                     fun elemLoop (i, baseOff, dstBase) =
                       if i >= count then ()
                       else
                         let
                           fun cLoop (c, srcOff) =
                             if c >= numComps then ()
                             else (RealArray.update (ra, dstBase + c, rd srcOff); cLoop (c + 1, srcOff + csz))
                         in
                           cLoop (0, baseOff);
                           elemLoop (i + 1, baseOff + stride, dstBase + numComps)
                         end
                   in
                     elemLoop (0, byteOff, 0)
                   end
                 else
                   let
                     fun elemLoop (i, baseOff, dstBase) =
                       if i >= count then ()
                       else
                         let
                           fun colLoop col =
                             if col >= cols then ()
                             else
                               let
                                 val colBase = baseOff + col * colStride
                                 val dstCol = dstBase + col * rows
                                 fun rowLoop row =
                                   if row >= rows then ()
                                   else (RealArray.update (ra, dstCol + row, rd (colBase + row * csz));
                                         rowLoop (row + 1))
                               in
                                 rowLoop 0; colLoop (col + 1)
                               end
                         in
                           colLoop 0;
                           elemLoop (i + 1, baseOff + stride, dstBase + numComps)
                         end
                   in
                     elemLoop (0, byteOff, 0)
                   end
               end;
           case sparsePlanOpt of
             NONE => ()
           | SOME (spPfx, spCount, idxBytes, idxOff, idxCt, idxCsz, valBytes, valOff) =>
               let
                 val rd = makeRealReader valBytes
                 fun patchLoop (k, prevIdx) =
                   if k >= spCount then ()
                   else
                     let
                       val idx = readCompAsInt (idxBytes, idxOff + k * idxCsz, idxCt)
                       val () =
                         if idx < 0 orelse idx >= count then
                           failIdx ("GLTF_SPARSE_INDEX_OOB", spPfx ^ " index " ^ Int.toString idx ^ " out of bounds")
                         else if #strictSpec opts andalso idx <= prevIdx then
                           failFmt ("GLTF_SPARSE_ORDER", spPfx ^ " indices are not strictly increasing")
                         else ()
                       val dstBase = idx * numComps
                       val srcBase = valOff + k * elemBytes
                     in
                       if not isMatrix then
                         let
                           fun cLoop c =
                             if c >= numComps then ()
                             else (RealArray.update (ra, dstBase + c, rd (srcBase + c * csz)); cLoop (c + 1))
                         in cLoop 0 end
                       else
                         let
                           fun colLoop col =
                             if col >= cols then ()
                             else
                               let
                                 fun rowLoop row =
                                   if row >= rows then ()
                                   else (RealArray.update (ra, dstBase + col * rows + row,
                                           rd (srcBase + col * colStride + row * csz));
                                         rowLoop (row + 1))
                               in rowLoop 0; colLoop (col + 1) end
                         in colLoop 0 end;
                       patchLoop (k + 1, idx)
                     end
               in
                 patchLoop (0, ~1)
               end)

        fun fillInts (ia : int array) =
          (case densePlanOpt of
             NONE => ()
           | SOME (bvBytes, byteOff, stride) =>
               let
                 val rd = makeIntReader bvBytes
               in
                 if not isMatrix andalso numComps = 1 andalso stride = csz then
                   let
                     fun lp (i, srcOff) =
                       if i >= count then ()
                       else (Array.update (ia, i, rd srcOff); lp (i + 1, srcOff + csz))
                   in
                     lp (0, byteOff)
                   end
                 else if not isMatrix then
                   let
                     fun elemLoop (i, baseOff, dstBase) =
                       if i >= count then ()
                       else
                         let
                           fun cLoop (c, srcOff) =
                             if c >= numComps then ()
                             else (Array.update (ia, dstBase + c, rd srcOff); cLoop (c + 1, srcOff + csz))
                         in
                           cLoop (0, baseOff);
                           elemLoop (i + 1, baseOff + stride, dstBase + numComps)
                         end
                   in
                     elemLoop (0, byteOff, 0)
                   end
                 else
                   let
                     fun elemLoop (i, baseOff, dstBase) =
                       if i >= count then ()
                       else
                         let
                           fun colLoop col =
                             if col >= cols then ()
                             else
                               let
                                 val colBase = baseOff + col * colStride
                                 val dstCol = dstBase + col * rows
                                 fun rowLoop row =
                                   if row >= rows then ()
                                   else (Array.update (ia, dstCol + row, rd (colBase + row * csz));
                                         rowLoop (row + 1))
                               in rowLoop 0; colLoop (col + 1) end
                         in
                           colLoop 0;
                           elemLoop (i + 1, baseOff + stride, dstBase + numComps)
                         end
                   in
                     elemLoop (0, byteOff, 0)
                   end
               end;
           case sparsePlanOpt of
             NONE => ()
           | SOME (spPfx, spCount, idxBytes, idxOff, idxCt, idxCsz, valBytes, valOff) =>
               let
                 val rd = makeIntReader valBytes
                 fun patchLoop (k, prevIdx) =
                   if k >= spCount then ()
                   else
                     let
                       val idx = readCompAsInt (idxBytes, idxOff + k * idxCsz, idxCt)
                       val () =
                         if idx < 0 orelse idx >= count then
                           failIdx ("GLTF_SPARSE_INDEX_OOB", spPfx ^ " index " ^ Int.toString idx ^ " out of bounds")
                         else if #strictSpec opts andalso idx <= prevIdx then
                           failFmt ("GLTF_SPARSE_ORDER", spPfx ^ " indices are not strictly increasing")
                         else ()
                       val dstBase = idx * numComps
                       val srcBase = valOff + k * elemBytes
                     in
                       if not isMatrix then
                         let
                           fun cLoop c =
                             if c >= numComps then ()
                             else (Array.update (ia, dstBase + c, rd (srcBase + c * csz)); cLoop (c + 1))
                         in cLoop 0 end
                       else
                         let
                           fun colLoop col =
                             if col >= cols then ()
                             else
                               let
                                 fun rowLoop row =
                                   if row >= rows then ()
                                   else (Array.update (ia, dstBase + col * rows + row,
                                           rd (srcBase + col * colStride + row * csz));
                                         rowLoop (row + 1))
                               in rowLoop 0; colLoop (col + 1) end
                         in colLoop 0 end;
                       patchLoop (k + 1, idx)
                     end
               in
                 patchLoop (0, ~1)
               end)
      in
        if asInts then
          let
            val ia = Array.array (totalElems, 0)
            val () = fillInts ia
          in
            (AccInts (Array.vector ia), count, numComps)
          end
        else
          let
            val ra = RealArray.array (totalElems, 0.0)
            val () = fillReals ra
          in
            (AccReals (RealArray.vector ra), count, numComps)
          end
      end

  fun readAccessorReals (opts, bvs, accs, accIdx) : RealVector.vector * int * int =
    case decodeAccessorRaw (opts, bvs, accs, accIdx, false) of
      (AccReals rv, cnt, comps) => (rv, cnt, comps)
    | _ => failFmt ("GLTF_INTERNAL", "expected real accessor")

  fun readAccessorInts (opts, bvs, accs, accIdx) : int vector * int * int =
    case decodeAccessorRaw (opts, bvs, accs, accIdx, true) of
      (AccInts iv, cnt, comps) => (iv, cnt, comps)
    | _ => failFmt ("GLTF_INTERNAL", "expected integer accessor")

  (* ---- Images, Samplers, Textures ---- *)

  fun sniffImageKind (bytes : Word8Vector.vector, mimeOpt : string option) : string option =
    let
      val n = Word8Vector.length bytes
      val isPngMagic =
        n >= 8
        andalso Word8Vector.sub (bytes, 0) = 0wx89
        andalso Word8Vector.sub (bytes, 1) = 0wx50
        andalso Word8Vector.sub (bytes, 2) = 0wx4E
        andalso Word8Vector.sub (bytes, 3) = 0wx47
      val isJpgMagic =
        n >= 2
        andalso Word8Vector.sub (bytes, 0) = 0wxFF
        andalso Word8Vector.sub (bytes, 1) = 0wxD8
    in
      if isPngMagic then SOME "image/png"
      else if isJpgMagic then SOME "image/jpeg"
      else
        case Option.map asciiLower mimeOpt of
          SOME "image/png" => SOME "image/png"
        | SOME "image/jpeg" => SOME "image/jpeg"
        | SOME "image/jpg" => SOME "image/jpeg"
        | _ => NONE
    end

  fun mapPngError {code : Png.error_code, message : string, offset : int option} : 'a =
    let val _ = offset
    in
      case code of
        Png.LimitExceeded => failLim ("GLTF_PNG_LIMIT", message)
      | _ => failFmt ("GLTF_PNG_DECODE", message)
    end

  fun mapJpegError {code : Jpeg.error_code, message : string, offset : int option} : 'a =
    let val _ = offset
    in
      case code of
        Jpeg.LimitExceeded => failLim ("GLTF_JPEG_LIMIT", message)
      | _ => failFmt ("GLTF_JPEG_DECODE", message)
    end

  fun decodeImageBytes (maxTexBytes : IntInf.int, bytes : Word8Vector.vector, mimeOpt : string option)
      : Image.t option * string option =
    let
      val () =
        if IntInf.<= (maxTexBytes, IntInf.fromInt 0) orelse IntInf.> (IntInf.fromInt (Word8Vector.length bytes), maxTexBytes) then
          failLim ("GLTF_TEX_BYTES", "encoded texture size exceeds maxTextureBytes")
        else ()
      val maxIntInf = IntInf.fromInt (valOf Int.maxInt)
      val maxPixelsInf = IntInf.max (IntInf.fromInt 1, IntInf.div (maxTexBytes, IntInf.fromInt 4))
      val maxPixels = IntInf.toInt (IntInf.min (maxIntInf, maxPixelsInf))
      val maxMeta = IntInf.toInt (IntInf.min (IntInf.fromInt 16777216, maxTexBytes))
      val kindOpt = sniffImageKind (bytes, mimeOpt)
    in
      case kindOpt of
        SOME "image/png" =>
          let
            val hdr = Png.inspectHeader bytes handle Png.PngError e => mapPngError e
            val rawBytes = IntInf.* (IntInf.fromInt (#width hdr), IntInf.* (IntInf.fromInt (#height hdr), IntInf.fromInt 4))
            val () =
              if IntInf.> (rawBytes, maxTexBytes) then
                failLim ("GLTF_TEX_BOMB",
                  "PNG decoded raster (" ^ Int.toString (#width hdr) ^ "x" ^ Int.toString (#height hdr)
                  ^ ") exceeds maxTextureBytes")
              else ()
            val pLim : Png.limits = {
              maxWidth = 32768,
              maxHeight = 32768,
              maxPixels = maxPixels,
              maxMetadataBytes = maxMeta,
              maxFrames = 1
            }
            val img = Png.decodeWithLimits pLim bytes handle Png.PngError e => mapPngError e
          in
            (SOME img, SOME "image/png")
          end
      | SOME "image/jpeg" =>
          let
            val hdr = Jpeg.inspectHeader bytes handle Jpeg.JpegError e => mapJpegError e
            val rawBytes = IntInf.* (IntInf.fromInt (#width hdr), IntInf.* (IntInf.fromInt (#height hdr), IntInf.fromInt 4))
            val () =
              if IntInf.> (rawBytes, maxTexBytes) then
                failLim ("GLTF_TEX_BOMB",
                  "JPEG decoded raster (" ^ Int.toString (#width hdr) ^ "x" ^ Int.toString (#height hdr)
                  ^ ") exceeds maxTextureBytes")
              else ()
            val jLim : Jpeg.limits = {
              maxWidth = 32768,
              maxHeight = 32768,
              maxPixels = maxPixels,
              maxMetadataBytes = maxMeta,
              maxScans = 64
            }
            val img = Jpeg.decodeWithLimits jLim bytes handle Jpeg.JpegError e => mapJpegError e
          in
            (SOME img, SOME "image/jpeg")
          end
      | _ => (NONE, mimeOpt)
    end

  fun loadImages (opts : read_options, root : Json.value, bvs : decoded_bv vector)
      : MeshScene.image_slot vector * Image.t option vector =
    let
      val limits = #limits opts
      val imgJsons = optObjArray ("gltf", "images", root)
      val nImgs = Vector.length imgJsons
      val nBvs = Vector.length bvs
      val () =
        if nImgs > #maxBuffers (MeshIoLimits.core limits) then
          failLim ("GLTF_MAX_IMAGES", "image count exceeds maxBuffers")
        else ()
      val totalDecodedBytes = ref (IntInf.fromInt 0)
      val pairs = Vector.tabulate (nImgs, fn i =>
        let
          val pfx = "images[" ^ Int.toString i ^ "]"
          val ij = Vector.sub (imgJsons, i)
          val _ = asObject (pfx, ij)
          val name = optString (pfx, "name", ij)
          val uriOpt = optString (pfx, "uri", ij)
          val mimeDecl = optString (pfx, "mimeType", ij)
          val bvOpt = optInt (pfx, "bufferView", ij)
          val (bytesOpt, mimeFromSource) =
            case (uriOpt, bvOpt) of
              (SOME uri, _) =>
                if isDataUri uri then
                  let val (bs, m) = decodeDataUri (uri, #maxTextureBytes limits)
                  in (SOME bs, m) end
                else if #decodeImages opts then
                  (case #resolver opts uri of
                     SOME bs => (SOME bs, NONE)
                   | NONE =>
                       if #strictSpec opts then
                         failExt ("GLTF_MISSING_IMAGE", pfx ^ " external image '" ^ uri ^ "' not found")
                       else (NONE, NONE))
                else (NONE, NONE)
            | (NONE, SOME bvIdx) =>
                if bvIdx < 0 orelse bvIdx >= nBvs then
                  failIdx ("GLTF_IMG_BV_OOB", pfx ^ ".bufferView out of bounds")
                else (SOME (#bytes (Vector.sub (bvs, bvIdx))), NONE)
            | (NONE, NONE) => (NONE, NONE)
          val mimeEff =
            case mimeDecl of
              SOME m => SOME m
            | NONE => mimeFromSource
          val (imgOpt, finalMime) =
            if not (#decodeImages opts) then (NONE, mimeEff)
            else
              case bytesOpt of
                NONE => (NONE, mimeEff)
              | SOME bs =>
                  let
                    val remBudget = IntInf.- (#maxTextureBytes limits, !totalDecodedBytes)
                    val (imOpt, sniffedMime) = decodeImageBytes (remBudget, bs, mimeEff)
                    val () =
                      case imOpt of
                        NONE => ()
                      | SOME im =>
                          let
                            val sz = IntInf.* (IntInf.fromInt (Image.width im),
                                       IntInf.* (IntInf.fromInt (Image.height im), IntInf.fromInt 4))
                            val nextTotal = IntInf.+ (!totalDecodedBytes, sz)
                          in
                            if IntInf.> (nextTotal, #maxTextureBytes limits) then
                              failLim ("GLTF_TOTAL_TEX_LIMIT", "cumulative decoded texture bytes exceed maxTextureBytes")
                            else totalDecodedBytes := nextTotal
                          end
                  in
                    (imOpt, case mimeEff of SOME _ => mimeEff | NONE => sniffedMime)
                  end
          val slot : MeshScene.image_slot = {
            name = name,
            uri = uriOpt,
            mimeType = finalMime
          }
        in
          (slot, imgOpt)
        end)
    in
      (Vector.map #1 pairs, Vector.map #2 pairs)
    end

  fun parseWrapMode (w : int) : MeshScene.wrap_mode =
    case w of
      10497 => MeshScene.WrapRepeat
    | 33071 => MeshScene.WrapClampToEdge
    | 33648 => MeshScene.WrapMirroredRepeat
    | _ => MeshScene.WrapRepeat

  fun parseFilterMode (f : int) : MeshScene.filter_mode option =
    case f of
      9728 => SOME MeshScene.FilterNearest
    | 9729 => SOME MeshScene.FilterLinear
    | 9984 => SOME MeshScene.FilterNearestMipmapNearest
    | 9985 => SOME MeshScene.FilterLinearMipmapNearest
    | 9986 => SOME MeshScene.FilterNearestMipmapLinear
    | 9987 => SOME MeshScene.FilterLinearMipmapLinear
    | _ => NONE

  fun loadSamplers (root : Json.value) : MeshScene.sampler vector =
    let
      val sampJsons = optObjArray ("gltf", "samplers", root)
    in
      Vector.tabulate (Vector.length sampJsons, fn i =>
        let
          val pfx = "samplers[" ^ Int.toString i ^ "]"
          val sj = Vector.sub (sampJsons, i)
          val _ = asObject (pfx, sj)
          val magF = Option.mapPartial parseFilterMode (optInt (pfx, "magFilter", sj))
          val minF = Option.mapPartial parseFilterMode (optInt (pfx, "minFilter", sj))
          val wrapS = parseWrapMode (Option.getOpt (optInt (pfx, "wrapS", sj), 10497))
          val wrapT = parseWrapMode (Option.getOpt (optInt (pfx, "wrapT", sj), 10497))
        in
          {magFilter = magF, minFilter = minF, wrapS = wrapS, wrapT = wrapT}
        end)
    end

  fun loadTextures (root : Json.value, nImages : int, nSamplers : int) : MeshScene.texture_slot vector =
    let
      val texJsons = optObjArray ("gltf", "textures", root)
    in
      Vector.tabulate (Vector.length texJsons, fn i =>
        let
          val pfx = "textures[" ^ Int.toString i ^ "]"
          val tj = Vector.sub (texJsons, i)
          val _ = asObject (pfx, tj)
          val name = optString (pfx, "name", tj)
          val source = Option.getOpt (optInt (pfx, "source", tj), 0)
          val () =
            if nImages = 0 orelse source < 0 orelse source >= nImages then
              failIdx ("GLTF_TEX_SRC_OOB", pfx ^ ".source image index out of bounds")
            else ()
          val samp = optInt (pfx, "sampler", tj)
          val () =
            case samp of
              NONE => ()
            | SOME si =>
                if si < 0 orelse si >= nSamplers then
                  failIdx ("GLTF_TEX_SAMP_OOB", pfx ^ ".sampler index out of bounds")
                else ()
        in
          {name = name, imageIndex = source, samplerIndex = samp}
        end)
    end

  (* ---- Materials & Khronos material extensions ---- *)

  fun parseTextureTransform (whereStr : string, tj : Json.value) : MeshScene.texture_transform option =
    case optField ("extensions", tj) of
      NONE => NONE
    | SOME exts =>
        case optField ("KHR_texture_transform", exts) of
          NONE => NONE
        | SOME xf =>
            let
              val xpfx = whereStr ^ ".KHR_texture_transform"
              val _ = asObject (xpfx, xf)
              val offset =
                case optField ("offset", xf) of
                  NONE => (0.0, 0.0)
                | SOME v => readVec2 (xpfx ^ ".offset", v)
              val rotation = optReal (xpfx, "rotation", xf, 0.0)
              val scale =
                case optField ("scale", xf) of
                  NONE => (1.0, 1.0)
                | SOME v => readVec2 (xpfx ^ ".scale", v)
              val tc = optInt (xpfx, "texCoord", xf)
            in
              SOME {offset = offset, rotationRad = rotation, scale = scale, texCoord = tc}
            end

  fun parseTextureInfo (whereStr : string, k : string, obj : Json.value, nTextures : int, scaleField : string)
      : MeshScene.texture_info option =
    case optField (k, obj) of
      NONE => NONE
    | SOME tj =>
        let
          val pfx = whereStr ^ "." ^ k
          val _ = asObject (pfx, tj)
          val idx = asInt (pfx ^ ".index", reqField (pfx, "index", tj))
          val () =
            if idx < 0 orelse idx >= nTextures then
              failIdx ("GLTF_MAT_TEX_OOB", pfx ^ ".index out of bounds")
            else ()
          val tc = Option.getOpt (optInt (pfx, "texCoord", tj), 0)
          val sc = optReal (pfx, scaleField, tj, 1.0)
          val xfOpt = parseTextureTransform (pfx, tj)
        in
          SOME {textureIndex = idx, texCoord = tc, scale = sc, transform = xfOpt}
        end

  fun loadMaterials (root : Json.value, nTextures : int) : MeshScene.pbr_material vector =
    let
      val matJsons = optObjArray ("gltf", "materials", root)
    in
      Vector.tabulate (Vector.length matJsons, fn i =>
        let
          val pfx = "materials[" ^ Int.toString i ^ "]"
          val mj = Vector.sub (matJsons, i)
          val _ = asObject (pfx, mj)
          val name = optString (pfx, "name", mj)
          val pbrOpt = optField ("pbrMetallicRoughness", mj)
          val (baseCol0, baseTex0, metallic0, rough0, mrTex0) =
            case pbrOpt of
              NONE => ((1.0, 1.0, 1.0, 1.0), NONE, 1.0, 1.0, NONE)
            | SOME pbr =>
                let
                  val pp = pfx ^ ".pbrMetallicRoughness"
                  val _ = asObject (pp, pbr)
                  val bc =
                    case optField ("baseColorFactor", pbr) of
                      NONE => (1.0, 1.0, 1.0, 1.0)
                    | SOME v => readVec4 (pp ^ ".baseColorFactor", v)
                  val bt = parseTextureInfo (pp, "baseColorTexture", pbr, nTextures, "scale")
                  val mf = optReal (pp, "metallicFactor", pbr, 1.0)
                  val rf = optReal (pp, "roughnessFactor", pbr, 1.0)
                  val mrt = parseTextureInfo (pp, "metallicRoughnessTexture", pbr, nTextures, "scale")
                in
                  (bc, bt, mf, rf, mrt)
                end
          val normTex = parseTextureInfo (pfx, "normalTexture", mj, nTextures, "scale")
          val occTex = parseTextureInfo (pfx, "occlusionTexture", mj, nTextures, "strength")
          val emTex = parseTextureInfo (pfx, "emissiveTexture", mj, nTextures, "scale")
          val emFac =
            case optField ("emissiveFactor", mj) of
              NONE => (0.0, 0.0, 0.0)
            | SOME v => readVec3 (pfx ^ ".emissiveFactor", v)
          val alphaMode =
            case optString (pfx, "alphaMode", mj) of
              NONE => MeshScene.AlphaOpaque
            | SOME "OPAQUE" => MeshScene.AlphaOpaque
            | SOME "MASK" => MeshScene.AlphaMask (optReal (pfx, "alphaCutoff", mj, 0.5))
            | SOME "BLEND" => MeshScene.AlphaBlend
            | SOME s => failFmt ("GLTF_ALPHA_MODE", pfx ^ " unknown alphaMode '" ^ s ^ "'")
          val doubleSided = optBool (pfx, "doubleSided", mj, false)

          (* Khronos material extensions *)
          val extsOpt = optField ("extensions", mj)
          fun extField k =
            case extsOpt of
              NONE => NONE
            | SOME e => optField (k, e)

          val unlit = isSome (extField "KHR_materials_unlit")
          val emStrength =
            case extField "KHR_materials_emissive_strength" of
              NONE => 1.0
            | SOME e => optReal (pfx ^ ".emissive_strength", "emissiveStrength", e, 1.0)
          val ior =
            case extField "KHR_materials_ior" of
              NONE => 1.5
            | SOME e => optReal (pfx ^ ".ior", "ior", e, 1.5)
          val (specFac, specCol) =
            case extField "KHR_materials_specular" of
              NONE => (1.0, (1.0, 1.0, 1.0))
            | SOME e =>
                let
                  val sf = optReal (pfx ^ ".specular", "specularFactor", e, 1.0)
                  val sc =
                    case optField ("specularColorFactor", e) of
                      NONE => (1.0, 1.0, 1.0)
                    | SOME v => readVec3 (pfx ^ ".specular.specularColorFactor", v)
                in
                  (sf, sc)
                end
          val transFac =
            case extField "KHR_materials_transmission" of
              NONE => 0.0
            | SOME e => optReal (pfx ^ ".transmission", "transmissionFactor", e, 0.0)
          val (ccFac, ccRough) =
            case extField "KHR_materials_clearcoat" of
              NONE => (0.0, 0.0)
            | SOME e =>
                (optReal (pfx ^ ".clearcoat", "clearcoatFactor", e, 0.0),
                 optReal (pfx ^ ".clearcoat", "clearcoatRoughnessFactor", e, 0.0))
          val (shCol, shRough) =
            case extField "KHR_materials_sheen" of
              NONE => ((0.0, 0.0, 0.0), 0.0)
            | SOME e =>
                let
                  val sc =
                    case optField ("sheenColorFactor", e) of
                      NONE => (0.0, 0.0, 0.0)
                    | SOME v => readVec3 (pfx ^ ".sheen.sheenColorFactor", v)
                  val sr = optReal (pfx ^ ".sheen", "sheenRoughnessFactor", e, 0.0)
                in
                  (sc, sr)
                end
          val (baseCol, baseTex, metallic, rough, specColFinal) =
            case extField "KHR_materials_pbrSpecularGlossiness" of
              NONE => (baseCol0, baseTex0, metallic0, rough0, specCol)
            | SOME sg =>
                let
                  val sgPfx = pfx ^ ".pbrSpecularGlossiness"
                  val diff =
                    case optField ("diffuseFactor", sg) of
                      NONE => (1.0, 1.0, 1.0, 1.0)
                    | SOME v => readVec4 (sgPfx ^ ".diffuseFactor", v)
                  val diffTex = parseTextureInfo (sgPfx, "diffuseTexture", sg, nTextures, "scale")
                  val specRgb =
                    case optField ("specularFactor", sg) of
                      NONE => (1.0, 1.0, 1.0)
                    | SOME v => readVec3 (sgPfx ^ ".specularFactor", v)
                  val gloss = optReal (sgPfx, "glossinessFactor", sg, 1.0)
                  val roughSg = Real.max (0.0, Real.min (1.0, 1.0 - gloss))
                  val baseTexEff = case baseTex0 of SOME _ => baseTex0 | NONE => diffTex
                in
                  (diff, baseTexEff, 0.0, roughSg, specRgb)
                end
        in
          {
            name = name,
            baseColorFactor = baseCol,
            baseColorTexture = baseTex,
            metallicFactor = metallic,
            roughnessFactor = rough,
            metallicRoughnessTexture = mrTex0,
            normalTexture = normTex,
            occlusionTexture = occTex,
            emissiveFactor = emFac,
            emissiveStrength = emStrength,
            emissiveTexture = emTex,
            alphaMode = alphaMode,
            doubleSided = doubleSided,
            unlit = unlit,
            ior = ior,
            specularFactor = specFac,
            specularColorFactor = specColFinal,
            transmissionFactor = transFac,
            clearcoatFactor = ccFac,
            clearcoatRoughnessFactor = ccRough,
            sheenColorFactor = shCol,
            sheenRoughnessFactor = shRough
          }
        end)
    end

  (* ---- Primitive & Mesh decoding ---- *)

  fun convertPrimitiveModeToTriangles (limits : MeshIoLimits.limits, mode : int, rawIdxs : int vector) : int vector =
    let
      val n = Vector.length rawIdxs
      fun idx i = Vector.sub (rawIdxs, i)
    in
      case mode of
        0 => (* POINTS *)
          let
            val () = MeshIoLimits.checkTriangles (limits, n)
          in
            Vector.tabulate (3 * n, fn k => idx (k div 3))
          end
      | 1 => (* LINES *)
          let
            val nSegs = n div 2
            val () = MeshIoLimits.checkTriangles (limits, nSegs)
          in
            Vector.tabulate (3 * nSegs, fn k =>
              let
                val s = k div 3
                val c = k mod 3
              in
                if c = 0 then idx (2 * s) else idx (2 * s + 1)
              end)
          end
      | 2 => (* LINE_LOOP *)
          if n < 2 then Vector.fromList []
          else
            let
              val () = MeshIoLimits.checkTriangles (limits, n)
            in
              Vector.tabulate (3 * n, fn k =>
                let
                  val s = k div 3
                  val c = k mod 3
                in
                  if c = 0 then idx s else idx ((s + 1) mod n)
                end)
            end
      | 3 => (* LINE_STRIP *)
          if n < 2 then Vector.fromList []
          else
            let
              val nSegs = n - 1
              val () = MeshIoLimits.checkTriangles (limits, nSegs)
            in
              Vector.tabulate (3 * nSegs, fn k =>
                let
                  val s = k div 3
                  val c = k mod 3
                in
                  if c = 0 then idx s else idx (s + 1)
                end)
            end
      | 4 => (* TRIANGLES *)
          let
            val nTris = n div 3
            val () = MeshIoLimits.checkTriangles (limits, nTris)
          in
            if n mod 3 = 0 then rawIdxs
            else Vector.tabulate (3 * nTris, idx)
          end
      | 5 => (* TRIANGLE_STRIP *)
          if n < 3 then Vector.fromList []
          else
            let
              val nTris = n - 2
              val () = MeshIoLimits.checkTriangles (limits, nTris)
            in
              Vector.tabulate (3 * nTris, fn k =>
                let
                  val t = k div 3
                  val c = k mod 3
                in
                  if t mod 2 = 0 then idx (t + c)
                  else
                    case c of
                      0 => idx (t + 1)
                    | 1 => idx t
                    | _ => idx (t + 2)
                end)
            end
      | 6 => (* TRIANGLE_FAN *)
          if n < 3 then Vector.fromList []
          else
            let
              val nTris = n - 2
              val () = MeshIoLimits.checkTriangles (limits, nTris)
            in
              Vector.tabulate (3 * nTris, fn k =>
                let
                  val t = k div 3
                  val c = k mod 3
                in
                  case c of
                    0 => idx 0
                  | 1 => idx (t + 1)
                  | _ => idx (t + 2)
                end)
            end
      | _ => failFmt ("GLTF_PRIM_MODE", "unsupported primitive mode " ^ Int.toString mode)
    end

  fun ensureColorRgba (vCount : int, rv : RealVector.vector, comps : int) : RealVector.vector =
    if comps = 4 then rv
    else if comps = 3 then
      RealVector.tabulate (4 * vCount, fn k =>
        let
          val i = k div 4
          val c = k mod 4
        in
          if c < 3 then RealVector.sub (rv, 3 * i + c) else 1.0
        end)
    else failAttr ("GLTF_COLOR_COMPS", "COLOR_0 must be VEC3 or VEC4")

  fun dracoAttrToRealVec (attr : MeshDraco.draco_attribute, vCount : int) : RealVector.vector * int =
    case #data attr of
      Mesh.CustomReal {components, data} =>
        if RealVector.length data <> vCount * components then
          failAttr ("GLTF_DRACO_LEN", "Draco attribute length mismatch")
        else (data, components)
    | Mesh.CustomInt {components, data} =>
        let
          val n = Vector.length data
          val rv = RealVector.tabulate (n, fn i => Real.fromInt (Vector.sub (data, i)))
        in
          (rv, components)
        end

  fun dracoAttrToIntVec (attr : MeshDraco.draco_attribute, vCount : int) : int vector * int =
    case #data attr of
      Mesh.CustomInt {components, data} =>
        if Vector.length data <> vCount * components then
          failAttr ("GLTF_DRACO_LEN", "Draco integer attribute length mismatch")
        else (data, components)
    | Mesh.CustomReal {components, data} =>
        let
          val n = RealVector.length data
          val iv = Vector.tabulate (n, fn i => Real.round (RealVector.sub (data, i)))
        in
          (iv, components)
        end

  fun normalizeNormalsVec (ns : RealVector.vector, vCount : int) : RealVector.vector =
    RealVector.tabulate (3 * vCount, fn k =>
      let
        val v = k div 3
        val c = k mod 3
        val x = RealVector.sub (ns, 3 * v)
        val y = RealVector.sub (ns, 3 * v + 1)
        val z = RealVector.sub (ns, 3 * v + 2)
        val len = Math.sqrt (x * x + y * y + z * z)
      in
        if len <= 1.0e~12 then
          if c = 2 then 1.0 else 0.0
        else
          (case c of 0 => x / len | 1 => y / len | _ => z / len)
      end)

  fun decodePrimitive (opts : read_options,
                       bvs : decoded_bv vector,
                       accs : parsed_accessor vector,
                       nMats : int,
                       targetNames : string option vector,
                       primIdx : int,
                       pj : Json.value,
                       totalVerts : int ref,
                       totalTris : int ref) : Mesh.t * int =
    let
      val limits = #limits opts
      val pfx = "primitive[" ^ Int.toString primIdx ^ "]"
      val _ = asObject (pfx, pj)
      val mode = Option.getOpt (optInt (pfx, "mode", pj), 4)
      val matId =
        case optInt (pfx, "material", pj) of
          NONE => 0
        | SOME mi =>
            if mi < 0 orelse (nMats > 0 andalso mi >= nMats) then
              failIdx ("GLTF_PRIM_MAT_OOB", pfx ^ ".material index out of bounds")
            else mi

      val attrsObj = reqField (pfx, "attributes", pj)
      val attrsList = asObject (pfx ^ ".attributes", attrsObj)
      val maxAttrs = #maxAttributes (MeshIoLimits.core limits)
      val () =
        if List.length attrsList > maxAttrs then
          failLim ("GLTF_MAX_ATTRS",
            pfx ^ " attribute count (" ^ Int.toString (List.length attrsList)
            ^ ") exceeds maxAttributes (" ^ Int.toString maxAttrs ^ ")")
        else ()

      val dracoExtOpt =
        if not (#decodeCompressed opts) then NONE
        else
          case optField ("extensions", pj) of
            NONE => NONE
          | SOME exts => optField ("KHR_draco_mesh_compression", exts)

      val (vCount, posOpt, normOpt, tangOpt, uv0Opt, uv1Opt, colOpt, jntOpt, wgtOpt, customV, rawIdxs) =
        case dracoExtOpt of
          SOME drObj =>
            let
              val dpfx = pfx ^ ".KHR_draco_mesh_compression"
              val _ = asObject (dpfx, drObj)
              val bvIdx = asInt (dpfx ^ ".bufferView", reqField (dpfx, "bufferView", drObj))
              val () =
                if bvIdx < 0 orelse bvIdx >= Vector.length bvs then
                  failIdx ("GLTF_DRACO_BV_OOB", dpfx ^ ".bufferView out of bounds")
                else ()
              val bvBytes = #bytes (Vector.sub (bvs, bvIdx))
              val payload = MeshDraco.decodePayload limits bvBytes
              val nv = #vertexCount payload
              val nextVertsInf = IntInf.+ (IntInf.fromInt (!totalVerts), IntInf.fromInt nv)
              val maxVInf = IntInf.fromInt (#maxVertices (MeshIoLimits.core limits))
              val () =
                if IntInf.> (nextVertsInf, maxVInf) then
                  failLim ("LIMIT_VERTICES", "glTF vertex count exceeds maxVertices")
                else totalVerts := IntInf.toInt nextVertsInf
              val dAttrs = #attributes payload
              fun findByUid uid =
                let
                  val m = Vector.length dAttrs
                  fun lp i =
                    if i >= m then NONE
                    else
                      let val a = Vector.sub (dAttrs, i)
                      in if #uniqueId a = uid then SOME a else lp (i + 1) end
                in
                  lp 0
                end
              val mapList = asObject (dpfx ^ ".attributes", reqField (dpfx, "attributes", drObj))
              val posR = ref (NONE : RealVector.vector option)
              val normR = ref (NONE : RealVector.vector option)
              val tangR = ref (NONE : RealVector.vector option)
              val uv0R = ref (NONE : RealVector.vector option)
              val uv1R = ref (NONE : RealVector.vector option)
              val colR = ref (NONE : RealVector.vector option)
              val jntR = ref (NONE : int vector option)
              val wgtR = ref (NONE : RealVector.vector option)
              val custR = ref ([] : (string * Mesh.custom_attr) list)
              val () = List.app (fn (attrName, uidJson) =>
                let
                  val uid = asInt (dpfx ^ ".attributes." ^ attrName, uidJson)
                  val da =
                    case findByUid uid of
                      SOME a => a
                    | NONE => failAttr ("GLTF_DRACO_UID", dpfx ^ " attribute '" ^ attrName ^ "' uid not in Draco payload")
                in
                  case attrName of
                    "POSITION" =>
                      let val (rv, c) = dracoAttrToRealVec (da, nv)
                      in if c = 3 then posR := SOME rv else failAttr ("GLTF_POS_COMPS", "POSITION must be VEC3") end
                  | "NORMAL" =>
                      let val (rv, c) = dracoAttrToRealVec (da, nv)
                      in if c = 3 then normR := SOME (normalizeNormalsVec (rv, nv)) else () end
                  | "TANGENT" =>
                      let val (rv, c) = dracoAttrToRealVec (da, nv)
                      in if c = 4 then tangR := SOME rv else () end
                  | "TEXCOORD_0" =>
                      let val (rv, c) = dracoAttrToRealVec (da, nv)
                      in if c = 2 then uv0R := SOME rv else () end
                  | "TEXCOORD_1" =>
                      let val (rv, c) = dracoAttrToRealVec (da, nv)
                      in if c = 2 then uv1R := SOME rv else () end
                  | "COLOR_0" =>
                      let val (rv, c) = dracoAttrToRealVec (da, nv)
                      in colR := SOME (ensureColorRgba (nv, rv, c)) end
                  | "JOINTS_0" =>
                      let val (iv, c) = dracoAttrToIntVec (da, nv)
                      in if c = 4 then jntR := SOME iv else () end
                  | "WEIGHTS_0" =>
                      let val (rv, c) = dracoAttrToRealVec (da, nv)
                      in if c = 4 then wgtR := SOME rv else () end
                  | _ => custR := (attrName, #data da) :: (!custR)
                end) mapList
              val idxs =
                case #indices payload of
                  SOME iv => iv
                | NONE => Vector.tabulate (nv, fn i => i)
            in
              (nv, !posR, !normR, !tangR, !uv0R, !uv1R, !colR, !jntR, !wgtR, List.rev (!custR), idxs)
            end
        | NONE =>
            let
              fun getAccMeta (whereStr, aIdx) =
                if aIdx < 0 orelse aIdx >= Vector.length accs then
                  failIdx ("GLTF_ACC_OOB", whereStr ^ " accessor index " ^ Int.toString aIdx ^ " out of bounds")
                else Vector.sub (accs, aIdx)
              fun estTrisForMode (m, n) =
                case m of
                  0 => n
                | 1 => n div 2
                | 2 => if n < 2 then 0 else n
                | 3 => if n < 2 then 0 else n - 1
                | 4 => n div 3
                | 5 => if n < 3 then 0 else n - 2
                | 6 => if n < 3 then 0 else n - 2
                | _ => failFmt ("GLTF_PRIM_MODE", "unsupported primitive mode " ^ Int.toString m)
              val posAccIdx = asInt (pfx ^ ".attributes.POSITION", reqField (pfx ^ ".attributes", "POSITION", attrsObj))
              val posMeta = getAccMeta (pfx ^ ".POSITION", posAccIdx)
              val posCount = #count posMeta
              val () =
                if #numComps posMeta <> 3 then
                  failAttr ("GLTF_POS_COMPS", pfx ^ ".POSITION must be VEC3")
                else ()
              val nextVertsInf = IntInf.+ (IntInf.fromInt (!totalVerts), IntInf.fromInt posCount)
              val maxVInf = IntInf.fromInt (#maxVertices (MeshIoLimits.core limits))
              val () =
                if IntInf.> (nextVertsInf, maxVInf) then
                  failLim ("LIMIT_VERTICES", "glTF vertex count exceeds maxVertices")
                else totalVerts := IntInf.toInt nextVertsInf
              val (posVec, _, _) = readAccessorReals (opts, bvs, accs, posAccIdx)
              val normR = ref (NONE : RealVector.vector option)
              val tangR = ref (NONE : RealVector.vector option)
              val uv0R = ref (NONE : RealVector.vector option)
              val uv1R = ref (NONE : RealVector.vector option)
              val colR = ref (NONE : RealVector.vector option)
              val jntR = ref (NONE : int vector option)
              val wgtR = ref (NONE : RealVector.vector option)
              val custR = ref ([] : (string * Mesh.custom_attr) list)
              val () = List.app (fn (attrName, accJson) =>
                let
                  val aIdx = asInt (pfx ^ ".attributes." ^ attrName, accJson)
                  val meta = getAccMeta (pfx ^ "." ^ attrName, aIdx)
                  val cnt = #count meta
                  val c = #numComps meta
                in
                  case attrName of
                    "POSITION" => ()
                  | "NORMAL" =>
                      if cnt <> posCount orelse c <> 3 then
                        failAttr ("GLTF_NORMAL_ATTR", pfx ^ ".NORMAL count/type mismatch")
                      else
                        let val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                        in normR := SOME (normalizeNormalsVec (rv, posCount)) end
                  | "TANGENT" =>
                      if cnt <> posCount orelse c <> 4 then
                        failAttr ("GLTF_TANGENT_ATTR", pfx ^ ".TANGENT count/type mismatch")
                      else
                        let val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                        in tangR := SOME rv end
                  | "TEXCOORD_0" =>
                      if cnt <> posCount orelse c <> 2 then
                        failAttr ("GLTF_UV0_ATTR", pfx ^ ".TEXCOORD_0 count/type mismatch")
                      else
                        let val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                        in uv0R := SOME rv end
                  | "TEXCOORD_1" =>
                      if cnt <> posCount orelse c <> 2 then
                        failAttr ("GLTF_UV1_ATTR", pfx ^ ".TEXCOORD_1 count/type mismatch")
                      else
                        let val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                        in uv1R := SOME rv end
                  | "COLOR_0" =>
                      if cnt <> posCount orelse (c <> 3 andalso c <> 4) then
                        failAttr ("GLTF_COLOR_ATTR", pfx ^ ".COLOR_0 count/type mismatch")
                      else
                        let val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                        in colR := SOME (ensureColorRgba (posCount, rv, c)) end
                  | "JOINTS_0" =>
                      if cnt <> posCount orelse c <> 4 then
                        failAttr ("GLTF_JOINTS_ATTR", pfx ^ ".JOINTS_0 count/type mismatch")
                      else
                        let val (iv, _, _) = readAccessorInts (opts, bvs, accs, aIdx)
                        in jntR := SOME iv end
                  | "WEIGHTS_0" =>
                      if cnt <> posCount orelse c <> 4 then
                        failAttr ("GLTF_WEIGHTS_ATTR", pfx ^ ".WEIGHTS_0 count/type mismatch")
                      else
                        let val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                        in wgtR := SOME rv end
                  | _ =>
                      if cnt <> posCount then
                        failAttr ("GLTF_CUSTOM_ATTR", pfx ^ "." ^ attrName ^ " count mismatch")
                      else
                        let
                          val (data, _, _) = decodeAccessorRaw (opts, bvs, accs, aIdx, false)
                        in
                          case data of
                            AccReals rv => custR := (attrName, Mesh.CustomReal {components = c, data = rv}) :: (!custR)
                          | AccInts iv => custR := (attrName, Mesh.CustomInt {components = c, data = iv}) :: (!custR)
                        end
                end) attrsList
              val maxTInf = IntInf.fromInt (#maxTriangles (MeshIoLimits.core limits))
              fun checkEstTris est =
                if IntInf.> (IntInf.+ (IntInf.fromInt (!totalTris), IntInf.fromInt est), maxTInf) then
                  failLim ("LIMIT_TRIANGLES", "glTF triangle count exceeds maxTriangles")
                else ()
              val idxs =
                case optInt (pfx, "indices", pj) of
                  NONE =>
                    let
                      val estTris = estTrisForMode (mode, posCount)
                      val () = checkEstTris estTris
                    in
                      Vector.tabulate (posCount, fn i => i)
                    end
                | SOME idxAcc =>
                    let
                      val idxMeta = getAccMeta (pfx ^ ".indices", idxAcc)
                      val () =
                        if #numComps idxMeta <> 1 then
                          failAttr ("GLTF_IDX_COMPS", pfx ^ ".indices accessor must be SCALAR")
                        else if #strictSpec opts then
                          (case #compType idxMeta of
                             CompU8 => ()
                           | CompU16 => ()
                           | CompU32 => ()
                           | _ => failAttr ("GLTF_IDX_TYPE", pfx ^ ".indices must be unsigned integer"))
                        else ()
                      val estTris = estTrisForMode (mode, #count idxMeta)
                      val () = checkEstTris estTris
                      val (iv, _, _) = readAccessorInts (opts, bvs, accs, idxAcc)
                    in
                      iv
                    end
            in
              (posCount, SOME posVec, !normR, !tangR, !uv0R, !uv1R, !colR, !jntR, !wgtR, List.rev (!custR), idxs)
            end

      val positions =
        case posOpt of
          SOME pv => pv
        | NONE => failAttr ("GLTF_NO_POS", pfx ^ " has no POSITION attribute")

      val triIndices = convertPrimitiveModeToTriangles (limits, mode, rawIdxs)
      val triCount = Vector.length triIndices div 3
      val nextTrisInf = IntInf.+ (IntInf.fromInt (!totalTris), IntInf.fromInt triCount)
      val () =
        if IntInf.> (nextTrisInf, IntInf.fromInt (#maxTriangles (MeshIoLimits.core limits))) then
          failLim ("LIMIT_TRIANGLES", "glTF triangle count exceeds maxTriangles")
        else totalTris := IntInf.toInt nextTrisInf
      val () =
        Vector.app (fn vi =>
          if vi < 0 orelse vi >= vCount then
            failIdx ("GLTF_INDEX_OOB", pfx ^ " vertex index " ^ Int.toString vi ^ " out of bounds")
          else ()) triIndices

      (* Morph targets *)
      val targetJsons = optObjArray (pfx, "targets", pj)
      val nTargets = Vector.length targetJsons
      val () =
        if nTargets > #maxMorphTargets (MeshIoLimits.core limits) then
          failLim ("GLTF_MAX_MORPH",
            pfx ^ " morph target count (" ^ Int.toString nTargets ^ ") exceeds maxMorphTargets")
        else ()
      val morphTargets : Mesh.morph_target vector =
        Vector.tabulate (nTargets, fn ti =>
          let
            val tj = Vector.sub (targetJsons, ti)
            val tpfx = pfx ^ ".targets[" ^ Int.toString ti ^ "]"
            val _ = asObject (tpfx, tj)
            val dp =
              case optInt (tpfx, "POSITION", tj) of
                NONE => RealVector.tabulate (3 * vCount, fn _ => 0.0)
              | SOME aIdx =>
                  let
                    val _ =
                      if aIdx < 0 orelse aIdx >= Vector.length accs then
                        failIdx ("GLTF_ACC_OOB", tpfx ^ ".POSITION accessor out of bounds")
                      else ()
                    val meta = Vector.sub (accs, aIdx)
                    val () =
                      if #count meta <> vCount orelse #numComps meta <> 3 then
                        failAttr ("GLTF_MORPH_POS", tpfx ^ ".POSITION mismatch")
                      else ()
                    val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                  in
                    rv
                  end
            val dn =
              case optInt (tpfx, "NORMAL", tj) of
                NONE => NONE
              | SOME aIdx =>
                  let
                    val _ =
                      if aIdx < 0 orelse aIdx >= Vector.length accs then
                        failIdx ("GLTF_ACC_OOB", tpfx ^ ".NORMAL accessor out of bounds")
                      else ()
                    val meta = Vector.sub (accs, aIdx)
                    val () =
                      if #count meta <> vCount orelse #numComps meta <> 3 then
                        failAttr ("GLTF_MORPH_NORM", tpfx ^ ".NORMAL mismatch")
                      else ()
                    val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                  in
                    SOME rv
                  end
            val dt =
              case optInt (tpfx, "TANGENT", tj) of
                NONE => NONE
              | SOME aIdx =>
                  let
                    val _ =
                      if aIdx < 0 orelse aIdx >= Vector.length accs then
                        failIdx ("GLTF_ACC_OOB", tpfx ^ ".TANGENT accessor out of bounds")
                      else ()
                    val meta = Vector.sub (accs, aIdx)
                    val () =
                      if #count meta <> vCount orelse #numComps meta <> 3 then
                        failAttr ("GLTF_MORPH_TANG", tpfx ^ ".TANGENT mismatch")
                      else ()
                    val (rv, _, _) = readAccessorReals (opts, bvs, accs, aIdx)
                  in
                    SOME rv
                  end
            val tName =
              if ti < Vector.length targetNames then Vector.sub (targetNames, ti) else NONE
          in
            {
              name = tName,
              positionDeltas = dp,
              normalDeltas = dn,
              tangentDeltas = dt
            }
          end)

      val matIdsOpt =
        if triCount = 0 then NONE
        else SOME (Vector.tabulate (triCount, fn _ => matId))

      val m = Mesh.fromRaw {
        name = NONE,
        positions = positions,
        indices = triIndices,
        normals = normOpt,
        tangents = tangOpt,
        texcoords0 = uv0Opt,
        texcoords1 = uv1Opt,
        colors = colOpt,
        joints = jntOpt,
        weights = wgtOpt,
        materialIds = matIdsOpt,
        morphTargets = morphTargets,
        customVertexAttrs = customV,
        customFaceAttrs = []
      }
    in
      (m, matId)
    end

  fun loadMeshes (opts : read_options, root : Json.value, bvs : decoded_bv vector, accs : parsed_accessor vector, nMats : int)
      : Mesh.t vector =
    let
      val meshJsons = optObjArray ("gltf", "meshes", root)
      val totalVerts = ref 0
      val totalTris = ref 0
    in
      Vector.tabulate (Vector.length meshJsons, fn mi =>
        let
          val pfx = "meshes[" ^ Int.toString mi ^ "]"
          val mj = Vector.sub (meshJsons, mi)
          val _ = asObject (pfx, mj)
          val mName = optString (pfx, "name", mj)
          val targetNames =
            case optField ("extras", mj) of
              NONE => Vector.fromList []
            | SOME ex =>
                case optField ("targetNames", ex) of
                  NONE => Vector.fromList []
                | SOME tn =>
                    Vector.fromList (List.map (fn x => SOME (asString (pfx ^ ".extras.targetNames[]", x)))
                      (asArray (pfx ^ ".extras.targetNames", tn)))
          val primJsons = optObjArray (pfx, "primitives", mj)
          val nPrims = Vector.length primJsons
        in
          if nPrims = 0 then Mesh.withName (Mesh.empty, mName)
          else if nPrims = 1 then
            let
              val (pm, _) = decodePrimitive (opts, bvs, accs, nMats, targetNames, 0, Vector.sub (primJsons, 0), totalVerts, totalTris)
            in
              Mesh.withName (pm, mName)
            end
          else
            let
              val primMeshes =
                List.tabulate (nPrims, fn pi =>
                  #1 (decodePrimitive (opts, bvs, accs, nMats, targetNames, pi, Vector.sub (primJsons, pi), totalVerts, totalTris)))
              val merged = Mesh.merge primMeshes
            in
              Mesh.withName (merged, mName)
            end
        end)
    end

  (* ---- Cameras, Lights, Nodes, Skins, Animations ---- *)

  fun loadCameras (root : Json.value) : MeshScene.scene_camera vector =
    let
      val camJsons = optObjArray ("gltf", "cameras", root)
    in
      Vector.tabulate (Vector.length camJsons, fn i =>
        let
          val pfx = "cameras[" ^ Int.toString i ^ "]"
          val cj = Vector.sub (camJsons, i)
          val _ = asObject (pfx, cj)
          val name = optString (pfx, "name", cj)
          val cType = asString (pfx ^ ".type", reqField (pfx, "type", cj))
        in
          case cType of
            "perspective" =>
              let
                val pj = reqField (pfx, "perspective", cj)
                val pp = pfx ^ ".perspective"
                val _ = asObject (pp, pj)
                val fov = asReal (pp ^ ".yfov", reqField (pp, "yfov", pj))
                val zNear = asReal (pp ^ ".znear", reqField (pp, "znear", pj))
                val aspect = optRealOpt (pp, "aspectRatio", pj)
                val zFar = optRealOpt (pp, "zfar", pj)
              in
                MeshScene.CameraPerspective {
                  name = name,
                  fovYRad = fov,
                  aspect = aspect,
                  zNear = zNear,
                  zFar = zFar
                }
              end
          | "orthographic" =>
              let
                val oj = reqField (pfx, "orthographic", cj)
                val opfx = pfx ^ ".orthographic"
                val _ = asObject (opfx, oj)
                val xmag = asReal (opfx ^ ".xmag", reqField (opfx, "xmag", oj))
                val ymag = asReal (opfx ^ ".ymag", reqField (opfx, "ymag", oj))
                val zNear = asReal (opfx ^ ".znear", reqField (opfx, "znear", oj))
                val zFar = asReal (opfx ^ ".zfar", reqField (opfx, "zfar", oj))
              in
                MeshScene.CameraOrthographic {
                  name = name,
                  xMag = xmag,
                  yMag = ymag,
                  zNear = zNear,
                  zFar = zFar
                }
              end
          | _ => failFmt ("GLTF_CAM_TYPE", pfx ^ " unknown camera type '" ^ cType ^ "'")
        end)
    end

  fun loadLights (root : Json.value) : MeshScene.punctual_light vector =
    let
      val lightJsons =
        case optField ("extensions", root) of
          NONE => Vector.fromList []
        | SOME exts =>
            case optField ("KHR_lights_punctual", exts) of
              NONE => Vector.fromList []
            | SOME lp => optObjArray ("KHR_lights_punctual", "lights", lp)
    in
      Vector.tabulate (Vector.length lightJsons, fn i =>
        let
          val pfx = "KHR_lights_punctual.lights[" ^ Int.toString i ^ "]"
          val lj = Vector.sub (lightJsons, i)
          val _ = asObject (pfx, lj)
          val name = optString (pfx, "name", lj)
          val lType = asString (pfx ^ ".type", reqField (pfx, "type", lj))
          val color =
            case optField ("color", lj) of
              NONE => (1.0, 1.0, 1.0)
            | SOME v => readVec3 (pfx ^ ".color", v)
          val intensity = optReal (pfx, "intensity", lj, 1.0)
          val range = optRealOpt (pfx, "range", lj)
        in
          case lType of
            "directional" =>
              MeshScene.LightDirectional {name = name, color = color, intensity = intensity}
          | "point" =>
              MeshScene.LightPoint {name = name, color = color, intensity = intensity, range = range}
          | "spot" =>
              let
                val (inner, outer) =
                  case optField ("spot", lj) of
                    NONE => (0.0, 0.7853981633974483) (* pi/4 *)
                  | SOME sp =>
                      (optReal (pfx ^ ".spot", "innerConeAngle", sp, 0.0),
                       optReal (pfx ^ ".spot", "outerConeAngle", sp, 0.7853981633974483))
              in
                MeshScene.LightSpot {
                  name = name,
                  color = color,
                  intensity = intensity,
                  range = range,
                  innerConeRad = inner,
                  outerConeRad = outer
                }
              end
          | _ => failFmt ("GLTF_LIGHT_TYPE", pfx ^ " unknown light type '" ^ lType ^ "'")
        end)
    end

  fun loadNodes (opts : read_options, root : Json.value, bvs : decoded_bv vector, accs : parsed_accessor vector)
      : MeshScene.scene_node vector =
    let
      val limits = #limits opts
      val nodeJsons = optObjArray ("gltf", "nodes", root)
      val nNodes = Vector.length nodeJsons
      val maxSceneNodes = #maxSceneNodes (MeshIoLimits.core limits)
      val () =
        if nNodes > maxSceneNodes then
          failLim ("GLTF_MAX_NODES",
            "node count (" ^ Int.toString nNodes ^ ") exceeds maxSceneNodes ("
            ^ Int.toString maxSceneNodes ^ ")")
        else ()
    in
      Vector.tabulate (nNodes, fn i =>
        let
          val pfx = "nodes[" ^ Int.toString i ^ "]"
          val nj = Vector.sub (nodeJsons, i)
          val _ = asObject (pfx, nj)
          val name = optString (pfx, "name", nj)
          val xform =
            case optField ("matrix", nj) of
              SOME mv =>
                let
                  val () =
                    if #strictSpec opts
                       andalso (Option.isSome (optField ("translation", nj))
                                orelse Option.isSome (optField ("rotation", nj))
                                orelse Option.isSome (optField ("scale", nj)))
                    then
                      failFmt ("GLTF_NODE_MATRIX_TRS", pfx ^ " cannot define both matrix and TRS properties")
                    else ()
                  val xs = asArray (pfx ^ ".matrix", mv)
                  val () =
                    if List.length xs <> 16 then
                      failFmt ("GLTF_NODE_MATRIX", pfx ^ ".matrix must have 16 elements")
                    else ()
                  val cols = Vector.fromList (List.map (fn x => asReal (pfx ^ ".matrix[]", x)) xs)
                in
                  MeshScene.TransformMatrix (Geom3d.fromCols4 cols)
                end
            | NONE =>
                let
                  val t =
                    case optField ("translation", nj) of
                      NONE => Geom3d.zeroVec3
                    | SOME tv =>
                        let val (x, y, z) = readVec3 (pfx ^ ".translation", tv)
                        in Geom3d.vec3 (x, y, z) end
                  val r =
                    case optField ("rotation", nj) of
                      NONE => Geom3d.quatIdentity
                    | SOME rv =>
                        let val (x, y, z, w) = readVec4 (pfx ^ ".rotation", rv)
                        in Geom3d.quatNormalize {w = w, x = x, y = y, z = z} end
                  val s =
                    case optField ("scale", nj) of
                      NONE => Geom3d.vec3 (1.0, 1.0, 1.0)
                    | SOME sv =>
                        let val (x, y, z) = readVec3 (pfx ^ ".scale", sv)
                        in Geom3d.vec3 (x, y, z) end
                in
                  MeshScene.TransformTrs {translation = t, rotation = r, scale = s}
                end
          val children = optIntVec (pfx, "children", nj)
          val meshIdx = optInt (pfx, "mesh", nj)
          val skinIdx = optInt (pfx, "skin", nj)
          val camIdx = optInt (pfx, "camera", nj)
          val weightsOpt =
            case optField ("weights", nj) of
              NONE => NONE
            | SOME wv =>
                SOME (Vector.fromList (List.map (fn x => asReal (pfx ^ ".weights[]", x)) (asArray (pfx ^ ".weights", wv))))
          val extsOpt = optField ("extensions", nj)
          val lightIdx =
            case extsOpt of
              NONE => NONE
            | SOME exts =>
                case optField ("KHR_lights_punctual", exts) of
                  NONE => NONE
                | SOME lp => optInt (pfx ^ ".KHR_lights_punctual", "light", lp)
          val instsOpt =
            case extsOpt of
              NONE => NONE
            | SOME exts =>
                case optField ("EXT_mesh_gpu_instancing", exts) of
                  NONE => NONE
                | SOME gi =>
                    let
                      val gp = pfx ^ ".EXT_mesh_gpu_instancing"
                      val _ = asObject (gp, gi)
                      val attrs = reqField (gp, "attributes", gi)
                      val _ = asObject (gp ^ ".attributes", attrs)
                      val tAccOpt = Option.map (fn v => asInt (gp ^ ".TRANSLATION", v)) (optField ("TRANSLATION", attrs))
                      val rAccOpt = Option.map (fn v => asInt (gp ^ ".ROTATION", v)) (optField ("ROTATION", attrs))
                      val sAccOpt = Option.map (fn v => asInt (gp ^ ".SCALE", v)) (optField ("SCALE", attrs))
                      fun checkInstAttr (label, expectedComps, aIdxOpt) =
                        case aIdxOpt of
                          NONE => NONE
                        | SOME aIdx =>
                            if aIdx < 0 orelse aIdx >= Vector.length accs then
                              failIdx ("GLTF_INST_ACC_OOB", gp ^ "." ^ label ^ " accessor out of bounds")
                            else
                              let val meta = Vector.sub (accs, aIdx)
                              in
                                if #numComps meta <> expectedComps then
                                  failAttr ("GLTF_INST_COMPS",
                                    gp ^ "." ^ label ^ " expected " ^ Int.toString expectedComps
                                    ^ " components, found " ^ Int.toString (#numComps meta))
                                else SOME (aIdx, #count meta)
                              end
                      val tChecked = checkInstAttr ("TRANSLATION", 3, tAccOpt)
                      val rChecked = checkInstAttr ("ROTATION", 4, rAccOpt)
                      val sChecked = checkInstAttr ("SCALE", 3, sAccOpt)
                      val presentCounts =
                        List.mapPartial (fn opt => Option.map #2 opt) [tChecked, rChecked, sChecked]
                      val nInst =
                        case presentCounts of
                          [] => 0
                        | c0 :: rest =>
                            (List.app (fn c =>
                               if c <> c0 then
                                 failAttr ("GLTF_INST_CNT", gp ^ " attribute counts do not match")
                               else ()) rest;
                             c0)
                      val () =
                        if nInst > #maxSceneNodes (MeshIoLimits.core limits) then
                          failLim ("GLTF_MAX_INSTANCES", gp ^ " instance count exceeds maxSceneNodes")
                        else ()
                      val tOpt = Option.map (fn (aIdx, _) => readAccessorReals (opts, bvs, accs, aIdx)) tChecked
                      val rOpt = Option.map (fn (aIdx, _) => readAccessorReals (opts, bvs, accs, aIdx)) rChecked
                      val sOpt = Option.map (fn (aIdx, _) => readAccessorReals (opts, bvs, accs, aIdx)) sChecked
                    in
                      SOME (Vector.tabulate (nInst, fn k =>
                        let
                          val tr =
                            case tOpt of
                              NONE => Geom3d.zeroVec3
                            | SOME (tv, _, _) =>
                                Geom3d.vec3 (RealVector.sub (tv, 3 * k), RealVector.sub (tv, 3 * k + 1), RealVector.sub (tv, 3 * k + 2))
                          val rot =
                            case rOpt of
                              NONE => Geom3d.quatIdentity
                            | SOME (rv, _, _) =>
                                Geom3d.quatNormalize {
                                  x = RealVector.sub (rv, 4 * k),
                                  y = RealVector.sub (rv, 4 * k + 1),
                                  z = RealVector.sub (rv, 4 * k + 2),
                                  w = RealVector.sub (rv, 4 * k + 3)
                                }
                          val sc =
                            case sOpt of
                              NONE => Geom3d.vec3 (1.0, 1.0, 1.0)
                            | SOME (sv, _, _) =>
                                Geom3d.vec3 (RealVector.sub (sv, 3 * k), RealVector.sub (sv, 3 * k + 1), RealVector.sub (sv, 3 * k + 2))
                        in
                          Geom3d.mat4Compose {translation = tr, rotation = rot, scale = sc}
                        end))
                    end
        in
          {
            name = name,
            transform = xform,
            children = children,
            meshIndex = meshIdx,
            skinIndex = skinIdx,
            cameraIndex = camIdx,
            lightIndex = lightIdx,
            morphWeights = weightsOpt,
            instanceTransforms = instsOpt
          }
        end)
    end

  fun loadRoots (root : Json.value, nodes : MeshScene.scene_node vector) : int vector * string option =
    let
      val nNodes = Vector.length nodes
      val scenes = optObjArray ("gltf", "scenes", root)
      val sceneIdxOpt = optInt ("gltf", "scene", root)
    in
      if Vector.length scenes > 0 then
        let
          val si = Option.getOpt (sceneIdxOpt, 0)
          val () =
            if si < 0 orelse si >= Vector.length scenes then
              failIdx ("GLTF_SCENE_OOB", "default scene index out of bounds")
            else ()
          val sj = Vector.sub (scenes, si)
          val _ = asObject ("scenes[" ^ Int.toString si ^ "]", sj)
          val scName = optString ("scenes[" ^ Int.toString si ^ "]", "name", sj)
          val roots = optIntVec ("scenes[" ^ Int.toString si ^ "]", "nodes", sj)
        in
          (roots, scName)
        end
      else
        let
          val hasParent = Array.array (nNodes, false)
          val () =
            Vector.app (fn nd =>
              Vector.app (fn c =>
                if c >= 0 andalso c < nNodes then Array.update (hasParent, c, true)
                else ()) (#children nd)) nodes
          val rootsList =
            let
              fun lp (i, acc) =
                if i >= nNodes then List.rev acc
                else lp (i + 1, if Array.sub (hasParent, i) then acc else i :: acc)
            in
              lp (0, [])
            end
        in
          (Vector.fromList rootsList, NONE)
        end
    end

  fun loadSkins (opts : read_options, root : Json.value, bvs : decoded_bv vector, accs : parsed_accessor vector)
      : MeshScene.skin vector =
    let
      val skinJsons = optObjArray ("gltf", "skins", root)
    in
      Vector.tabulate (Vector.length skinJsons, fn i =>
        let
          val pfx = "skins[" ^ Int.toString i ^ "]"
          val sj = Vector.sub (skinJsons, i)
          val _ = asObject (pfx, sj)
          val name = optString (pfx, "name", sj)
          val skel = optInt (pfx, "skeleton", sj)
          val joints = optIntVec (pfx, "joints", sj)
          val ibms =
            case optInt (pfx, "inverseBindMatrices", sj) of
              NONE => Vector.fromList []
            | SOME accIdx =>
                let
                  val (rv, cnt, comps) = readAccessorReals (opts, bvs, accs, accIdx)
                in
                  if comps <> 16 then
                    failAttr ("GLTF_SKIN_IBM_TYPE", pfx ^ ".inverseBindMatrices must be MAT4")
                  else if cnt <> Vector.length joints then
                    failAttr ("GLTF_SKIN_IBM_LEN", pfx ^ ".inverseBindMatrices count does not match joints")
                  else
                    Vector.tabulate (cnt, fn k =>
                      Geom3d.fromCols4 (Vector.tabulate (16, fn m => RealVector.sub (rv, 16 * k + m))))
                end
        in
          {
            name = name,
            skeletonRoot = skel,
            joints = joints,
            inverseBindMatrices = ibms
          }
        end)
    end

  fun loadAnimations (opts : read_options, root : Json.value, bvs : decoded_bv vector, accs : parsed_accessor vector)
      : MeshScene.animation vector =
    let
      val animJsons = optObjArray ("gltf", "animations", root)
    in
      Vector.tabulate (Vector.length animJsons, fn i =>
        let
          val pfx = "animations[" ^ Int.toString i ^ "]"
          val aj = Vector.sub (animJsons, i)
          val _ = asObject (pfx, aj)
          val name = optString (pfx, "name", aj)
          val samplers = optObjArray (pfx, "samplers", aj)
          val nSamp = Vector.length samplers
          val chanJsons = optObjArray (pfx, "channels", aj)
          val chanList =
            Vector.foldli (fn (ci, cj, acc) =>
              let
                val cp = pfx ^ ".channels[" ^ Int.toString ci ^ "]"
                val _ = asObject (cp, cj)
                val sampIdx = asInt (cp ^ ".sampler", reqField (cp, "sampler", cj))
                val () =
                  if sampIdx < 0 orelse sampIdx >= nSamp then
                    failIdx ("GLTF_ANIM_SAMP_OOB", cp ^ ".sampler out of bounds")
                  else ()
                val target = reqField (cp, "target", cj)
                val _ = asObject (cp ^ ".target", target)
              in
                case optInt (cp ^ ".target", "node", target) of
                  NONE => acc
                | SOME targetNode =>
                    let
                      val pathStr = asString (cp ^ ".target.path", reqField (cp ^ ".target", "path", target))
                      val path =
                        case pathStr of
                          "translation" => MeshScene.AnimTranslation
                        | "rotation" => MeshScene.AnimRotation
                        | "scale" => MeshScene.AnimScale
                        | "weights" => MeshScene.AnimWeights
                        | _ => failFmt ("GLTF_ANIM_PATH", cp ^ " unknown animation path '" ^ pathStr ^ "'")
                      val sj = Vector.sub (samplers, sampIdx)
                      val sp = pfx ^ ".samplers[" ^ Int.toString sampIdx ^ "]"
                      val _ = asObject (sp, sj)
                      val interpStr = Option.getOpt (optString (sp, "interpolation", sj), "LINEAR")
                      val interp =
                        case interpStr of
                          "STEP" => MeshScene.AnimStep
                        | "LINEAR" => MeshScene.AnimLinear
                        | "CUBICSPLINE" => MeshScene.AnimCubicSpline
                        | _ => failFmt ("GLTF_ANIM_INTERP", sp ^ " unknown interpolation '" ^ interpStr ^ "'")
                      val inAcc = asInt (sp ^ ".input", reqField (sp, "input", sj))
                      val outAcc = asInt (sp ^ ".output", reqField (sp, "output", sj))
                      val (times, inCount, inComps) = readAccessorReals (opts, bvs, accs, inAcc)
                      val () =
                        if inComps <> 1 then failAttr ("GLTF_ANIM_IN_COMPS", sp ^ ".input must be SCALAR")
                        else ()
                      val (values, outCount, outComps) = readAccessorReals (opts, bvs, accs, outAcc)
                      val expectedOutComps =
                        case path of
                          MeshScene.AnimTranslation => 3
                        | MeshScene.AnimScale => 3
                        | MeshScene.AnimRotation => 4
                        | MeshScene.AnimWeights => 1
                      val mult =
                        case interp of
                          MeshScene.AnimCubicSpline => 3
                        | _ => 1
                      val () =
                        if outComps <> expectedOutComps then
                          failAttr ("GLTF_ANIM_OUT_COMPS",
                            sp ^ ".output component count does not match animation path")
                        else if path = MeshScene.AnimWeights then
                          let val denom = inCount * mult
                          in
                            if inCount > 0 andalso (outCount < denom orelse outCount mod denom <> 0) then
                              failAttr ("GLTF_ANIM_OUT_LEN",
                                sp ^ ".output length incompatible with weights keyframe count")
                            else ()
                          end
                        else if outCount <> inCount * mult then
                          failAttr ("GLTF_ANIM_OUT_LEN",
                            sp ^ ".output count does not match sampler input keyframe count")
                        else ()
                      val ch : MeshScene.anim_channel = {
                        targetNode = targetNode,
                        path = path,
                        interp = interp,
                        times = times,
                        values = values
                      }
                    in
                      ch :: acc
                    end
              end) [] chanJsons
        in
          {name = name, channels = Vector.fromList (List.rev chanList)}
        end)
    end

  (* ---- Public decoding entrypoints ---- *)

  fun decodeFromJsonAndBin (opts : read_options, root : Json.value, binOpt : Word8Vector.vector option) : gltf_asset =
    let
      val _ = asObject ("gltf", root)
      val assetObj = reqField ("gltf", "asset", root)
      val _ = asObject ("gltf.asset", assetObj)
      val version = asString ("gltf.asset.version", reqField ("gltf.asset", "version", assetObj))
      val () =
        if not (String.isPrefix "2." version orelse version = "2") then
          failUnsup ("GLTF_VERSION", "unsupported glTF asset version '" ^ version ^ "'")
        else ()
      val generator = optString ("gltf.asset", "generator", assetObj)
      val copyright = optString ("gltf.asset", "copyright", assetObj)
      val extras = optField ("extras", root)
      val extsUsed = optStringList ("gltf", "extensionsUsed", root)
      val extsReq = optStringList ("gltf", "extensionsRequired", root)
      val () =
        List.app (fn ext =>
          if isSupportedExtension (#decodeCompressed opts) ext then ()
          else failUnsup ("GLTF_REQ_EXT", "unsupported required extension '" ^ ext ^ "'"))
          extsReq

      val bufs = loadBuffers (opts, root, binOpt)
      val bvs = loadBufferViews (opts, root, bufs)
      val accs = parseAccessorsMeta root
      val (imgSlots, images) = loadImages (opts, root, bvs)
      val samplers = loadSamplers root
      val textures = loadTextures (root, Vector.length imgSlots, Vector.length samplers)
      val materials = loadMaterials (root, Vector.length textures)
      val meshes = loadMeshes (opts, root, bvs, accs, Vector.length materials)
      val cameras = loadCameras root
      val lights = loadLights root
      val nodes = loadNodes (opts, root, bvs, accs)
      val (roots, sceneName) = loadRoots (root, nodes)
      val skins = loadSkins (opts, root, bvs, accs)
      val animations = loadAnimations (opts, root, bvs, accs)

      val scene : MeshScene.scene = {
        name = sceneName,
        meshes = meshes,
        materials = materials,
        images = imgSlots,
        textures = textures,
        samplers = samplers,
        cameras = cameras,
        lights = lights,
        nodes = nodes,
        roots = roots,
        skins = skins,
        animations = animations
      }
      val () = MeshScene.validate (MeshIoLimits.core (#limits opts)) scene
    in
      {
        scene = scene,
        images = images,
        extensionsUsed = extsUsed,
        extensionsRequired = extsReq,
        assetVersion = version,
        generator = generator,
        copyright = copyright,
        extras = extras
      }
    end

  fun decode (opts : read_options) (bytes : Word8Vector.vector) : gltf_asset =
    let
      val () = MeshIoLimits.validate (#limits opts)
    in
      if isGlb bytes then
        let
          val (jsonBytes, binOpt) = parseGlb (opts, bytes)
          val root = parseJsonBytes (opts, jsonBytes)
        in
          decodeFromJsonAndBin (opts, root, binOpt)
        end
      else
        let
          val () = MeshIoLimits.checkBufferBytes (#limits opts, IntInf.fromInt (Word8Vector.length bytes))
          val root = parseJsonBytes (opts, bytes)
        in
          decodeFromJsonAndBin (opts, root, NONE)
        end
    end

  fun decodeString (opts : read_options) (jsonText : string) : gltf_asset =
    let
      val () = MeshIoLimits.validate (#limits opts)
      val bytes = Byte.stringToBytes jsonText
      val () = MeshIoLimits.checkBufferBytes (#limits opts, IntInf.fromInt (Word8Vector.length bytes))
      val root = parseJsonBytes (opts, bytes)
    in
      decodeFromJsonAndBin (opts, root, NONE)
    end

  fun decodeMesh (opts : read_options) (bytes : Word8Vector.vector) : Mesh.t =
    let
      val asset = decode opts bytes
      val sc = #scene asset
      val () = MeshIoUtil.checkFlattenedSceneLimits (MeshIoLimits.core (#limits opts), sc)
      val pose = MeshScene.restPose sc
    in
      MeshScene.flattenToMesh pose sc
    end

  (* ---- Structural validator (`validateAsset`) ---- *)

  fun addIssue (issues : validation_issue list ref, sev, code, ptr, msg) =
    issues := {severity = sev, code = code, pointer = ptr, message = msg} :: (!issues)

  fun checkFiniteReal (issues, ptr, label, x : real) =
    if Real.isFinite x then ()
    else addIssue (issues, "ERROR", "NON_FINITE", ptr, label ^ " is non-finite")

  fun checkUnitVec3 (issues, ptr, x, y, z, allowZero) =
    if not (Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z) then
      addIssue (issues, "ERROR", "NON_FINITE", ptr, "vector contains non-finite coordinate")
    else
      let val len = Math.sqrt (x * x + y * y + z * z)
      in
        if allowZero andalso len <= 1.0e~12 then ()
        else if Real.abs (len - 1.0) > 1.0e~3 then
          addIssue (issues, "ERROR", "NON_UNIT_NORMAL", ptr,
            "normal length " ^ Real.toString len ^ " deviates from 1.0")
        else ()
      end

  fun validateAsset (asset : gltf_asset) : validation_issue list =
    let
      val issues = ref ([] : validation_issue list)
      val sc = #scene asset
      val () =
        if not (String.isPrefix "2." (#assetVersion asset) orelse #assetVersion asset = "2") then
          addIssue (issues, "ERROR", "ASSET_VERSION", "/asset/version",
            "unsupported assetVersion '" ^ #assetVersion asset ^ "'")
        else ()
      val () =
        MeshScene.validate MeshLimits.unlimited sc
        handle MeshError.MeshError {code, message, ...} =>
          addIssue (issues, "ERROR", code, "/scene", message)

      (* Check meshes *)
      val nMats = Vector.length (#materials sc)
      val () =
        Vector.appi (fn (mi, m) =>
          let
            val mPtr = "/meshes/" ^ Int.toString mi
            val raw = Mesh.toRaw m
            val vCount = Mesh.vertexCount m
            val tCount = Mesh.triangleCount m
            val pos = #positions raw
            val idxs = #indices raw
            fun chkPos i =
              if i >= 3 * vCount then ()
              else (checkFiniteReal (issues, mPtr ^ "/positions", "position", RealVector.sub (pos, i));
                    chkPos (i + 1))
            val () = chkPos 0
            fun chkIdx i =
              if i >= 3 * tCount then ()
              else
                let val vi = Vector.sub (idxs, i)
                in
                  if vi < 0 orelse vi >= vCount then
                    addIssue (issues, "ERROR", "INDEX_OOB", mPtr ^ "/indices",
                      "vertex index " ^ Int.toString vi ^ " out of bounds")
                  else ();
                  chkIdx (i + 1)
                end
            val () = chkIdx 0
            val () =
              case #normals raw of
                NONE => ()
              | SOME ns =>
                  let
                    fun chkN v =
                      if v >= vCount then ()
                      else
                        (checkUnitVec3 (issues, mPtr ^ "/normals/" ^ Int.toString v,
                           RealVector.sub (ns, 3 * v),
                           RealVector.sub (ns, 3 * v + 1),
                           RealVector.sub (ns, 3 * v + 2), true);
                         chkN (v + 1))
                  in chkN 0 end
            val () =
              case #tangents raw of
                NONE => ()
              | SOME ts =>
                  let
                    fun chkT v =
                      if v >= vCount then ()
                      else
                        let
                          val tx = RealVector.sub (ts, 4 * v)
                          val ty = RealVector.sub (ts, 4 * v + 1)
                          val tz = RealVector.sub (ts, 4 * v + 2)
                          val tw = RealVector.sub (ts, 4 * v + 3)
                        in
                          checkUnitVec3 (issues, mPtr ^ "/tangents/" ^ Int.toString v, tx, ty, tz, true);
                          if not (Real.isFinite tw) orelse (Real.abs (tw - 1.0) > 1.0e~3 andalso Real.abs (tw + 1.0) > 1.0e~3) then
                            addIssue (issues, "ERROR", "TANGENT_W", mPtr ^ "/tangents/" ^ Int.toString v,
                              "tangent handedness w must be +1 or -1")
                          else ();
                          chkT (v + 1)
                        end
                  in chkT 0 end
            val () =
              case #materialIds raw of
                NONE => ()
              | SOME mids =>
                  if Vector.length mids <> tCount then
                    addIssue (issues, "ERROR", "MATIDS_LEN", mPtr ^ "/materialIds",
                      "materialIds length does not match triangle count")
                  else if nMats > 0 then
                    Vector.appi (fn (ti, mid) =>
                      if mid < 0 orelse mid >= nMats then
                        addIssue (issues, "ERROR", "MATERIAL_OOB", mPtr ^ "/materialIds/" ^ Int.toString ti,
                          "material index out of bounds")
                      else ()) mids
                  else ()
          in
            ()
          end) (#meshes sc)

      (* Check node rotation quaternions *)
      val () =
        Vector.appi (fn (ni, nd) =>
          let val nPtr = "/nodes/" ^ Int.toString ni
          in
            case #transform nd of
              MeshScene.TransformTrs {rotation = {w, x, y, z}, ...} =>
                let val qlen = Math.sqrt (w * w + x * x + y * y + z * z)
                in
                  if not (Real.isFinite qlen) orelse Real.abs (qlen - 1.0) > 1.0e~3 then
                    addIssue (issues, "ERROR", "NON_UNIT_QUAT", nPtr ^ "/rotation",
                      "node rotation quaternion is not unit length")
                  else ()
                end
            | MeshScene.TransformMatrix m =>
                Vector.app (fn x => checkFiniteReal (issues, nPtr ^ "/matrix", "matrix entry", x))
                  (Geom3d.toCols4 m)
          end) (#nodes sc)

      (* Check materials *)
      val () =
        Vector.appi (fn (mi, mat) =>
          let val mPtr = "/materials/" ^ Int.toString mi
          in
            if not (Real.isFinite (#metallicFactor mat)) orelse #metallicFactor mat < 0.0 orelse #metallicFactor mat > 1.0 then
              addIssue (issues, "ERROR", "METALLIC_RANGE", mPtr ^ "/metallicFactor",
                "metallicFactor out of [0, 1]")
            else ();
            if not (Real.isFinite (#roughnessFactor mat)) orelse #roughnessFactor mat < 0.0 orelse #roughnessFactor mat > 1.0 then
              addIssue (issues, "ERROR", "ROUGHNESS_RANGE", mPtr ^ "/roughnessFactor",
                "roughnessFactor out of [0, 1]")
            else ();
            if not (Real.isFinite (#ior mat)) orelse #ior mat <= 0.0 then
              addIssue (issues, "ERROR", "IOR_NONPOS", mPtr ^ "/ior", "ior must be > 0")
            else ();
            if not (Real.isFinite (#emissiveStrength mat)) orelse #emissiveStrength mat < 0.0 then
              addIssue (issues, "ERROR", "EMISSIVE_NEG", mPtr ^ "/emissiveStrength",
                "emissiveStrength must be >= 0")
            else ()
          end) (#materials sc)

      (* Check image slots vs decoded image vector length *)
      val () =
        if Vector.length (#images asset) <> 0
           andalso Vector.length (#images asset) <> Vector.length (#images sc)
        then
          addIssue (issues, "WARNING", "IMAGES_MISMATCH", "/images",
            "asset.images length does not match scene.images length")
        else ()

      (* Check extensionsRequired subset of extensionsUsed and supported *)
      val () =
        List.app (fn ext =>
          (if not (List.exists (fn e => e = ext) (#extensionsUsed asset)) then
             addIssue (issues, "WARNING", "EXT_REQ_NOT_USED", "/extensionsRequired",
               "required extension '" ^ ext ^ "' is not listed in extensionsUsed")
           else ();
           if not (isSupportedExtension true ext) then
             addIssue (issues, "ERROR", "EXT_UNSUPPORTED", "/extensionsRequired",
               "required extension '" ^ ext ^ "' is not supported")
           else ())) (#extensionsRequired asset)
    in
      List.rev (!issues)
    end

  (* ---- Encoding helpers ---- *)

  fun fmtReal (x : real) : Json.value =
    if not (Real.isFinite x) then
      MeshError.fail (MeshError.Degenerate, "GLTF_ENCODE_NONFINITE",
        "cannot serialize non-finite floating-point value to glTF JSON")
    else if Real.== (x, 0.0) then Json.Number "0"
    else
      let
        val s = Real.fmt (StringCvt.GEN (SOME 9)) x
        (* Replace SML '~' unary minus with '-' and 'E' if needed *)
        val s1 = String.map (fn #"~" => #"-" | c => c) s
      in
        Json.Number s1
      end

  fun jsonVec2 (x, y) = Json.Array [fmtReal x, fmtReal y]
  fun jsonVec3 (x, y, z) = Json.Array [fmtReal x, fmtReal y, fmtReal z]
  fun jsonVec4 (x, y, z, w) = Json.Array [fmtReal x, fmtReal y, fmtReal z, fmtReal w]

  fun optPair (k : string, vOpt : Json.value option) : (string * Json.value) list =
    case vOpt of NONE => [] | SOME v => [(k, v)]

  fun wrapModeToInt (w : MeshScene.wrap_mode) : int =
    case w of
      MeshScene.WrapRepeat => 10497
    | MeshScene.WrapClampToEdge => 33071
    | MeshScene.WrapMirroredRepeat => 33648

  fun filterModeToInt (f : MeshScene.filter_mode) : int =
    case f of
      MeshScene.FilterNearest => 9728
    | MeshScene.FilterLinear => 9729
    | MeshScene.FilterNearestMipmapNearest => 9984
    | MeshScene.FilterLinearMipmapNearest => 9985
    | MeshScene.FilterNearestMipmapLinear => 9986
    | MeshScene.FilterLinearMipmapLinear => 9987

  fun clampInt (x, lo, hi) = if x < lo then lo else if x > hi then hi else x

  fun encodeImageToBytes (codec : image_codec, img : Image.t) : Word8Vector.vector * string =
    case codec of
      EncodePng => (Png.encode img, "image/png")
    | EncodeJpeg {quality} =>
        let
          val q = clampInt (quality, 1, 100)
          val jOpts = {
            quality = q,
            subsampling = #subsampling Jpeg.defaultEncodeOptions,
            progressive = false,
            optimizeHuffman = true,
            restartInterval = 0,
            dct = #dct Jpeg.defaultEncodeOptions,
            customQuantTables = NONE,
            metadata = Jpeg.defaultMetadata
          }
        in
          (Jpeg.encodeWith jOpts img, "image/jpeg")
        end

  fun encode (opts : write_options) (asset : gltf_asset) : Word8Vector.vector =
    let
      val sc = #scene asset
      val binBuf = ByteBuf.new 4096
      val bufferViews = ref ([] : Json.value list)
      val bvCountRef = ref 0
      val accessors = ref ([] : Json.value list)
      val accCountRef = ref 0
      val hasMeshoptRef = ref false
      val meshoptFallbackBytesRef = ref 0
      val extUsedSet = ref ([] : string list)
      val extReqSet = ref ([] : string list)

      fun addExtUsed e =
        if List.exists (fn x => x = e) (!extUsedSet) then ()
        else extUsedSet := e :: (!extUsedSet)

      fun addExtReq e =
        (addExtUsed e;
         if List.exists (fn x => x = e) (!extReqSet) then ()
         else extReqSet := e :: (!extReqSet))

      fun pushBinBytes (bytes : Word8Vector.vector, targetOpt : int option, strideOpt : int option) : int =
        let
          val () = ByteBuf.padAlign (binBuf, 4)
          val off = ByteBuf.length binBuf
          val len = Word8Vector.length bytes
          val () = ByteBuf.pushBytes (binBuf, bytes)
          val () = ByteBuf.padAlign (binBuf, 4)
          val bvIdx = !bvCountRef
          val () = bvCountRef := bvIdx + 1
          val fields =
            [("buffer", Json.int 0), ("byteOffset", Json.int off), ("byteLength", Json.int len)]
            @ optPair ("byteStride", Option.map Json.int strideOpt)
            @ optPair ("target", Option.map Json.int targetOpt)
        in
          bufferViews := Json.Object fields :: (!bufferViews);
          bvIdx
        end

      fun pushMeshoptBytes (rawBytes : Word8Vector.vector,
                            count : int,
                            stride : int,
                            mode : MeshOptCodec.mode,
                            filter : MeshOptCodec.filter,
                            targetOpt : int option) : int =
        let
          val () = addExtReq "EXT_meshopt_compression"
          val () = hasMeshoptRef := true
          val compressed = MeshOptCodec.encodeBuffer {
            count = count,
            byteStride = stride,
            mode = mode,
            filter = filter,
            version = 1
          } rawBytes
          val () = ByteBuf.padAlign (binBuf, 4)
          val off = ByteBuf.length binBuf
          val cLen = Word8Vector.length compressed
          val () = ByteBuf.pushBytes (binBuf, compressed)
          val () = ByteBuf.padAlign (binBuf, 4)
          val uncompLen = count * stride
          val () =
            if uncompLen > !meshoptFallbackBytesRef then meshoptFallbackBytesRef := uncompLen else ()
          val modeStr =
            case mode of
              MeshOptCodec.ModeAttributes => "ATTRIBUTES"
            | MeshOptCodec.ModeTriangles => "TRIANGLES"
            | MeshOptCodec.ModeIndices => "INDICES"
          val filterStr =
            case filter of
              MeshOptCodec.FilterNone => NONE
            | MeshOptCodec.FilterOctahedral => SOME "OCTAHEDRAL"
            | MeshOptCodec.FilterQuaternion => SOME "QUATERNION"
            | MeshOptCodec.FilterExponential => SOME "EXPONENTIAL"
          val extFields =
            [("buffer", Json.int 0),
             ("byteOffset", Json.int off),
             ("byteLength", Json.int cLen),
             ("byteStride", Json.int stride),
             ("mode", Json.String modeStr),
             ("count", Json.int count)]
            @ optPair ("filter", Option.map Json.String filterStr)
          (* Point fallback bufferView at fallback buffer 1 so bufferView.byteLength <= buffer.byteLength *)
          val bvFields =
            [("buffer", Json.int 1),
             ("byteOffset", Json.int 0),
             ("byteLength", Json.int uncompLen)]
            @ optPair ("byteStride", if mode = MeshOptCodec.ModeAttributes then SOME (Json.int stride) else NONE)
            @ optPair ("target", Option.map Json.int targetOpt)
            @ [("extensions", Json.Object [("EXT_meshopt_compression", Json.Object extFields)])]
          val bvIdx = !bvCountRef
          val () = bvCountRef := bvIdx + 1
        in
          bufferViews := Json.Object bvFields :: (!bufferViews);
          bvIdx
        end

      fun addAccessor (bvOpt : int option,
                       compType : int,
                       normalized : bool,
                       count : int,
                       tyStr : string,
                       minMaxOpt : (real list * real list) option) : int =
        let
          val idx = !accCountRef
          val () = accCountRef := idx + 1
          val fields =
            optPair ("bufferView", Option.map Json.int bvOpt)
            @ [("componentType", Json.int compType)]
            @ (if normalized then [("normalized", Json.Bool true)] else [])
            @ [("count", Json.int count), ("type", Json.String tyStr)]
            @ (case minMaxOpt of
                 NONE => []
               | SOME (mn, mx) =>
                   [("min", Json.Array (List.map fmtReal mn)),
                    ("max", Json.Array (List.map fmtReal mx))])
        in
          accessors := Json.Object fields :: (!accessors);
          idx
        end

      fun packRealVecF32 (rv : RealVector.vector) : Word8Vector.vector =
        let
          val n = RealVector.length rv
          val b = ByteBuf.new (4 * n)
          fun lp i =
            if i >= n then ()
            else (ByteBuf.pushF32LE (b, RealVector.sub (rv, i)); lp (i + 1))
        in
          lp 0;
          ByteBuf.toVector b
        end

      fun packIndices (iv : int vector, vCount : int) : Word8Vector.vector * int * int =
        let
          val n = Vector.length iv
        in
          if vCount <= 65535 then
            let
              val b = ByteBuf.new (2 * n)
              fun lp i =
                if i >= n then ()
                else (ByteBuf.pushU16LE (b, Vector.sub (iv, i)); lp (i + 1))
            in
              lp 0;
              (ByteBuf.toVector b, 5123, 2)
            end
          else
            let
              val b = ByteBuf.new (4 * n)
              fun lp i =
                if i >= n then ()
                else (ByteBuf.pushU32LE (b, Word32.fromInt (Vector.sub (iv, i))); lp (i + 1))
            in
              lp 0;
              (ByteBuf.toVector b, 5125, 4)
            end
        end

      fun computeMinMax (rv : RealVector.vector, count : int, comps : int) : (real list * real list) option =
        if count <= 0 then NONE
        else
          let
            val mn = Array.tabulate (comps, fn c => RealVector.sub (rv, c))
            val mx = Array.tabulate (comps, fn c => RealVector.sub (rv, c))
            fun lp i =
              if i >= count then ()
              else
                let
                  fun cl c =
                    if c >= comps then ()
                    else
                      let val v = RealVector.sub (rv, i * comps + c)
                      in
                        if v < Array.sub (mn, c) then Array.update (mn, c, v) else ();
                        if v > Array.sub (mx, c) then Array.update (mx, c, v) else ();
                        cl (c + 1)
                      end
                in
                  cl 0; lp (i + 1)
                end
            val () = lp 1
          in
            SOME (List.tabulate (comps, fn c => Array.sub (mn, c)),
                  List.tabulate (comps, fn c => Array.sub (mx, c)))
          end

      fun packQuantizedPositionsI16 (rv : RealVector.vector, vCount : int)
          : Word8Vector.vector * Geom3d.vec3 * Geom3d.vec3 * (real list * real list) =
        let
          val () = addExtReq "KHR_mesh_quantization"
          val (mnL, mxL) =
            case computeMinMax (rv, vCount, 3) of
              SOME p => p
            | NONE => ([0.0, 0.0, 0.0], [0.0, 0.0, 0.0])
          val (minX, minY, minZ) = case mnL of [a, b, c] => (a, b, c) | _ => (0.0, 0.0, 0.0)
          val (maxX, maxY, maxZ) = case mxL of [a, b, c] => (a, b, c) | _ => (0.0, 0.0, 0.0)
          val cx = 0.5 * (minX + maxX)
          val cy = 0.5 * (minY + maxY)
          val cz = 0.5 * (minZ + maxZ)
          val hx = Real.max (0.5 * (maxX - minX), 1.0e~6)
          val hy = Real.max (0.5 * (maxY - minY), 1.0e~6)
          val hz = Real.max (0.5 * (maxZ - minZ), 1.0e~6)
          val arr = Word8Array.array (8 * vCount, 0w0) (* 4 * 2 bytes stride = 8, or 6 bytes padded to 4-byte stride = 8 *)
          fun quant (v, c, h) =
            let
              val u = (v - c) / h
              val q = clampInt (Real.round (u * 32767.0), ~32767, 32767)
            in
              q
            end
          val qMinX = ref 32767 val qMinY = ref 32767 val qMinZ = ref 32767
          val qMaxX = ref ~32767 val qMaxY = ref ~32767 val qMaxZ = ref ~32767
          fun lp i =
            if i >= vCount then ()
            else
              let
                val qx = quant (RealVector.sub (rv, 3 * i), cx, hx)
                val qy = quant (RealVector.sub (rv, 3 * i + 1), cy, hy)
                val qz = quant (RealVector.sub (rv, 3 * i + 2), cz, hz)
              in
                if qx < !qMinX then qMinX := qx else ();
                if qy < !qMinY then qMinY := qy else ();
                if qz < !qMinZ then qMinZ := qz else ();
                if qx > !qMaxX then qMaxX := qx else ();
                if qy > !qMaxY then qMaxY := qy else ();
                if qz > !qMaxZ then qMaxZ := qz else ();
                Binary.setI16LE (arr, 8 * i, qx);
                Binary.setI16LE (arr, 8 * i + 2, qy);
                Binary.setI16LE (arr, 8 * i + 4, qz);
                lp (i + 1)
              end
          val () = lp 0
          val nMin = [Real.fromInt (!qMinX) / 32767.0, Real.fromInt (!qMinY) / 32767.0, Real.fromInt (!qMinZ) / 32767.0]
          val nMax = [Real.fromInt (!qMaxX) / 32767.0, Real.fromInt (!qMaxY) / 32767.0, Real.fromInt (!qMaxZ) / 32767.0]
        in
          (Word8Array.vector arr, Geom3d.vec3 (cx, cy, cz), Geom3d.vec3 (hx, hy, hz), (nMin, nMax))
        end

      fun packOctahedralNormalsI8 (ns : RealVector.vector, vCount : int) : Word8Vector.vector =
        let
          val () = addExtReq "KHR_mesh_quantization"
          val arr = Word8Array.array (4 * vCount, 0w0)
          fun lp i =
            if i >= vCount then ()
            else
              let
                val x = clampInt (Real.round (RealVector.sub (ns, 3 * i) * 127.0), ~127, 127)
                val y = clampInt (Real.round (RealVector.sub (ns, 3 * i + 1) * 127.0), ~127, 127)
                val z = clampInt (Real.round (RealVector.sub (ns, 3 * i + 2) * 127.0), ~127, 127)
              in
                Binary.setI8 (arr, 4 * i, x);
                Binary.setI8 (arr, 4 * i + 1, y);
                Binary.setI8 (arr, 4 * i + 2, z);
                lp (i + 1)
              end
        in
          lp 0;
          Word8Array.vector arr
        end

      fun emitAttribute (attrName : string,
                         bvOpt : int option,
                         compType : int,
                         normalized : bool,
                         count : int,
                         tyStr : string,
                         minMaxOpt : (real list * real list) option) : string * Json.value =
        (attrName, Json.int (addAccessor (bvOpt, compType, normalized, count, tyStr, minMaxOpt)))

      (* If quantizePositions is true and mesh can be TRS-adjusted, track per-mesh scale/offset *)
      val nMeshes = Vector.length (#meshes sc)
      val meshQuantXform : Geom3d.mat4 option array = Array.array (nMeshes, NONE)

      fun encodePrim (meshIdx : int, primMesh : Mesh.t, matIdOpt : int option, allowQuant : bool) : Json.value =
        let
          val raw = Mesh.toRaw primMesh
          val vCount = Mesh.vertexCount primMesh
          val tCount = Mesh.triangleCount primMesh
          val posVec = #positions raw
          val idxVec = #indices raw
          val canQuantPos =
            allowQuant
            andalso #quantizePositions opts
            andalso Vector.length (#morphTargets raw) = 0
            andalso not (isSome (#joints raw))
            andalso vCount > 0
        in
          case #compression opts of
            CompressDraco dOpts =>
              let
                val () = addExtReq "KHR_draco_mesh_compression"
                val dracoMesh =
                  case #method dOpts of
                    MeshDraco.MethodEdgeBreaker =>
                      if tCount > 0 then MeshRepair.removeUnreferencedVertices primMesh else primMesh
                  | _ => primMesh
                val dRaw = Mesh.toRaw dracoMesh
                val dVCount = Mesh.vertexCount dracoMesh
                val dTCount = Mesh.triangleCount dracoMesh
                val {bytes = drcBytes, attrIds} = MeshDraco.encodeMesh dOpts dracoMesh
                val bvIdx = pushBinBytes (drcBytes, NONE, NONE)
                val posMinMax = computeMinMax (#positions dRaw, dVCount, 3)
                fun customAttrInfo aName =
                  case List.find (fn (k, _) => k = aName) (#customVertexAttrs dRaw) of
                    NONE => (5126, false, "VEC3", NONE)
                  | SOME (_, Mesh.CustomReal {components, ...}) =>
                      let val tyStr = case components of 1 => "SCALAR" | 2 => "VEC2" | 3 => "VEC3" | _ => "VEC4"
                      in (5126, false, tyStr, NONE) end
                  | SOME (_, Mesh.CustomInt {components, ...}) =>
                      let val tyStr = case components of 1 => "SCALAR" | 2 => "VEC2" | 3 => "VEC3" | _ => "VEC4"
                      in (5125, false, tyStr, NONE) end
                val attrPairs =
                  List.map (fn (aName, _) =>
                    let
                      val (ct, norm, tyStr, mm) =
                        case aName of
                          "POSITION" => (5126, false, "VEC3", posMinMax)
                        | "NORMAL" => (5126, false, "VEC3", NONE)
                        | "TANGENT" => (5126, false, "VEC4", NONE)
                        | "TEXCOORD_0" => (5126, false, "VEC2", NONE)
                        | "TEXCOORD_1" => (5126, false, "VEC2", NONE)
                        | "COLOR_0" => (5126, false, "VEC4", NONE)
                        | "JOINTS_0" => (5123, false, "VEC4", NONE)
                        | "WEIGHTS_0" => (5126, false, "VEC4", NONE)
                        | _ => customAttrInfo aName
                    in
                      emitAttribute (aName, NONE, ct, norm, dVCount, tyStr, mm)
                    end) attrIds
                val idxAcc = addAccessor (NONE, if dVCount <= 65535 then 5123 else 5125, false, 3 * dTCount, "SCALAR", NONE)
                val dracoExt = Json.Object [
                  ("bufferView", Json.int bvIdx),
                  ("attributes", Json.Object (List.map (fn (k, u) => (k, Json.int u)) attrIds))
                ]
                val primFields =
                  [("attributes", Json.Object attrPairs),
                   ("indices", Json.int idxAcc),
                   ("mode", Json.int 4),
                   ("extensions", Json.Object [("KHR_draco_mesh_compression", dracoExt)])]
                  @ optPair ("material", Option.map Json.int matIdOpt)
              in
                Json.Object primFields
              end
          | _ =>
              let
                val isMeshopt =
                  case #compression opts of CompressMeshopt _ => true | _ => false
                val filterNorms =
                  case #compression opts of CompressMeshopt {filterNormals} => filterNormals | _ => false
                fun writeVertAttr (rawBytes, stride, compType, norm, tyStr, mmOpt, useOct) =
                  let
                    val bv =
                      if isMeshopt then
                        pushMeshoptBytes (rawBytes, vCount, stride, MeshOptCodec.ModeAttributes,
                          if useOct then MeshOptCodec.FilterOctahedral else MeshOptCodec.FilterNone,
                          SOME 34962)
                      else
                        pushBinBytes (rawBytes, SOME 34962, if stride <> 12 andalso stride <> 8 andalso stride <> 16 then SOME stride else NONE)
                  in
                    addAccessor (SOME bv, compType, norm, vCount, tyStr, mmOpt)
                  end
                val posAcc =
                  if canQuantPos then
                    let
                      val (qBytes, center, halfExt, qMm) = packQuantizedPositionsI16 (posVec, vCount)
                      val () = Array.update (meshQuantXform, meshIdx,
                        SOME (Geom3d.mat4Compose {translation = center, rotation = Geom3d.quatIdentity, scale = halfExt}))
                      val bv =
                        if isMeshopt then
                          pushMeshoptBytes (qBytes, vCount, 8, MeshOptCodec.ModeAttributes, MeshOptCodec.FilterNone, SOME 34962)
                        else
                          pushBinBytes (qBytes, SOME 34962, SOME 8)
                    in
                      addAccessor (SOME bv, 5122, true, vCount, "VEC3", SOME qMm)
                    end
                  else
                    writeVertAttr (packRealVecF32 posVec, 12, 5126, false, "VEC3", computeMinMax (posVec, vCount, 3), false)

                val attrList = ref [("POSITION", Json.int posAcc)]
                val () =
                  case #normals raw of
                    NONE => ()
                  | SOME ns =>
                      let
                        val nAcc =
                          if filterNorms then
                            writeVertAttr (packOctahedralNormalsI8 (ns, vCount), 4, 5120, true, "VEC3", NONE, true)
                          else
                            writeVertAttr (packRealVecF32 ns, 12, 5126, false, "VEC3", NONE, false)
                      in
                        attrList := ("NORMAL", Json.int nAcc) :: (!attrList)
                      end
                val () =
                  case #tangents raw of
                    NONE => ()
                  | SOME ts =>
                      let val tAcc = writeVertAttr (packRealVecF32 ts, 16, 5126, false, "VEC4", NONE, false)
                      in attrList := ("TANGENT", Json.int tAcc) :: (!attrList) end
                val () =
                  case #texcoords0 raw of
                    NONE => ()
                  | SOME uvs =>
                      let val uAcc = writeVertAttr (packRealVecF32 uvs, 8, 5126, false, "VEC2", NONE, false)
                      in attrList := ("TEXCOORD_0", Json.int uAcc) :: (!attrList) end
                val () =
                  case #texcoords1 raw of
                    NONE => ()
                  | SOME uvs =>
                      let val uAcc = writeVertAttr (packRealVecF32 uvs, 8, 5126, false, "VEC2", NONE, false)
                      in attrList := ("TEXCOORD_1", Json.int uAcc) :: (!attrList) end
                val () =
                  case #colors raw of
                    NONE => ()
                  | SOME cols =>
                      let val cAcc = writeVertAttr (packRealVecF32 cols, 16, 5126, false, "VEC4", NONE, false)
                      in attrList := ("COLOR_0", Json.int cAcc) :: (!attrList) end
                val () =
                  case #joints raw of
                    NONE => ()
                  | SOME js =>
                      let
                        val n = Vector.length js
                        val b = ByteBuf.new (2 * n)
                        val () = Vector.app (fn j => ByteBuf.pushU16LE (b, clampInt (j, 0, 65535))) js
                        val jAcc = writeVertAttr (ByteBuf.toVector b, 8, 5123, false, "VEC4", NONE, false)
                      in
                        attrList := ("JOINTS_0", Json.int jAcc) :: (!attrList)
                      end
                val () =
                  case #weights raw of
                    NONE => ()
                  | SOME ws =>
                      let val wAcc = writeVertAttr (packRealVecF32 ws, 16, 5126, false, "VEC4", NONE, false)
                      in attrList := ("WEIGHTS_0", Json.int wAcc) :: (!attrList) end
                val () =
                  List.app (fn (k, ca) =>
                    let
                      val attrName = if String.isPrefix "_" k then k else "_" ^ k
                    in
                      case ca of
                        Mesh.CustomReal {components, data} =>
                          if components >= 1 andalso components <= 4 then
                            let
                              val tyStr = case components of 1 => "SCALAR" | 2 => "VEC2" | 3 => "VEC3" | _ => "VEC4"
                              val cAcc = writeVertAttr (packRealVecF32 data, 4 * components, 5126, false, tyStr, NONE, false)
                            in
                              attrList := (attrName, Json.int cAcc) :: (!attrList)
                            end
                          else ()
                      | Mesh.CustomInt _ => ()
                    end) (#customVertexAttrs raw)

                val idxAccOpt =
                  if tCount = 0 then NONE
                  else
                    let
                      val (idxBytes, idxCt, idxSize) = packIndices (idxVec, vCount)
                      val idxBv =
                        if isMeshopt then
                          pushMeshoptBytes (idxBytes, 3 * tCount, idxSize, MeshOptCodec.ModeTriangles, MeshOptCodec.FilterNone, SOME 34963)
                        else
                          pushBinBytes (idxBytes, SOME 34963, NONE)
                    in
                      SOME (addAccessor (SOME idxBv, idxCt, false, 3 * tCount, "SCALAR", NONE))
                    end

                val targetsJson =
                  if Vector.length (#morphTargets raw) = 0 then NONE
                  else
                    let
                      val tList =
                        List.tabulate (Vector.length (#morphTargets raw), fn ti =>
                          let
                            val mt = Vector.sub (#morphTargets raw, ti)
                            val dp = #positionDeltas mt
                            val dpBv = pushBinBytes (packRealVecF32 dp, SOME 34962, NONE)
                            val dpAcc = addAccessor (SOME dpBv, 5126, false, vCount, "VEC3", computeMinMax (dp, vCount, 3))
                            val tFields = ref [("POSITION", Json.int dpAcc)]
                            val () =
                              case #normalDeltas mt of
                                NONE => ()
                              | SOME dn =>
                                  let
                                    val dnBv = pushBinBytes (packRealVecF32 dn, SOME 34962, NONE)
                                    val dnAcc = addAccessor (SOME dnBv, 5126, false, vCount, "VEC3", NONE)
                                  in
                                    tFields := ("NORMAL", Json.int dnAcc) :: (!tFields)
                                  end
                            val () =
                              case #tangentDeltas mt of
                                NONE => ()
                              | SOME dt =>
                                  let
                                    val dtBv = pushBinBytes (packRealVecF32 dt, SOME 34962, NONE)
                                    val dtAcc = addAccessor (SOME dtBv, 5126, false, vCount, "VEC3", NONE)
                                  in
                                    tFields := ("TANGENT", Json.int dtAcc) :: (!tFields)
                                  end
                          in
                            Json.Object (List.rev (!tFields))
                          end)
                    in
                      SOME (Json.Array tList)
                    end

                val primFields =
                  [("attributes", Json.Object (List.rev (!attrList)))]
                  @ optPair ("indices", Option.map Json.int idxAccOpt)
                  @ optPair ("material", Option.map Json.int matIdOpt)
                  @ [("mode", Json.int 4)]
                  @ optPair ("targets", targetsJson)
              in
                Json.Object primFields
              end
        end

      val meshesJson =
        Vector.foldli (fn (mi, m, acc) =>
          let
            val nMats = Vector.length (#materials sc)
            val matIdsOpt = Mesh.materialIds m
            val hasMultiMat =
              case matIdsOpt of
                NONE => false
              | SOME mids =>
                  let
                    val n = Vector.length mids
                  in
                    n > 0 andalso
                    let
                      val first = Vector.sub (mids, 0)
                      fun diff i =
                        if i >= n then false
                        else if Vector.sub (mids, i) <> first then true
                        else diff (i + 1)
                    in diff 1 end
                  end
            val prims =
              if hasMultiMat then
                List.map (fn (mid, subM) =>
                  encodePrim (mi, subM, if nMats > 0 andalso mid < nMats then SOME mid else NONE, false))
                  (Mesh.splitByMaterial m)
              else
                let
                  val matIdOpt =
                    case matIdsOpt of
                      SOME mids =>
                        if Vector.length mids > 0 andalso nMats > 0 andalso Vector.sub (mids, 0) < nMats
                        then SOME (Vector.sub (mids, 0))
                        else NONE
                    | NONE => if nMats > 0 then SOME 0 else NONE
                in
                  [encodePrim (mi, m, matIdOpt, true)]
                end
            val tNames =
              Vector.foldr (fn (mt, a) =>
                case #name mt of SOME s => Json.String s :: a | NONE => a) [] (Mesh.morphTargets m)
            val extrasOpt =
              if null tNames then NONE
              else SOME (Json.Object [("targetNames", Json.Array tNames)])
            val fields =
              optPair ("name", Option.map Json.String (Mesh.name m))
              @ [("primitives", Json.Array prims)]
              @ optPair ("extras", extrasOpt)
          in
            Json.Object fields :: acc
          end) [] (#meshes sc)
      val meshesList = List.rev meshesJson

      (* Images *)
      val nSlots = Int.max (Vector.length (#images sc), Vector.length (#images asset))
      val imagesList =
        List.tabulate (nSlots, fn i =>
          let
            val slotOpt =
              if i < Vector.length (#images sc) then SOME (Vector.sub (#images sc, i)) else NONE
            val imgOpt =
              if i < Vector.length (#images asset) then Vector.sub (#images asset, i) else NONE
            val nameOpt = Option.mapPartial #name slotOpt
          in
            case imgOpt of
              SOME img =>
                let
                  val (imgBytes, mimeStr) = encodeImageToBytes (#imageCodec opts, img)
                in
                  if not (#binaryGlb opts) andalso #embedDataUris opts then
                    let
                      val dataUri = "data:" ^ mimeStr ^ ";base64," ^ Base64.encode imgBytes
                      val fields =
                        optPair ("name", Option.map Json.String nameOpt)
                        @ [("uri", Json.String dataUri)]
                    in
                      Json.Object fields
                    end
                  else
                    let
                      val bv = pushBinBytes (imgBytes, NONE, NONE)
                      val fields =
                        optPair ("name", Option.map Json.String nameOpt)
                        @ [("bufferView", Json.int bv), ("mimeType", Json.String mimeStr)]
                    in
                      Json.Object fields
                    end
                end
            | NONE =>
                (case slotOpt of
                   NONE => Json.Object []
                 | SOME slot =>
                     let
                       val fields =
                         optPair ("name", Option.map Json.String (#name slot))
                         @ optPair ("uri", Option.map Json.String (#uri slot))
                         @ optPair ("mimeType", Option.map Json.String (#mimeType slot))
                     in
                       Json.Object fields
                     end)
          end)

      (* Samplers *)
      val samplersList =
        Vector.foldr (fn (s : MeshScene.sampler, acc) =>
          let
            val fields =
              optPair ("magFilter", Option.map (fn f => Json.int (filterModeToInt f)) (#magFilter s))
              @ optPair ("minFilter", Option.map (fn f => Json.int (filterModeToInt f)) (#minFilter s))
              @ [("wrapS", Json.int (wrapModeToInt (#wrapS s))),
                 ("wrapT", Json.int (wrapModeToInt (#wrapT s)))]
          in
            Json.Object fields :: acc
          end) [] (#samplers sc)

      (* Textures *)
      val texturesList =
        Vector.foldr (fn (t : MeshScene.texture_slot, acc) =>
          let
            val fields =
              optPair ("name", Option.map Json.String (#name t))
              @ optPair ("sampler", Option.map Json.int (#samplerIndex t))
              @ [("source", Json.int (#imageIndex t))]
          in
            Json.Object fields :: acc
          end) [] (#textures sc)

      (* Materials *)
      fun encodeTexInfo (ti : MeshScene.texture_info, scaleNameOpt : string option) : Json.value =
        let
          val extOpt =
            case #transform ti of
              NONE => NONE
            | SOME xf =>
                let
                  val () = addExtUsed "KHR_texture_transform"
                  val (ox, oy) = #offset xf
                  val (sx, sy) = #scale xf
                  val xfFields =
                    [("offset", jsonVec2 (ox, oy)),
                     ("rotation", fmtReal (#rotationRad xf)),
                     ("scale", jsonVec2 (sx, sy))]
                    @ optPair ("texCoord", Option.map Json.int (#texCoord xf))
                in
                  SOME (Json.Object [("KHR_texture_transform", Json.Object xfFields)])
                end
          val scPair =
            case scaleNameOpt of
              NONE => []
            | SOME sn => if Real.== (#scale ti, 1.0) then [] else [(sn, fmtReal (#scale ti))]
          val fields =
            [("index", Json.int (#textureIndex ti)),
             ("texCoord", Json.int (#texCoord ti))]
            @ scPair
            @ optPair ("extensions", extOpt)
        in
          Json.Object fields
        end

      val materialsList =
        Vector.foldr (fn (mat : MeshScene.pbr_material, acc) =>
          let
            val pbrFields =
              [("baseColorFactor", jsonVec4 (#baseColorFactor mat)),
               ("metallicFactor", fmtReal (#metallicFactor mat)),
               ("roughnessFactor", fmtReal (#roughnessFactor mat))]
              @ optPair ("baseColorTexture", Option.map (fn t => encodeTexInfo (t, NONE)) (#baseColorTexture mat))
              @ optPair ("metallicRoughnessTexture", Option.map (fn t => encodeTexInfo (t, NONE)) (#metallicRoughnessTexture mat))
            val (alphaStr, alphaCutOpt) =
              case #alphaMode mat of
                MeshScene.AlphaOpaque => ("OPAQUE", NONE)
              | MeshScene.AlphaMask c => ("MASK", SOME c)
              | MeshScene.AlphaBlend => ("BLEND", NONE)
            val matExts = ref ([] : (string * Json.value) list)
            val () =
              if #unlit mat then
                (addExtUsed "KHR_materials_unlit";
                 matExts := ("KHR_materials_unlit", Json.Object []) :: (!matExts))
              else ()
            val () =
              if not (Real.== (#emissiveStrength mat, 1.0)) then
                (addExtUsed "KHR_materials_emissive_strength";
                 matExts := ("KHR_materials_emissive_strength",
                   Json.Object [("emissiveStrength", fmtReal (#emissiveStrength mat))]) :: (!matExts))
              else ()
            val () =
              if not (Real.== (#ior mat, 1.5)) then
                (addExtUsed "KHR_materials_ior";
                 matExts := ("KHR_materials_ior", Json.Object [("ior", fmtReal (#ior mat))]) :: (!matExts))
              else ()
            val (sr, sg, sb) = #specularColorFactor mat
            val () =
              if not (Real.== (#specularFactor mat, 1.0))
                 orelse not (Real.== (sr, 1.0) andalso Real.== (sg, 1.0) andalso Real.== (sb, 1.0))
              then
                (addExtUsed "KHR_materials_specular";
                 matExts := ("KHR_materials_specular",
                   Json.Object [
                     ("specularFactor", fmtReal (#specularFactor mat)),
                     ("specularColorFactor", jsonVec3 (#specularColorFactor mat))
                   ]) :: (!matExts))
              else ()
            val () =
              if #transmissionFactor mat > 0.0 then
                (addExtUsed "KHR_materials_transmission";
                 matExts := ("KHR_materials_transmission",
                   Json.Object [("transmissionFactor", fmtReal (#transmissionFactor mat))]) :: (!matExts))
              else ()
            val () =
              if #clearcoatFactor mat > 0.0 orelse #clearcoatRoughnessFactor mat > 0.0 then
                (addExtUsed "KHR_materials_clearcoat";
                 matExts := ("KHR_materials_clearcoat",
                   Json.Object [
                     ("clearcoatFactor", fmtReal (#clearcoatFactor mat)),
                     ("clearcoatRoughnessFactor", fmtReal (#clearcoatRoughnessFactor mat))
                   ]) :: (!matExts))
              else ()
            val (shr, shg, shb) = #sheenColorFactor mat
            val () =
              if #sheenRoughnessFactor mat > 0.0
                 orelse not (Real.== (shr, 0.0) andalso Real.== (shg, 0.0) andalso Real.== (shb, 0.0))
              then
                (addExtUsed "KHR_materials_sheen";
                 matExts := ("KHR_materials_sheen",
                   Json.Object [
                     ("sheenColorFactor", jsonVec3 (#sheenColorFactor mat)),
                     ("sheenRoughnessFactor", fmtReal (#sheenRoughnessFactor mat))
                   ]) :: (!matExts))
              else ()
            val fields =
              optPair ("name", Option.map Json.String (#name mat))
              @ [("pbrMetallicRoughness", Json.Object pbrFields)]
              @ optPair ("normalTexture", Option.map (fn t => encodeTexInfo (t, SOME "scale")) (#normalTexture mat))
              @ optPair ("occlusionTexture", Option.map (fn t => encodeTexInfo (t, SOME "strength")) (#occlusionTexture mat))
              @ optPair ("emissiveTexture", Option.map (fn t => encodeTexInfo (t, NONE)) (#emissiveTexture mat))
              @ [("emissiveFactor", jsonVec3 (#emissiveFactor mat)),
                 ("alphaMode", Json.String alphaStr)]
              @ optPair ("alphaCutoff", Option.map fmtReal alphaCutOpt)
              @ (if #doubleSided mat then [("doubleSided", Json.Bool true)] else [])
              @ (if null (!matExts) then [] else [("extensions", Json.Object (List.rev (!matExts)))])
          in
            Json.Object fields :: acc
          end) [] (#materials sc)

      (* Cameras *)
      val camerasList =
        Vector.foldr (fn (cam : MeshScene.scene_camera, acc) =>
          let
            val obj =
              case cam of
                MeshScene.CameraPerspective {name, fovYRad, aspect, zNear, zFar} =>
                  let
                    val pFields =
                      [("yfov", fmtReal fovYRad), ("znear", fmtReal zNear)]
                      @ optPair ("aspectRatio", Option.map fmtReal aspect)
                      @ optPair ("zfar", Option.map fmtReal zFar)
                    val fields =
                      optPair ("name", Option.map Json.String name)
                      @ [("type", Json.String "perspective"), ("perspective", Json.Object pFields)]
                  in Json.Object fields end
              | MeshScene.CameraOrthographic {name, xMag, yMag, zNear, zFar} =>
                  let
                    val oFields =
                      [("xmag", fmtReal xMag), ("ymag", fmtReal yMag),
                       ("znear", fmtReal zNear), ("zfar", fmtReal zFar)]
                    val fields =
                      optPair ("name", Option.map Json.String name)
                      @ [("type", Json.String "orthographic"), ("orthographic", Json.Object oFields)]
                  in Json.Object fields end
          in
            obj :: acc
          end) [] (#cameras sc)

      (* Lights *)
      val lightsList =
        Vector.foldr (fn (lgt : MeshScene.punctual_light, acc) =>
          let
            val () = addExtUsed "KHR_lights_punctual"
            val obj =
              case lgt of
                MeshScene.LightDirectional {name, color, intensity} =>
                  Json.Object (
                    optPair ("name", Option.map Json.String name)
                    @ [("type", Json.String "directional"),
                       ("color", jsonVec3 color),
                       ("intensity", fmtReal intensity)])
              | MeshScene.LightPoint {name, color, intensity, range} =>
                  Json.Object (
                    optPair ("name", Option.map Json.String name)
                    @ [("type", Json.String "point"),
                       ("color", jsonVec3 color),
                       ("intensity", fmtReal intensity)]
                    @ optPair ("range", Option.map fmtReal range))
              | MeshScene.LightSpot {name, color, intensity, range, innerConeRad, outerConeRad} =>
                  Json.Object (
                    optPair ("name", Option.map Json.String name)
                    @ [("type", Json.String "spot"),
                       ("color", jsonVec3 color),
                       ("intensity", fmtReal intensity)]
                    @ optPair ("range", Option.map fmtReal range)
                    @ [("spot", Json.Object [("innerConeAngle", fmtReal innerConeRad),
                                             ("outerConeAngle", fmtReal outerConeRad)])])
          in
            obj :: acc
          end) [] (#lights sc)

      (* Nodes *)
      val nodesList =
        Vector.foldr (fn (nd : MeshScene.scene_node, acc) =>
          let
            val quantMatOpt =
              case #meshIndex nd of
                SOME mi => Array.sub (meshQuantXform, mi)
              | NONE => NONE
            val foldQuantIntoInst =
              Option.isSome quantMatOpt andalso Option.isSome (#instanceTransforms nd)
            val effXform =
              case (foldQuantIntoInst, quantMatOpt) of
                (false, SOME qm) =>
                  MeshScene.TransformMatrix (Geom3d.mul4 (MeshScene.nodeToMat4 (#transform nd), qm))
              | _ => #transform nd
            val xformFields =
              case effXform of
                MeshScene.TransformTrs {translation = {dx, dy, dz}, rotation = {w, x, y, z}, scale = {dx = sx, dy = sy, dz = sz}} =>
                  [("translation", jsonVec3 (dx, dy, dz)),
                   ("rotation", jsonVec4 (x, y, z, w)),
                   ("scale", jsonVec3 (sx, sy, sz))]
              | MeshScene.TransformMatrix m =>
                  let val cols = Geom3d.toCols4 m
                  in [("matrix", Json.Array (List.tabulate (16, fn i => fmtReal (Vector.sub (cols, i)))))] end
            val nExts = ref ([] : (string * Json.value) list)
            val () =
              case #lightIndex nd of
                NONE => ()
              | SOME li =>
                  (addExtUsed "KHR_lights_punctual";
                   nExts := ("KHR_lights_punctual", Json.Object [("light", Json.int li)]) :: (!nExts))
            val () =
              case #instanceTransforms nd of
                NONE => ()
              | SOME insts =>
                  let
                    val () = addExtUsed "EXT_mesh_gpu_instancing"
                    val nInst = Vector.length insts
                    val tBuf = ByteBuf.new (12 * nInst)
                    val rBuf = ByteBuf.new (16 * nInst)
                    val sBuf = ByteBuf.new (12 * nInst)
                    val () = Vector.app (fn im0 =>
                      let
                        val im =
                          case (foldQuantIntoInst, quantMatOpt) of
                            (true, SOME qm) => Geom3d.mul4 (im0, qm)
                          | _ => im0
                        val {translation = {dx, dy, dz}, rotation = {w, x, y, z}, scale = {dx = sx, dy = sy, dz = sz}} =
                          case Geom3d.mat4Decompose im of
                            SOME trs => trs
                          | NONE => {translation = Geom3d.zeroVec3, rotation = Geom3d.quatIdentity, scale = Geom3d.vec3 (1.0, 1.0, 1.0)}
                      in
                        ByteBuf.pushF32LE (tBuf, dx); ByteBuf.pushF32LE (tBuf, dy); ByteBuf.pushF32LE (tBuf, dz);
                        ByteBuf.pushF32LE (rBuf, x); ByteBuf.pushF32LE (rBuf, y); ByteBuf.pushF32LE (rBuf, z); ByteBuf.pushF32LE (rBuf, w);
                        ByteBuf.pushF32LE (sBuf, sx); ByteBuf.pushF32LE (sBuf, sy); ByteBuf.pushF32LE (sBuf, sz)
                      end) insts
                    val tAcc = addAccessor (SOME (pushBinBytes (ByteBuf.toVector tBuf, NONE, NONE)), 5126, false, nInst, "VEC3", NONE)
                    val rAcc = addAccessor (SOME (pushBinBytes (ByteBuf.toVector rBuf, NONE, NONE)), 5126, false, nInst, "VEC4", NONE)
                    val sAcc = addAccessor (SOME (pushBinBytes (ByteBuf.toVector sBuf, NONE, NONE)), 5126, false, nInst, "VEC3", NONE)
                    val attrsObj = Json.Object [("TRANSLATION", Json.int tAcc), ("ROTATION", Json.int rAcc), ("SCALE", Json.int sAcc)]
                  in
                    nExts := ("EXT_mesh_gpu_instancing", Json.Object [("attributes", attrsObj)]) :: (!nExts)
                  end
            val childrenList = List.tabulate (Vector.length (#children nd), fn k => Json.int (Vector.sub (#children nd, k)))
            val fields =
              optPair ("name", Option.map Json.String (#name nd))
              @ xformFields
              @ (if null childrenList then [] else [("children", Json.Array childrenList)])
              @ optPair ("mesh", Option.map Json.int (#meshIndex nd))
              @ optPair ("skin", Option.map Json.int (#skinIndex nd))
              @ optPair ("camera", Option.map Json.int (#cameraIndex nd))
              @ (case #morphWeights nd of
                   NONE => []
                 | SOME ws => [("weights", Json.Array (List.tabulate (Vector.length ws, fn k => fmtReal (Vector.sub (ws, k)))))])
              @ (if null (!nExts) then [] else [("extensions", Json.Object (List.rev (!nExts)))])
          in
            Json.Object fields :: acc
          end) [] (#nodes sc)

      (* Skins *)
      val skinsList =
        Vector.foldr (fn (sk : MeshScene.skin, acc) =>
          let
            val nJ = Vector.length (#joints sk)
            val ibmAccOpt =
              if Vector.length (#inverseBindMatrices sk) = 0 then NONE
              else
                let
                  val b = ByteBuf.new (64 * Vector.length (#inverseBindMatrices sk))
                  val () = Vector.app (fn m =>
                    let val cols = Geom3d.toCols4 m
                    in Vector.app (fn x => ByteBuf.pushF32LE (b, x)) cols end) (#inverseBindMatrices sk)
                  val bv = pushBinBytes (ByteBuf.toVector b, NONE, NONE)
                in
                  SOME (addAccessor (SOME bv, 5126, false, Vector.length (#inverseBindMatrices sk), "MAT4", NONE))
                end
            val jList = List.tabulate (nJ, fn k => Json.int (Vector.sub (#joints sk, k)))
            val fields =
              optPair ("name", Option.map Json.String (#name sk))
              @ optPair ("skeleton", Option.map Json.int (#skeletonRoot sk))
              @ [("joints", Json.Array jList)]
              @ optPair ("inverseBindMatrices", Option.map Json.int ibmAccOpt)
          in
            Json.Object fields :: acc
          end) [] (#skins sc)

      (* Animations *)
      val animsList =
        Vector.foldr (fn (anim : MeshScene.animation, acc) =>
          let
            val sampList = ref ([] : Json.value list)
            val sampCountRef = ref 0
            val chanList = ref ([] : Json.value list)
            val () = Vector.app (fn ch =>
              let
                val tBv = pushBinBytes (packRealVecF32 (#times ch), NONE, NONE)
                val nT = RealVector.length (#times ch)
                val tAcc = addAccessor (SOME tBv, 5126, false, nT, "SCALAR", computeMinMax (#times ch, nT, 1))
                val vBv = pushBinBytes (packRealVecF32 (#values ch), NONE, NONE)
                val (tyStr, vCount) =
                  case #path ch of
                    MeshScene.AnimTranslation => ("VEC3", RealVector.length (#values ch) div 3)
                  | MeshScene.AnimScale => ("VEC3", RealVector.length (#values ch) div 3)
                  | MeshScene.AnimRotation => ("VEC4", RealVector.length (#values ch) div 4)
                  | MeshScene.AnimWeights => ("SCALAR", RealVector.length (#values ch))
                val vAcc = addAccessor (SOME vBv, 5126, false, vCount, tyStr, NONE)
                val interpStr =
                  case #interp ch of
                    MeshScene.AnimStep => "STEP"
                  | MeshScene.AnimLinear => "LINEAR"
                  | MeshScene.AnimCubicSpline => "CUBICSPLINE"
                val sampIdx = !sampCountRef
                val () = sampCountRef := sampIdx + 1
                val () = sampList := Json.Object [
                  ("input", Json.int tAcc),
                  ("interpolation", Json.String interpStr),
                  ("output", Json.int vAcc)
                ] :: (!sampList)
                val pathStr =
                  case #path ch of
                    MeshScene.AnimTranslation => "translation"
                  | MeshScene.AnimRotation => "rotation"
                  | MeshScene.AnimScale => "scale"
                  | MeshScene.AnimWeights => "weights"
              in
                chanList := Json.Object [
                  ("sampler", Json.int sampIdx),
                  ("target", Json.Object [("node", Json.int (#targetNode ch)), ("path", Json.String pathStr)])
                ] :: (!chanList)
              end) (#channels anim)
            val fields =
              optPair ("name", Option.map Json.String (#name anim))
              @ [("channels", Json.Array (List.rev (!chanList))),
                 ("samplers", Json.Array (List.rev (!sampList)))]
          in
            Json.Object fields :: acc
          end) [] (#animations sc)

      (* Finalize BIN buffer (+ spec-compliant EXT_meshopt_compression fallback buffer if needed) *)
      val () =
        if !hasMeshoptRef andalso ByteBuf.length binBuf = 0 then ByteBuf.pushZeros (binBuf, 4)
        else ()
      val binBytes = ByteBuf.toVector binBuf
      val hasBin = Word8Vector.length binBytes > 0
      val meshoptFallbackBuf =
        if !hasMeshoptRef then
          [Json.Object [
             ("byteLength", Json.int (Int.max (1, !meshoptFallbackBytesRef))),
             ("extensions", Json.Object [
                ("EXT_meshopt_compression", Json.Object [("fallback", Json.Bool true)])
              ])
           ]]
        else []
      val buffersList =
        if not hasBin then []
        else if #binaryGlb opts then
          Json.Object [("byteLength", Json.int (Word8Vector.length binBytes))] :: meshoptFallbackBuf
        else
          let
            val uri = "data:application/octet-stream;base64," ^ Base64.encode binBytes
          in
            Json.Object [("byteLength", Json.int (Word8Vector.length binBytes)), ("uri", Json.String uri)]
            :: meshoptFallbackBuf
          end

      val rootsList = List.tabulate (Vector.length (#roots sc), fn i => Json.int (Vector.sub (#roots sc, i)))
      val sceneObj =
        Json.Object (
          optPair ("name", Option.map Json.String (#name sc))
          @ [("nodes", Json.Array rootsList)]
        )

      val genStr = if #generator opts <> "" then #generator opts else Option.getOpt (#generator asset, "Rune MeshGltf 2.0")
      val assetObj =
        Json.Object (
          [("version", Json.String "2.0"),
           ("generator", Json.String genStr)]
          @ optPair ("copyright", Option.map Json.String (#copyright asset))
        )

      val rootExts =
        if null lightsList then []
        else [("KHR_lights_punctual", Json.Object [("lights", Json.Array lightsList)])]

      val gltfFields =
        [("asset", assetObj)]
        @ (if null (!extUsedSet) then [] else [("extensionsUsed", Json.Array (List.map Json.String (List.rev (!extUsedSet))))])
        @ (if null (!extReqSet) then [] else [("extensionsRequired", Json.Array (List.map Json.String (List.rev (!extReqSet))))])
        @ (if Vector.length (#nodes sc) = 0 andalso null rootsList then [] else [("scene", Json.int 0), ("scenes", Json.Array [sceneObj])])
        @ (if null nodesList then [] else [("nodes", Json.Array nodesList)])
        @ (if null meshesList then [] else [("meshes", Json.Array meshesList)])
        @ (if null materialsList then [] else [("materials", Json.Array materialsList)])
        @ (if null texturesList then [] else [("textures", Json.Array texturesList)])
        @ (if null imagesList then [] else [("images", Json.Array imagesList)])
        @ (if null samplersList then [] else [("samplers", Json.Array samplersList)])
        @ (if null camerasList then [] else [("cameras", Json.Array camerasList)])
        @ (if null skinsList then [] else [("skins", Json.Array skinsList)])
        @ (if null animsList then [] else [("animations", Json.Array animsList)])
        @ (if null (!accessors) then [] else [("accessors", Json.Array (List.rev (!accessors)))])
        @ (if null (!bufferViews) then [] else [("bufferViews", Json.Array (List.rev (!bufferViews)))])
        @ (if null buffersList then [] else [("buffers", Json.Array buffersList)])
        @ (if null rootExts then [] else [("extensions", Json.Object rootExts)])
        @ optPair ("extras", #extras asset)

      val jsonText =
        if #prettyJson opts andalso not (#binaryGlb opts) then
          Json.encodeIndented 2 (Json.Object gltfFields)
        else
          Json.encode (Json.Object gltfFields)
      val jsonBytes = Byte.stringToBytes jsonText
    in
      if not (#binaryGlb opts) then
        jsonBytes
      else
        let
          val jLen = Word8Vector.length jsonBytes
          val jPad = (4 - (jLen mod 4)) mod 4
          val jChunkLen = jLen + jPad
          val bLen = Word8Vector.length binBytes
          val bPad = (4 - (bLen mod 4)) mod 4
          val bChunkLen = if hasBin then bLen + bPad else 0
          val totalLen = 12 + 8 + jChunkLen + (if hasBin then 8 + bChunkLen else 0)
          val out = ByteBuf.new totalLen
          fun pushSpaces 0 = ()
            | pushSpaces k = (ByteBuf.pushByte (out, 0wx20); pushSpaces (k - 1))
        in
          ByteBuf.pushU32LE (out, glbMagic);
          ByteBuf.pushU32LE (out, 0w2);
          ByteBuf.pushU32LE (out, Word32.fromInt totalLen);
          ByteBuf.pushU32LE (out, Word32.fromInt jChunkLen);
          ByteBuf.pushU32LE (out, glbJsonType);
          ByteBuf.pushBytes (out, jsonBytes);
          pushSpaces jPad;
          if hasBin then
            (ByteBuf.pushU32LE (out, Word32.fromInt bChunkLen);
             ByteBuf.pushU32LE (out, glbBinType);
             ByteBuf.pushBytes (out, binBytes);
             ByteBuf.pushZeros (out, bPad))
          else ();
          ByteBuf.toVector out
        end
    end

  fun encodeMesh (opts : write_options) (m : Mesh.t) : Word8Vector.vector =
    let
      val sc = MeshScene.fromMesh m
      val asset : gltf_asset = {
        scene = sc,
        images = Vector.fromList [],
        extensionsUsed = [],
        extensionsRequired = [],
        assetVersion = "2.0",
        generator = SOME (#generator opts),
        copyright = NONE,
        extras = NONE
      }
    in
      encode opts asset
    end

  (* ---- File I/O ---- *)

  fun readFile (opts : read_options) (path : string) : gltf_asset =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val dir = OS.Path.dir path
      val baseDir = if dir = "" then "." else dir
      val resolver =
        MeshIoUtil.sandboxDirResolverBounded {
          prefix = "GLTF",
          percentDecode = true,
          rejectUriScheme = true,
          maxBytes = SOME (IntInf.max (#maxBufferBytes lim, #maxTextureBytes lim))
        } baseDir
      val bytes =
        FileIo.readBytesBounded (#maxBufferBytes lim, path)
        handle FileIo.FileTooLarge {limit, ...} =>
          failLim ("GLTF_FILE_TOO_LARGE",
            "file '" ^ path ^ "' exceeds maxBufferBytes (" ^ IntInf.toString limit ^ " bytes)")
             | IO.Io {function, ...} =>
          failIo ("GLTF_READ_FILE", "failed reading '" ^ path ^ "' (" ^ function ^ ")")
      val opts' = {
        limits = lim,
        resolver = resolver,
        decodeImages = #decodeImages opts,
        decodeCompressed = #decodeCompressed opts,
        strictSpec = #strictSpec opts
      }
    in
      decode opts' bytes
    end

  fun writeFile (opts : write_options) (path : string) (asset : gltf_asset) : unit =
    let
      val bytes = encode opts asset
    in
      FileIo.writeBytes (path, bytes)
      handle IO.Io {function, ...} =>
        failIo ("GLTF_WRITE_FILE", "failed writing '" ^ path ^ "' (" ^ function ^ ")")
    end
end
