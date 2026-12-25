(* Internal shared path-sandboxing and URI decoding utilities for `lib/mesh/io`
   (unexported). *)
structure MeshIoUtil =
struct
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
        if IntInf.fromInt (ByteBuf.length buf + 1) > maxBytes then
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

  fun sandboxDirResolver {
        prefix : string,
        percentDecode : bool,
        rejectUriScheme : bool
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
                  orelse (rejectUriScheme andalso hasUriScheme rawPath)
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
                            if not (isInsideCanon target) then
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
                    SOME (FileIo.readBytes resolved
                          handle IO.Io {function, ...} =>
                            failIo ("READ_FAILED",
                              "failed reading '" ^ rawPath ^ "' (" ^ function ^ ")"))
                end
            end
        end
    end
end
