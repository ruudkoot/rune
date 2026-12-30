(* Internal shared path-sandboxing, URI decoding, strict numeric parsing, and
   scene-flattening bound utilities for `lib/mesh/io` (unexported). *)
structure MeshIoUtil =
struct
  (* ---- Strict ASCII numeric parsing & formatting ---- *)

  datatype parsed_real =
      RealOk of real
    | RealNonFinite
    | RealInvalid

  datatype parsed_int =
      IntOk of int
    | IntOverflow
    | IntInvalid

  val minIntInf : IntInf.int = IntInf.fromInt (valOf Int.minInt)
  val maxIntInf : IntInf.int = IntInf.fromInt (valOf Int.maxInt)

  fun isAsciiDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun fmtInt (n : int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int.toString n)

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.extract (s, 3, NONE)
    else s

  fun stripUtf8BomBytes (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n >= 3
         andalso Word8Vector.sub (v, 0) = 0wxEF
         andalso Word8Vector.sub (v, 1) = 0wxBB
         andalso Word8Vector.sub (v, 2) = 0wxBF
      then Word8VectorSlice.vector (Word8VectorSlice.slice (v, 3, SOME (n - 3)))
      else v
    end

  fun hasControlByte (v : Word8Vector.vector, startIdx : int, endIdx : int) : bool =
    let
      fun loop i =
        if i >= endIdx then false
        else
          let val c = Word8.toInt (Word8Vector.sub (v, i))
          in
            if (c < 32 andalso c <> 9 andalso c <> 10 andalso c <> 13) orelse c = 127 then
              true
            else loop (i + 1)
          end
    in
      loop startIdx
    end

  fun parseStrictIntInf (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val i0 =
            let val c0 = String.sub (s, 0)
            in if c0 = #"-" orelse c0 = #"+" then 1 else 0 end
          fun allDigits i =
            if i >= n then true
            else if isAsciiDigit (String.sub (s, i)) then allDigits (i + 1)
            else false
        in
          if i0 >= n orelse not (allDigits i0) then NONE
          else IntInf.fromString s
        end
    end

  fun parseStrictInt (s : string) : parsed_int =
    let
      val n = String.size s
    in
      if n = 0 then IntInvalid
      else
        let
          val i0 =
            let val c0 = String.sub (s, 0)
            in if c0 = #"-" orelse c0 = #"+" then 1 else 0 end
          fun allDigits i =
            if i >= n then true
            else if isAsciiDigit (String.sub (s, i)) then allDigits (i + 1)
            else false
        in
          if i0 >= n orelse not (allDigits i0) then IntInvalid
          else
            let
              fun skipZeros i =
                if i >= n then n
                else if String.sub (s, i) = #"0" then skipZeros (i + 1)
                else i
              val sigStart = skipZeros i0
              val sigDigits = n - sigStart
            in
              if sigDigits = 0 then IntOk 0
              else if sigDigits > 20 then IntOverflow
              else
                let
                  val trimmed =
                    if i0 = 1 andalso String.sub (s, 0) = #"-" then
                      "-" ^ String.extract (s, sigStart, NONE)
                    else
                      String.extract (s, sigStart, NONE)
                in
                  case IntInf.fromString trimmed of
                    NONE => IntInvalid
                  | SOME v =>
                      if IntInf.< (v, minIntInf) orelse IntInf.> (v, maxIntInf) then IntOverflow
                      else IntOk (IntInf.toInt v)
                end
            end
        end
    end

  fun parseStrictReal (s : string) : parsed_real =
    let
      val n = String.size s
    in
      if n = 0 then RealInvalid
      else
        let
          val i0 =
            let val c0 = String.sub (s, 0)
            in if c0 = #"-" orelse c0 = #"+" then 1 else 0 end
        in
          if i0 >= n then RealInvalid
          else
            let
              val restLen = n - i0
              fun isSpecial () =
                if restLen = 3 orelse restLen = 8 then
                  let val lw = String.map Char.toLower (String.substring (s, i0, restLen))
                  in lw = "inf" orelse lw = "nan" orelse lw = "infinity" end
                else false
              fun scanDigits i =
                if i < n andalso isAsciiDigit (String.sub (s, i)) then scanDigits (i + 1)
                else i
              val iIntEnd = scanDigits i0
              val hasInt = iIntEnd > i0
              val (hasDot, dotPos, iFracStart) =
                if iIntEnd < n andalso String.sub (s, iIntEnd) = #"." then
                  (true, iIntEnd, iIntEnd + 1)
                else
                  (false, ~1, iIntEnd)
              val iFracEnd = if hasDot then scanDigits iFracStart else iFracStart
              val hasFrac = iFracEnd > iFracStart
            in
              if not hasInt andalso not hasFrac then
                if isSpecial () then RealNonFinite else RealInvalid
              else
                let
                  val (expOk, iEnd) =
                    if iFracEnd < n
                       andalso (String.sub (s, iFracEnd) = #"e" orelse String.sub (s, iFracEnd) = #"E")
                    then
                      let
                        val e0 = iFracEnd + 1
                        val e1 =
                          if e0 < n andalso (String.sub (s, e0) = #"-" orelse String.sub (s, e0) = #"+")
                          then e0 + 1
                          else e0
                        val eEnd = scanDigits e1
                      in
                        (eEnd > e1, eEnd)
                      end
                    else
                      (true, iFracEnd)
                in
                  if not expOk orelse iEnd <> n then RealInvalid
                  else
                    let
                      (* SML's Real.fromString stops before '.' when no fractional digits follow (e.g. "1." or "1.e5"),
                         silently returning 1.0 instead of 100000.0. Insert '0' after a trailing dot. *)
                      val normStr =
                        if hasDot andalso not hasFrac then
                          String.substring (s, 0, dotPos + 1) ^ "0" ^ String.extract (s, dotPos + 1, NONE)
                        else s
                    in
                      case Real.fromString normStr of
                        NONE => RealInvalid
                      | SOME r => if Real.isFinite r then RealOk r else RealNonFinite
                    end
                end
            end
        end
    end

  (* ---- Scene flattening pre-allocation guard ---- *)

  fun checkFlattenedSceneLimits (core : MeshLimits.limits, sc : MeshScene.scene) : unit =
    let
      val nodes = #nodes sc
      val meshes = #meshes sc
      val nNodes = Vector.length nodes
      val nMeshes = Vector.length meshes
      val maxVInf = IntInf.fromInt (#maxVertices core)
      val maxTInf = IntInf.fromInt (#maxTriangles core)
      val totV = ref (IntInf.fromInt 0)
      val totT = ref (IntInf.fromInt 0)
      fun visitIter (initStack : int list) =
        case initStack of
          [] => ()
        | ni :: rest =>
            if ni < 0 orelse ni >= nNodes then visitIter rest
            else
              let
                val nd = Vector.sub (nodes, ni)
                val () =
                  case #meshIndex nd of
                    NONE => ()
                  | SOME mi =>
                      if mi >= 0 andalso mi < nMeshes then
                        let
                          val m = Vector.sub (meshes, mi)
                          val instMult =
                            case #instanceTransforms nd of
                              NONE => IntInf.fromInt 1
                            | SOME xs => IntInf.fromInt (Vector.length xs)
                          val addV = IntInf.* (IntInf.fromInt (Mesh.vertexCount m), instMult)
                          val addT = IntInf.* (IntInf.fromInt (Mesh.triangleCount m), instMult)
                          val nextV = IntInf.+ (!totV, addV)
                          val nextT = IntInf.+ (!totT, addT)
                        in
                          if IntInf.> (nextV, maxVInf) then
                            MeshError.fail (MeshError.LimitExceeded, "LIMIT_VERTICES",
                              "flattened scene vertex count (" ^ IntInf.toString nextV
                              ^ ") exceeds limit (" ^ IntInf.toString maxVInf ^ ")")
                          else if IntInf.> (nextT, maxTInf) then
                            MeshError.fail (MeshError.LimitExceeded, "LIMIT_TRIANGLES",
                              "flattened scene triangle count (" ^ IntInf.toString nextT
                              ^ ") exceeds limit (" ^ IntInf.toString maxTInf ^ ")")
                          else
                            (totV := nextV; totT := nextT)
                        end
                      else ()
                val nextStack = Vector.foldr (op ::) rest (#children nd)
              in
                visitIter nextStack
              end
      val initRoots = Vector.foldr (op ::) [] (#roots sc)
    in
      visitIter initRoots
    end

  (* ---- Path sandboxing & URI decoding ---- *)

  fun hasNullByte (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else if Char.ord (String.sub (s, i)) = 0 then true
        else loop (i + 1)
    in
      loop 0
    end

  fun hasWindowsDrive (s : string) : bool =
    String.size s >= 2
    andalso Char.isAlpha (String.sub (s, 0))
    andalso String.sub (s, 1) = #":"

  fun hasUriScheme (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in
            if c = #":" then i > 0
            else if c = #"/" orelse c = #"\\" orelse c = #"?" orelse c = #"#" then false
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun hexVal (c : char) : int option =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (10 + Char.ord c - Char.ord #"a")
    else if c >= #"A" andalso c <= #"F" then SOME (10 + Char.ord c - Char.ord #"A")
    else NONE

  fun percentDecodeBytes (s : string, maxBytes : IntInf.int) : Word8Vector.vector =
    let
      val n = String.size s
      val buf = ByteBuf.new (Int.min (n, 65536))
      fun pushB w =
        if IntInf.> (IntInf.fromInt (ByteBuf.length buf + 1), maxBytes) then
          MeshError.fail (MeshError.LimitExceeded, "GLTF_URI_LIMIT",
            "decoded URI payload exceeds resource limit")
        else
          ByteBuf.pushByte (buf, w)
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"%" andalso i + 2 < n then
              case (hexVal (String.sub (s, i + 1)), hexVal (String.sub (s, i + 2))) of
                (SOME h1, SOME h2) =>
                  (pushB (Word8.fromInt (h1 * 16 + h2)); loop (i + 3))
              | _ => (pushB (Byte.charToByte c); loop (i + 1))
            else
              (pushB (Byte.charToByte c); loop (i + 1))
          end
      val () = loop 0
    in
      ByteBuf.toVector buf
    end

  fun sandboxDirResolverBounded {
        prefix : string,
        percentDecode : bool,
        rejectUriScheme : bool,
        maxBytes : IntInf.int option
      } (baseDir : string) : string -> Word8Vector.vector option =
    let
      fun failExt (suffix, msg) =
        MeshError.fail (MeshError.ExternalRef, prefix ^ "_" ^ suffix, msg)
      fun failIo (suffix, msg) =
        MeshError.fail (MeshError.IoError, prefix ^ "_" ^ suffix, msg)
      val baseCanon =
        OS.FileSys.fullPath baseDir
        handle OS.SysErr (msg, _) =>
          failExt ("SANDBOX_BASE",
            "invalid sandbox base directory '" ^ baseDir ^ "': " ^ msg)
      val basePrefix =
        if baseCanon = "/" then "/" else baseCanon ^ "/"
      fun isInsideCanon (p : string) : bool =
        String.isPrefix basePrefix p
      fun isInsideOrBase (p : string) : bool =
        p = baseCanon orelse isInsideCanon p
    in
      fn (rawPath : string) =>
        let
          val decoded =
            if percentDecode then
              Byte.bytesToString (percentDecodeBytes (rawPath, IntInf.fromInt 65536))
            else rawPath
        in
          if rawPath = "" orelse decoded = "" orelse hasNullByte decoded then
            failExt ("INVALID_PATH", "invalid external path")
          else if OS.Path.isAbsolute decoded
                  orelse String.sub (decoded, 0) = #"/"
                  orelse String.sub (decoded, 0) = #"\\"
                  orelse hasWindowsDrive decoded
                  orelse (rejectUriScheme andalso (hasUriScheme rawPath orelse hasUriScheme decoded))
          then
            failExt ("ABS_PATH_REJECTED",
              "absolute or scheme-qualified path '" ^ rawPath ^ "' rejected by sandbox")
          else
            let
              val arcsRaw = String.fields (fn c => c = #"/" orelse c = #"\\") decoded
              fun norm ([], revAcc) = List.rev revAcc
                | norm (a :: rest, revAcc) =
                    if a = "" orelse a = "." then norm (rest, revAcc)
                    else if a = ".." then
                      (case revAcc of
                         [] =>
                           failExt ("PATH_TRAVERSAL",
                             "path '" ^ rawPath ^ "' escapes sandbox base directory")
                       | _ :: tl => norm (rest, tl))
                    else norm (rest, a :: revAcc)
              val safeArcs = norm (arcsRaw, [])
              val () =
                if null safeArcs then
                  failExt ("EMPTY_PATH",
                    "empty relative path '" ^ rawPath ^ "' rejected")
                else ()
              fun walkPrefix (curDir, []) = curDir
                | walkPrefix (curDir, arc :: rest) =
                    let
                      val nextPath = OS.Path.joinDirFile {dir = curDir, file = arc}
                      val isLnk = OS.FileSys.isLink nextPath handle OS.SysErr _ => false
                      val () =
                        if isLnk then
                          let
                            val target =
                              OS.FileSys.fullPath nextPath
                              handle OS.SysErr (msg, _) =>
                                failExt ("SYMLINK_ESCAPE",
                                  "dangling or unreadable symlink '" ^ rawPath ^ "': " ^ msg)
                          in
                            if not (if null rest then isInsideCanon target else isInsideOrBase target) then
                              failExt ("SYMLINK_ESCAPE",
                                "symlink '" ^ rawPath ^ "' escapes sandbox base directory")
                            else ()
                          end
                        else ()
                    in
                      walkPrefix (nextPath, rest)
                    end
              val candidate = walkPrefix (baseCanon, safeArcs)
              val exists = OS.FileSys.access (candidate, []) handle OS.SysErr _ => false
            in
              if not exists then NONE
              else
                let
                  val resolved =
                    OS.FileSys.fullPath candidate
                    handle OS.SysErr (msg, _) =>
                      failExt ("SYMLINK_ESCAPE",
                        "cannot resolve path '" ^ rawPath ^ "': " ^ msg)
                in
                  if not (isInsideCanon resolved) then
                    failExt ("SYMLINK_ESCAPE",
                      "resolved path '" ^ rawPath ^ "' escapes sandbox base directory")
                  else if (OS.FileSys.isDir resolved handle OS.SysErr _ => false) then
                    NONE
                  else
                    case maxBytes of
                      NONE =>
                        SOME (FileIo.readBytes resolved
                              handle IO.Io {function, ...} =>
                                failIo ("READ_FAILED",
                                  "failed reading '" ^ rawPath ^ "' (" ^ function ^ ")"))
                    | SOME cap =>
                        SOME (FileIo.readBytesBounded (cap, resolved)
                              handle FileIo.FileTooLarge {limit, ...} =>
                                MeshError.fail (MeshError.LimitExceeded, prefix ^ "_FILE_TOO_LARGE",
                                  "external file '" ^ rawPath ^ "' exceeds limit ("
                                  ^ IntInf.toString limit ^ " bytes)")
                                   | IO.Io {function, ...} =>
                                failIo ("READ_FAILED",
                                  "failed reading '" ^ rawPath ^ "' (" ^ function ^ ")"))
                end
            end
        end
    end

  fun sandboxDirResolver {
        prefix : string,
        percentDecode : bool,
        rejectUriScheme : bool
      } (baseDir : string) : string -> Word8Vector.vector option =
    sandboxDirResolverBounded {
      prefix = prefix,
      percentDecode = percentDecode,
      rejectUriScheme = rejectUriScheme,
      maxBytes = NONE
    } baseDir
end
