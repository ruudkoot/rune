(* Unified auto-detecting 3D mesh and scene format dispatcher across glTF/GLB,
   OBJ, STL, PLY, OFF, 3MF, and standalone Draco (`.drc`) with transparent
   `.gz` and `.zst` decompression via `lib/compress`. *)

(* Implements: MESH_FORMAT *)
structure MeshFormat :> MESH_FORMAT =
struct
  datatype format =
      FmtGltf
    | FmtGlb
    | FmtObj
    | FmtStlAscii
    | FmtStlBinary
    | FmtPly
    | FmtOff
    | Fmt3mf
    | FmtDraco

  type loaded_asset = {
    format : format,
    scene : MeshScene.scene,
    images : Image.t option vector
  }

  (* ---- Error and string helpers ---- *)

  fun failUnsup (code, msg) = MeshError.fail (MeshError.Unsupported, code, msg)
  fun failComp (code, msg) = MeshError.fail (MeshError.Compression, code, msg)
  fun failLim (code, msg) = MeshError.fail (MeshError.LimitExceeded, code, msg)
  fun failIo (code, msg) = MeshError.fail (MeshError.IoError, code, msg)

  fun asciiLower (s : string) : string = String.map Char.toLower s

  fun stripCompressionExt (path : string) : string * string option =
    let
      val low = asciiLower path
    in
      if String.isSuffix ".gz" low then
        (String.substring (path, 0, String.size path - 3), SOME "gz")
      else if String.isSuffix ".zst" low then
        (String.substring (path, 0, String.size path - 4), SOME "zst")
      else
        (path, NONE)
    end

  fun formatName (fmt : format) : string =
    case fmt of
      FmtGltf => "gltf"
    | FmtGlb => "glb"
    | FmtObj => "obj"
    | FmtStlAscii => "stl"
    | FmtStlBinary => "stl"
    | FmtPly => "ply"
    | FmtOff => "off"
    | Fmt3mf => "3mf"
    | FmtDraco => "drc"

  fun detectByExtension (path : string) : format option =
    let
      val (base, _) = stripCompressionExt path
      val low = asciiLower base
    in
      if String.isSuffix ".gltf" low then SOME FmtGltf
      else if String.isSuffix ".glb" low then SOME FmtGlb
      else if String.isSuffix ".obj" low then SOME FmtObj
      else if String.isSuffix ".stl" low then SOME FmtStlBinary
      else if String.isSuffix ".ply" low then SOME FmtPly
      else if String.isSuffix ".off" low then SOME FmtOff
      else if String.isSuffix ".3mf" low then SOME Fmt3mf
      else if String.isSuffix ".drc" low then SOME FmtDraco
      else NONE
    end

  (* ---- Transparent .gz / .zst decompression ---- *)

  fun mapCompressError {code : string, message : string, byteOffset : int} : 'a =
    let val _ = byteOffset
    in
      if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" then
        failLim ("FORMAT_DECOMP_LIMIT", message)
      else
        failComp ("FORMAT_" ^ code, message)
    end

  fun decompressIfNeeded (limits : MeshIoLimits.limits) (bytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = MeshIoLimits.validate limits
      val () = MeshIoLimits.checkBufferBytes (limits, IntInf.fromInt (Word8Vector.length bytes))
      val maxOut = #maxDecompressedBytes limits
    in
      if Gzip.isGzip bytes then
        (Gzip.decompressWith (SOME maxOut) bytes
         handle Deflate.CompressError e => mapCompressError e)
      else if Zstd.isZstd bytes then
        (Zstd.decompressWith {
           maxOutput = SOME maxOut,
           maxWindowBytes = SOME maxOut,
           multiFrame = true
         } bytes
         handle Deflate.CompressError e => mapCompressError e)
      else
        bytes
    end

  fun sniffCompressedPrefix (bytes : Word8Vector.vector) : Word8Vector.vector * bool * bool =
    let
      val maxSniff = IntInf.fromInt 65536
      val buf = ByteBuf.new 4096
      fun collectSlice sl =
        let
          val avail = 65536 - ByteBuf.length buf
        in
          if avail <= 0 then ()
          else if Word8VectorSlice.length sl <= avail then
            ByteBuf.pushSlice (buf, sl)
          else
            ByteBuf.pushSlice (buf, Word8VectorSlice.subslice (sl, 0, SOME avail))
        end
    in
      if Gzip.isGzip bytes then
        let
          val inf = Gzip.newInflater {maxOutput = SOME maxSniff}
          val {finished, ...} =
            Gzip.inflateInto (inf, Word8VectorSlice.full bytes, collectSlice)
            handle Deflate.CompressError _ => {consumed = 0, finished = false}
        in
          (ByteBuf.toVector buf, true, not finished)
        end
      else if Zstd.isZstd bytes then
        let
          val inf = Zstd.newInflater {
            maxOutput = SOME maxSniff,
            maxWindowBytes = SOME (IntInf.fromInt 16777216),
            multiFrame = false
          }
          val {finished, ...} =
            Zstd.inflateInto (inf, Word8VectorSlice.full bytes, collectSlice)
            handle Deflate.CompressError _ => {consumed = 0, finished = false}
        in
          (ByteBuf.toVector buf, true, not finished)
        end
      else
        (bytes, false, false)
    end

  (* ---- Magic & heuristic format detection ---- *)

  fun startsWithBytes (v : Word8Vector.vector, pat : Word8.word list) : bool =
    let
      val n = Word8Vector.length v
      fun lp (_, []) = true
        | lp (i, w :: ws) =
            i < n andalso Word8Vector.sub (v, i) = w andalso lp (i + 1, ws)
    in
      lp (0, pat)
    end

  fun startsWithStr (v : Word8Vector.vector, s : string) : bool =
    let
      val n = Word8Vector.length v
      val m = String.size s
      fun lp i =
        if i >= m then true
        else if i < n andalso Word8Vector.sub (v, i) = Byte.charToByte (String.sub (s, i)) then lp (i + 1)
        else false
    in
      lp 0
    end

  fun skipBomAndWs (v : Word8Vector.vector) : int =
    let
      val n = Word8Vector.length v
      val start =
        if n >= 3
           andalso Word8Vector.sub (v, 0) = 0wxEF
           andalso Word8Vector.sub (v, 1) = 0wxBB
           andalso Word8Vector.sub (v, 2) = 0wxBF
        then 3
        else 0
      fun lp i =
        if i >= n then i
        else
          let val c = Word8.toInt (Word8Vector.sub (v, i))
          in
            if c = 32 orelse c = 9 orelse c = 10 orelse c = 13 then lp (i + 1)
            else i
          end
    in
      lp start
    end

  fun prefixAsUpperString (v : Word8Vector.vector, start : int, maxLen : int) : string =
    let
      val n = Int.min (Word8Vector.length v, start + maxLen)
      val len = Int.max (0, n - start)
    in
      CharVector.tabulate (len, fn k =>
        Char.toUpper (Byte.byteToChar (Word8Vector.sub (v, start + k))))
    end

  fun isOffMagic (v : Word8Vector.vector, i0 : int) : bool =
    let
      val n = Word8Vector.length v
      fun tokEnd i =
        if i >= n then i
        else
          let val c = Word8.toInt (Word8Vector.sub (v, i))
          in if c = 32 orelse c = 9 orelse c = 10 orelse c = 13 then i else tokEnd (i + 1) end
      val i1 = tokEnd i0
      val len = i1 - i0
    in
      if len < 3 orelse len > 12 then false
      else
        let
          val tok = prefixAsUpperString (v, i0, len)
        in
          if String.substring (tok, len - 3, 3) <> "OFF" then false
          else
            let
              val pfx = String.substring (tok, 0, len - 3)
              val plen = String.size pfx
              fun scan i =
                if i >= plen then true
                else if i + 2 <= plen andalso String.substring (pfx, i, 2) = "ST" then scan (i + 2)
                else
                  case String.sub (pfx, i) of
                    #"C" => scan (i + 1)
                  | #"N" => scan (i + 1)
                  | #"4" => scan (i + 1)
                  | _ => false
            in
              scan 0
            end
        end
    end

  fun looksLikeObj (v : Word8Vector.vector) : bool =
    let
      val lim = Int.min (Word8Vector.length v, 8192)
      val s = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME lim)))
      val lines = String.tokens (fn c => c = #"\n" orelse c = #"\r") s
      fun trimLeft str =
        let
          val sz = String.size str
          fun lp i =
            if i >= sz then ""
            else
              let val c = String.sub (str, i)
              in if c = #" " orelse c = #"\t" then lp (i + 1) else String.extract (str, i, NONE) end
        in
          lp 0
        end
      fun isObjKeywordLine line =
        let val t = trimLeft line
        in
          if t = "" orelse String.sub (t, 0) = #"#" then false
          else
            String.isPrefix "v " t orelse String.isPrefix "v\t" t
            orelse String.isPrefix "vt " t orelse String.isPrefix "vt\t" t
            orelse String.isPrefix "vn " t orelse String.isPrefix "vn\t" t
            orelse String.isPrefix "f " t orelse String.isPrefix "f\t" t
            orelse String.isPrefix "o " t orelse String.isPrefix "g " t
            orelse String.isPrefix "mtllib " t orelse String.isPrefix "usemtl " t
        end
    in
      List.exists isObjKeywordLine lines
    end

  fun looksLikeAsciiStl (v : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length v
      val scanEnd = Int.min (n, 512)
    in
      if MeshIoUtil.hasControlByte (v, 0, scanEnd) then false
      else
        let
          val i0 = skipBomAndWs v
          val lim = Int.min (n - i0, 8192)
        in
          if lim < 5 then false
          else
            let
              val s = asciiLower (Byte.bytesToString
                (Word8VectorSlice.vector (Word8VectorSlice.slice (v, i0, SOME lim))))
            in
              (String.isPrefix "solid " s orelse String.isPrefix "solid\n" s
               orelse String.isPrefix "solid\r" s orelse String.isPrefix "solid\t" s)
              andalso (String.isSubstring "facet" s orelse String.isSubstring "endsolid" s)
            end
        end
    end

  fun detectUncompressedBytes (filenameHint : string option, v : Word8Vector.vector, isPartial : bool) : format option =
    let
      val len = Word8Vector.length v
      val i0 = skipBomAndWs v
    in
      if len = 0 then
        Option.mapPartial detectByExtension filenameHint
      else if MeshGltf.isGlb v then
        SOME FmtGlb
      else if startsWithBytes (v, [0wx50, 0wx4B, 0wx03, 0wx04])
              orelse startsWithBytes (v, [0wx50, 0wx4B, 0wx05, 0wx06]) then
        SOME Fmt3mf
      else if startsWithStr (v, "DRACO") then
        SOME FmtDraco
      else if startsWithStr (v, "ply\n") orelse startsWithStr (v, "ply\r\n")
              orelse startsWithStr (v, "ply\r")
              orelse startsWithStr (v, "ply ") orelse startsWithStr (v, "ply\t") then
        SOME FmtPly
      else if isOffMagic (v, i0) then
        SOME FmtOff
      else if i0 < len andalso Word8Vector.sub (v, i0) = Byte.charToByte #"{" then
        SOME FmtGltf
      else
        let
          val extHint = Option.mapPartial detectByExtension filenameHint
        in
          case extHint of
            SOME FmtStlBinary =>
              if isPartial then
                if looksLikeAsciiStl v then SOME FmtStlAscii else SOME FmtStlBinary
              else
                (case MeshStl.detectFormat v of
                   MeshStl.StlAscii => SOME FmtStlAscii
                 | MeshStl.StlBinary => SOME FmtStlBinary)
          | SOME FmtStlAscii =>
              if looksLikeAsciiStl v then SOME FmtStlAscii else SOME FmtStlBinary
          | SOME FmtObj => SOME FmtObj
          | SOME f => SOME f
          | NONE =>
              if not isPartial andalso len >= 84 then
                (case MeshStl.detectFormat v of
                   MeshStl.StlBinary =>
                     let
                       val triCnt = Word32.toLargeInt (Binary.getU32LE (v, 80))
                       val expected = IntInf.+ (IntInf.fromInt 84, IntInf.* (IntInf.fromInt 50, triCnt))
                     in
                       if expected = IntInf.fromInt len then SOME FmtStlBinary
                       else if looksLikeAsciiStl v then SOME FmtStlAscii
                       else if looksLikeObj v then SOME FmtObj
                       else NONE
                     end
                 | MeshStl.StlAscii =>
                     if looksLikeAsciiStl v then SOME FmtStlAscii
                     else if looksLikeObj v then SOME FmtObj
                     else NONE)
              else if looksLikeAsciiStl v then SOME FmtStlAscii
              else if looksLikeObj v then SOME FmtObj
              else NONE
        end
    end

  fun detectBytes {filenameHint} (bytes : Word8Vector.vector) : format option =
    let
      val (prefix, wasCompressed, isPartial) = sniffCompressedPrefix bytes
    in
      if Word8Vector.length prefix = 0 andalso wasCompressed then
        Option.mapPartial detectByExtension filenameHint
      else
        detectUncompressedBytes (filenameHint, prefix, isPartial)
    end

  (* ---- Dispatchers ---- *)

  fun resolveFormat (formatHint : format option, payload : Word8Vector.vector) : format =
    case formatHint of
      SOME FmtStlBinary =>
        (case MeshStl.detectFormat payload of
           MeshStl.StlAscii => FmtStlAscii
         | MeshStl.StlBinary => FmtStlBinary)
    | SOME FmtStlAscii =>
        (case MeshStl.detectFormat payload of
           MeshStl.StlAscii => FmtStlAscii
         | MeshStl.StlBinary => FmtStlBinary)
    | SOME f => f
    | NONE =>
        (case detectUncompressedBytes (NONE, payload, false) of
           SOME f => f
         | NONE => failUnsup ("FORMAT_UNKNOWN", "unable to auto-detect 3D mesh format"))

  fun loadMeshUncompressed (limits : MeshIoLimits.limits, fmt : format, payload : Word8Vector.vector) : Mesh.t =
    case fmt of
      FmtGltf =>
        MeshGltf.decodeMesh {
          limits = limits,
          resolver = MeshGltf.denyExternal,
          decodeImages = false,
          decodeCompressed = true,
          strictSpec = false
        } payload
    | FmtGlb =>
        MeshGltf.decodeMesh {
          limits = limits,
          resolver = MeshGltf.denyExternal,
          decodeImages = false,
          decodeCompressed = true,
          strictSpec = false
        } payload
    | FmtObj =>
        MeshObj.decodeMesh {
          limits = limits,
          resolver = MeshObj.denyExternal,
          triangulateMode = PolyMesh.Earcut,
          flipV = false,
          loadTextures = false
        } (Byte.bytesToString payload)
    | FmtStlAscii =>
        MeshStl.decode {
          limits = limits,
          weldTolerance = SOME 0.0,
          decodeVisCamColors = true,
          strictCounts = true
        } payload
    | FmtStlBinary =>
        MeshStl.decode {
          limits = limits,
          weldTolerance = SOME 0.0,
          decodeVisCamColors = true,
          strictCounts = true
        } payload
    | FmtPly =>
        MeshPly.decodeMesh {
          limits = limits,
          triangulateMode = PolyMesh.Earcut
        } payload
    | FmtOff =>
        MeshOff.decodeMesh {
          limits = limits,
          triangulateMode = PolyMesh.Earcut
        } payload
    | Fmt3mf =>
        Mesh3mf.decodeMesh {
          limits = limits,
          scaleToMeters = false,
          loadTextures = false
        } payload
    | FmtDraco =>
        MeshDraco.decodeMesh limits payload

  fun loadMesh {limits, formatHint} (bytes : Word8Vector.vector) : Mesh.t =
    let
      val payload = decompressIfNeeded limits bytes
      val fmt = resolveFormat (formatHint, payload)
    in
      loadMeshUncompressed (limits, fmt, payload)
    end

  fun loadScene {limits, formatHint, resolver} (bytes : Word8Vector.vector) : loaded_asset =
    let
      val payload = decompressIfNeeded limits bytes
      val fmt = resolveFormat (formatHint, payload)
    in
      case fmt of
        FmtGltf =>
          let
            val asset = MeshGltf.decode {
              limits = limits,
              resolver = resolver,
              decodeImages = true,
              decodeCompressed = true,
              strictSpec = false
            } payload
          in
            {format = FmtGltf, scene = #scene asset, images = #images asset}
          end
      | FmtGlb =>
          let
            val asset = MeshGltf.decode {
              limits = limits,
              resolver = resolver,
              decodeImages = true,
              decodeCompressed = true,
              strictSpec = false
            } payload
          in
            {format = FmtGlb, scene = #scene asset, images = #images asset}
          end
      | FmtObj =>
          let
            val res = MeshObj.decodeScene {
              limits = limits,
              resolver = resolver,
              triangulateMode = PolyMesh.Earcut,
              flipV = false,
              loadTextures = true
            } (Byte.bytesToString payload)
          in
            {format = FmtObj, scene = #scene res, images = #images res}
          end
      | Fmt3mf =>
          let
            val res = Mesh3mf.decode {
              limits = limits,
              scaleToMeters = false,
              loadTextures = true
            } payload
          in
            {format = Fmt3mf, scene = #scene res, images = #images res}
          end
      | _ =>
          let
            val m = loadMeshUncompressed (limits, fmt, payload)
          in
            {format = fmt, scene = MeshScene.fromMesh m, images = Vector.fromList []}
          end
    end

  fun saveMesh (fmt : format) (m : Mesh.t) : Word8Vector.vector =
    case fmt of
      FmtGltf =>
        MeshGltf.encodeMesh {
          binaryGlb = false,
          embedDataUris = true,
          prettyJson = false,
          imageCodec = MeshGltf.EncodePng,
          compression = MeshGltf.CompressNone,
          quantizePositions = false,
          generator = "Rune MeshGltf 2.0"
        } m
    | FmtGlb => MeshGltf.encodeMesh MeshGltf.defaultWriteOptions m
    | FmtObj => Byte.stringToBytes (MeshObj.encodeMesh MeshObj.defaultWriteOptions m)
    | FmtStlAscii =>
        Byte.stringToBytes (MeshStl.encodeString {solidName = Option.getOpt (Mesh.name m, "mesh")} m)
    | FmtStlBinary => MeshStl.encode MeshStl.defaultWriteOptions m
    | FmtPly => MeshPly.encodeMesh MeshPly.defaultWriteOptions m
    | FmtOff => MeshOff.encodeMesh MeshOff.defaultWriteOptions m
    | Fmt3mf => Mesh3mf.encodeMesh Mesh3mf.defaultWriteOptions m
    | FmtDraco => #bytes (MeshDraco.encodeMesh MeshDraco.defaultEncodeOptions m)

  fun saveScene (fmt : format) ({scene, images} : {scene : MeshScene.scene, images : Image.t option vector})
      : Word8Vector.vector =
    case fmt of
      FmtGltf =>
        MeshGltf.encode {
          binaryGlb = false,
          embedDataUris = true,
          prettyJson = false,
          imageCodec = MeshGltf.EncodePng,
          compression = MeshGltf.CompressNone,
          quantizePositions = false,
          generator = "Rune MeshGltf 2.0"
        } {
          scene = scene,
          images = images,
          extensionsUsed = [],
          extensionsRequired = [],
          assetVersion = "2.0",
          generator = NONE,
          copyright = NONE,
          extras = NONE
        }
    | FmtGlb =>
        MeshGltf.encode MeshGltf.defaultWriteOptions {
          scene = scene,
          images = images,
          extensionsUsed = [],
          extensionsRequired = [],
          assetVersion = "2.0",
          generator = NONE,
          copyright = NONE,
          extras = NONE
        }
    | Fmt3mf =>
        Mesh3mf.encode Mesh3mf.defaultWriteOptions {
          unit = Mesh3mf.Millimeter,
          metadata = [],
          scene = scene,
          images = images
        }
    | _ =>
        saveMesh fmt (MeshScene.flattenToMesh (MeshScene.restPose scene) scene)

  (* ---- File I/O ---- *)

  fun readFileBounded (limits : MeshIoLimits.limits, path : string) : Word8Vector.vector =
    let
      val ins =
        BinIO.openIn path
        handle IO.Io {name, cause, ...} =>
          failIo ("FORMAT_IO_OPEN", "cannot open file '" ^ name ^ "': " ^ exnMessage cause)
      val buf = ByteBuf.new 4096
      val total = ref (IntInf.fromInt 0)
      fun readLoop () =
        let
          val chunk = BinIO.inputN (ins, 65536)
          val n = Word8Vector.length chunk
        in
          if n = 0 then ()
          else
            let
              val nextTotal = IntInf.+ (!total, IntInf.fromInt n)
              val () =
                MeshIoLimits.checkBufferBytes (limits, nextTotal)
                handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
            in
              total := nextTotal;
              ByteBuf.pushBytes (buf, chunk);
              readLoop ()
            end
        end
      val () =
        (readLoop (); BinIO.closeIn ins)
        handle MeshError.MeshError e => (BinIO.closeIn ins handle _ => (); raise MeshError.MeshError e)
             | IO.Io {name, cause, ...} =>
                 (BinIO.closeIn ins handle _ => ();
                  failIo ("FORMAT_IO_READ", "error reading file '" ^ name ^ "': " ^ exnMessage cause))
    in
      ByteBuf.toVector buf
    end

  fun loadMeshFile (limits : MeshIoLimits.limits) (path : string) : Mesh.t =
    let
      val () = MeshIoLimits.validate limits
      val bytes = readFileBounded (limits, path)
    in
      loadMesh {limits = limits, formatHint = detectByExtension path} bytes
    end

  fun loadSceneFile (limits : MeshIoLimits.limits) (path : string) : loaded_asset =
    let
      val () = MeshIoLimits.validate limits
      val bytes = readFileBounded (limits, path)
      val dir = OS.Path.dir path
      val baseDir = if dir = "" then "." else dir
      val fmtHint = detectByExtension path
      val isObj = (fmtHint = SOME FmtObj)
      val resolver =
        MeshIoUtil.sandboxDirResolverBounded {
          prefix = if isObj then "OBJ" else "GLTF",
          percentDecode = not isObj,
          rejectUriScheme = not isObj,
          maxBytes = SOME (IntInf.max (#maxBufferBytes limits, #maxTextureBytes limits))
        } baseDir
    in
      loadScene {limits = limits, formatHint = fmtHint, resolver = resolver} bytes
    end

  fun saveMeshFile (path : string) (m : Mesh.t) : unit =
    case detectByExtension path of
      NONE => failUnsup ("FORMAT_UNKNOWN_EXT", "cannot infer 3D mesh format from path '" ^ path ^ "'")
    | SOME fmt =>
        let
          val raw = saveMesh fmt m
          val (_, compExt) = stripCompressionExt path
          val bytes =
            case compExt of
              SOME "gz" => Gzip.compress Deflate.Default raw
            | SOME "zst" => Zstd.compress Deflate.Default raw
            | _ => raw
        in
          FileIo.writeBytes (path, bytes)
          handle IO.Io {function, ...} =>
            failIo ("FORMAT_IO_WRITE", "failed writing '" ^ path ^ "' (" ^ function ^ ")")
        end
end
