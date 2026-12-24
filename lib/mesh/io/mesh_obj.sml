(* Wavefront OBJ and MTL reader, writer, and line-streaming parser preserving
   quads/N-gons (`PolyMesh.t`), smoothing groups, material libraries, PBR MTL
   extensions, vertex colors, and sandboxed external URI resolution. *)

(* Implements: MESH_OBJ *)
structure MeshObj :> MESH_OBJ =
struct
  type resolver = string -> Word8Vector.vector option

  type mtl_material = {
    name : string,
    ambient : MeshScene.rgb,
    diffuse : MeshScene.rgb,
    specular : MeshScene.rgb,
    emissive : MeshScene.rgb,
    shininess : real,
    opacity : real,
    ior : real,
    metallic : real option,
    roughness : real option,
    illumModel : int,
    mapDiffuse : string option,
    mapBump : string option,
    mapNormal : string option,
    mapMetallic : string option,
    mapRoughness : string option,
    mapEmissive : string option
  }

  type read_options = {
    limits : MeshLimits.limits,
    resolver : resolver,
    triangulateMode : PolyMesh.triangulate_mode,
    flipV : bool,
    loadTextures : bool
  }

  type write_options = {
    mtlFilename : string option,
    writeNormals : bool,
    writeTexcoords : bool,
    writeVertexColors : bool,
    flipV : bool
  }

  type loaded_obj = {
    scene : MeshScene.scene,
    images : Image.t option vector,
    materials : mtl_material list
  }

  fun denyExternal (refPath : string) : Word8Vector.vector option =
    MeshError.fail (MeshError.ExternalRef, "OBJ_EXTERNAL_DENIED",
      "external reference '" ^ refPath ^ "' denied by policy")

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

  fun sandboxDirResolver (baseDir : string) : resolver =
    let
      val baseCanon =
        OS.FileSys.fullPath baseDir
        handle OS.SysErr (msg, _) =>
          MeshError.fail (MeshError.ExternalRef, "OBJ_SANDBOX_BASE",
            "invalid sandbox base directory '" ^ baseDir ^ "': " ^ msg)
      val basePrefix =
        if baseCanon = "/" then "/" else baseCanon ^ "/"
      fun isInsideCanon (p : string) : bool =
        String.isPrefix basePrefix p
    in
      fn (rawPath : string) =>
        if rawPath = "" orelse hasNullByte rawPath then
          MeshError.fail (MeshError.ExternalRef, "OBJ_INVALID_PATH",
            "invalid external path")
        else if OS.Path.isAbsolute rawPath
                orelse String.sub (rawPath, 0) = #"/"
                orelse String.sub (rawPath, 0) = #"\\"
                orelse hasWindowsDrive rawPath
        then
          MeshError.fail (MeshError.ExternalRef, "OBJ_ABS_PATH_REJECTED",
            "absolute or drive-qualified path '" ^ rawPath ^ "' rejected by sandbox")
        else
          let
            val arcsRaw = String.fields (fn c => c = #"/" orelse c = #"\\") rawPath
            fun norm ([], revAcc) = List.rev revAcc
              | norm (a :: rest, revAcc) =
                  if a = "" orelse a = "." then norm (rest, revAcc)
                  else if a = ".." then
                    (case revAcc of
                       [] =>
                         MeshError.fail (MeshError.ExternalRef, "OBJ_PATH_TRAVERSAL",
                           "path '" ^ rawPath ^ "' escapes sandbox base directory")
                     | _ :: tl => norm (rest, tl))
                  else norm (rest, a :: revAcc)
            val safeArcs = norm (arcsRaw, [])
            val () =
              if null safeArcs then
                MeshError.fail (MeshError.ExternalRef, "OBJ_EMPTY_PATH",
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
                              MeshError.fail (MeshError.ExternalRef, "OBJ_SYMLINK_ESCAPE",
                                "dangling or unreadable symlink '" ^ rawPath ^ "': " ^ msg)
                        in
                          if not (isInsideCanon target) then
                            MeshError.fail (MeshError.ExternalRef, "OBJ_SYMLINK_ESCAPE",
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
                    MeshError.fail (MeshError.ExternalRef, "OBJ_SYMLINK_ESCAPE",
                      "cannot resolve path '" ^ rawPath ^ "': " ^ msg)
              in
                if not (isInsideCanon resolved) then
                  MeshError.fail (MeshError.ExternalRef, "OBJ_SYMLINK_ESCAPE",
                    "resolved path '" ^ rawPath ^ "' escapes sandbox base directory")
                else if (OS.FileSys.isDir resolved handle OS.SysErr _ => false) then
                  NONE
                else
                  SOME (FileIo.readBytes resolved
                        handle IO.Io {function, ...} =>
                          MeshError.fail (MeshError.IoError, "OBJ_READ_FAILED",
                            "failed reading '" ^ rawPath ^ "' (" ^ function ^ ")"))
              end
          end
    end

  val defaultReadOptions : read_options = {
    limits = MeshLimits.default,
    resolver = denyExternal,
    triangulateMode = PolyMesh.Earcut,
    flipV = false,
    loadTextures = true
  }

  val defaultWriteOptions : write_options = {
    mtlFilename = NONE,
    writeNormals = true,
    writeTexcoords = true,
    writeVertexColors = true,
    flipV = false
  }

  (* ---- Logical line splitting (comments + backslash continuations) ---- *)

  fun lineSpan (lineNo : int) : SourcePos.span =
    let
      val p = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = lineNo, column = 1}
    in
      {source = NONE, startPos = p, endPos = p}
    end

  fun stripCommentAndCr (s : string) : string =
    let
      val n = String.size s
      val nNoCr = if n > 0 andalso String.sub (s, n - 1) = #"\r" then n - 1 else n
      fun findHash i =
        if i >= nNoCr then nNoCr
        else if String.sub (s, i) = #"#" then i
        else findHash (i + 1)
      val endIdx = findHash 0
    in
      String.substring (s, 0, endIdx)
    end

  fun logicalLines (text : string) : (int * string) list =
    let
      val n = String.size text
      fun splitRaw (startIdx, i, lineNo, acc) =
        if i >= n then
          let
            val last = if startIdx < n then [(lineNo, String.substring (text, startIdx, n - startIdx))] else []
          in
            List.rev (last @ acc)
          end
        else
          let val c = String.sub (text, i)
          in
            if c = #"\n" then
              let val line = String.substring (text, startIdx, i - startIdx)
              in splitRaw (i + 1, i + 1, lineNo + 1, (lineNo, line) :: acc) end
            else if c = #"\r" then
              let
                val line = String.substring (text, startIdx, i - startIdx)
                val nextIdx = if i + 1 < n andalso String.sub (text, i + 1) = #"\n" then i + 2 else i + 1
              in
                splitRaw (nextIdx, nextIdx, lineNo + 1, (lineNo, line) :: acc)
              end
            else
              splitRaw (startIdx, i + 1, lineNo, acc)
          end
      val raw = splitRaw (0, 0, 1, [])
      fun endsWithBackslash (s : string) : string option =
        let
          val m = String.size s
          val m2 = if m > 0 andalso String.sub (s, m - 1) = #"\r" then m - 1 else m
        in
          if m2 > 0 andalso String.sub (s, m2 - 1) = #"\\" then
            SOME (String.substring (s, 0, m2 - 1))
          else NONE
        end
      fun merge ([], curOpt, outRev) =
            (case curOpt of
               NONE => List.rev outRev
             | SOME (ln, s) => List.rev ((ln, stripCommentAndCr s) :: outRev))
        | merge ((ln, line) :: rest, curOpt, outRev) =
            case endsWithBackslash line of
              SOME prefix =>
                (case curOpt of
                   NONE => merge (rest, SOME (ln, prefix ^ " "), outRev)
                 | SOME (ln0, s0) => merge (rest, SOME (ln0, s0 ^ prefix ^ " "), outRev))
            | NONE =>
                (case curOpt of
                   NONE => merge (rest, NONE, (ln, stripCommentAndCr line) :: outRev)
                 | SOME (ln0, s0) => merge (rest, NONE, (ln0, stripCommentAndCr (s0 ^ line)) :: outRev))
    in
      merge (raw, NONE, [])
    end

  fun parseRealAt (lineNo : int, s : string) : real =
    case Real.fromString s of
      SOME r =>
        if Real.isFinite r then r
        else MeshError.failAt (MeshError.Degenerate, "OBJ_NONFINITE_FLOAT", lineSpan lineNo,
          "non-finite floating-point value '" ^ s ^ "'")
    | NONE =>
        MeshError.failAt (MeshError.Syntax, "OBJ_BAD_FLOAT", lineSpan lineNo,
          "invalid floating-point value '" ^ s ^ "'")

  fun parseIntAt (lineNo : int, s : string) : int =
    case Int.fromString s of
      SOME k => k
    | NONE =>
        MeshError.failAt (MeshError.Syntax, "OBJ_BAD_INT", lineSpan lineNo,
          "invalid integer value '" ^ s ^ "'")

  fun splitSpaceTokens (s : string) : string list =
    String.tokens Ascii.isSpace s

  fun joinRestTokens (toks : string list) : string =
    Ascii.trim (String.concatWith " " toks)

  (* ---- MTL codec ---- *)

  fun emptyMtl (name : string) : mtl_material = {
    name = name,
    ambient = (0.2, 0.2, 0.2),
    diffuse = (0.8, 0.8, 0.8),
    specular = (0.0, 0.0, 0.0),
    emissive = (0.0, 0.0, 0.0),
    shininess = 10.0,
    opacity = 1.0,
    ior = 1.5,
    metallic = NONE,
    roughness = NONE,
    illumModel = 2,
    mapDiffuse = NONE,
    mapBump = NONE,
    mapNormal = NONE,
    mapMetallic = NONE,
    mapRoughness = NONE,
    mapEmissive = NONE
  }

  fun parseRgbTokens (lineNo : int, toks : string list) : MeshScene.rgb =
    case toks of
      [rS] =>
        let val v = parseRealAt (lineNo, rS)
        in (v, v, v) end
    | rS :: gS :: bS :: _ =>
        (parseRealAt (lineNo, rS), parseRealAt (lineNo, gS), parseRealAt (lineNo, bS))
    | _ =>
        MeshError.failAt (MeshError.Syntax, "MTL_BAD_RGB", lineSpan lineNo,
          "expected RGB color values")

  fun extractMapFilename (toks : string list) : string option =
    let
      fun skip [] = []
        | skip (t :: rest) =
            if t = "-bm" orelse t = "-boost" orelse t = "-texres" orelse t = "-imfchan"
               orelse t = "-type" orelse t = "-clamp" orelse t = "-blendu" orelse t = "-blendv"
            then (case rest of _ :: tl => skip tl | [] => [])
            else if t = "-mm" then
              (case rest of _ :: _ :: tl => skip tl | _ => [])
            else if t = "-o" orelse t = "-s" orelse t = "-t" then
              let
                fun dropNums (k, xs) =
                  if k >= 3 then xs
                  else
                    case xs of
                      x :: ys =>
                        if Option.isSome (Real.fromString x) then dropNums (k + 1, ys)
                        else xs
                    | [] => []
              in
                skip (dropNums (0, rest))
              end
            else if String.size t > 0 andalso String.sub (t, 0) = #"-" then
              skip rest
            else t :: rest
      val rem = skip toks
    in
      case rem of
        [] => NONE
      | _ => SOME (joinRestTokens rem)
    end

  fun decodeMtl (limits : MeshLimits.limits) (text : string) : mtl_material list =
    let
      val () = MeshLimits.checkBufferBytes (limits, IntInf.fromInt (String.size text))
      val lines = logicalLines text
      fun updateMat (curOpt : mtl_material option, f : mtl_material -> mtl_material) =
        case curOpt of
          NONE => NONE
        | SOME m => SOME (f m)
      fun step ([], curOpt, revAcc) =
            (case curOpt of
               NONE => List.rev revAcc
             | SOME m => List.rev (m :: revAcc))
        | step ((ln, line) :: rest, curOpt, revAcc) =
            case splitSpaceTokens line of
              [] => step (rest, curOpt, revAcc)
            | kw :: args =>
                let val kwl = Ascii.toLower kw
                in
                  if kwl = "newmtl" then
                    let
                      val name = joinRestTokens args
                      val nextRev = case curOpt of NONE => revAcc | SOME m => m :: revAcc
                      val () =
                        if List.length nextRev >= #maxBuffers limits then
                          MeshError.fail (MeshError.LimitExceeded, "LIMIT_MTL_COUNT",
                            "MTL material count exceeds limit")
                        else ()
                    in
                      step (rest, SOME (emptyMtl name), nextRev)
                    end
                  else if kwl = "ka" then
                    let val rgb = parseRgbTokens (ln, args)
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = rgb, diffuse = #diffuse m,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "kd" then
                    let val rgb = parseRgbTokens (ln, args)
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = rgb,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "ks" then
                    let val rgb = parseRgbTokens (ln, args)
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = rgb, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "ke" then
                    let val rgb = parseRgbTokens (ln, args)
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = #specular m, emissive = rgb,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "ns" then
                    (case args of
                       vS :: _ =>
                         let val ns = parseRealAt (ln, vS)
                         in step (rest, updateMat (curOpt, fn m => {
                              name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                              specular = #specular m, emissive = #emissive m,
                              shininess = ns, opacity = #opacity m, ior = #ior m,
                              metallic = #metallic m, roughness = #roughness m,
                              illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                              mapBump = #mapBump m, mapNormal = #mapNormal m,
                              mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                              mapEmissive = #mapEmissive m
                            }), revAcc)
                         end
                     | [] => step (rest, curOpt, revAcc))
                  else if kwl = "d" then
                    (case args of
                       vS :: _ =>
                         let val dVal = parseRealAt (ln, vS)
                         in step (rest, updateMat (curOpt, fn m => {
                              name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                              specular = #specular m, emissive = #emissive m,
                              shininess = #shininess m, opacity = dVal, ior = #ior m,
                              metallic = #metallic m, roughness = #roughness m,
                              illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                              mapBump = #mapBump m, mapNormal = #mapNormal m,
                              mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                              mapEmissive = #mapEmissive m
                            }), revAcc)
                         end
                     | [] => step (rest, curOpt, revAcc))
                  else if kwl = "tr" then
                    (case args of
                       vS :: _ =>
                         let val opVal = 1.0 - parseRealAt (ln, vS)
                         in step (rest, updateMat (curOpt, fn m => {
                              name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                              specular = #specular m, emissive = #emissive m,
                              shininess = #shininess m, opacity = opVal, ior = #ior m,
                              metallic = #metallic m, roughness = #roughness m,
                              illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                              mapBump = #mapBump m, mapNormal = #mapNormal m,
                              mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                              mapEmissive = #mapEmissive m
                            }), revAcc)
                         end
                     | [] => step (rest, curOpt, revAcc))
                  else if kwl = "ni" then
                    (case args of
                       vS :: _ =>
                         let val iorVal = parseRealAt (ln, vS)
                         in step (rest, updateMat (curOpt, fn m => {
                              name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                              specular = #specular m, emissive = #emissive m,
                              shininess = #shininess m, opacity = #opacity m, ior = iorVal,
                              metallic = #metallic m, roughness = #roughness m,
                              illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                              mapBump = #mapBump m, mapNormal = #mapNormal m,
                              mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                              mapEmissive = #mapEmissive m
                            }), revAcc)
                         end
                     | [] => step (rest, curOpt, revAcc))
                  else if kwl = "pm" then
                    (case args of
                       vS :: _ =>
                         let val pmVal = SOME (parseRealAt (ln, vS))
                         in step (rest, updateMat (curOpt, fn m => {
                              name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                              specular = #specular m, emissive = #emissive m,
                              shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                              metallic = pmVal, roughness = #roughness m,
                              illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                              mapBump = #mapBump m, mapNormal = #mapNormal m,
                              mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                              mapEmissive = #mapEmissive m
                            }), revAcc)
                         end
                     | [] => step (rest, curOpt, revAcc))
                  else if kwl = "pr" then
                    (case args of
                       vS :: _ =>
                         let val prVal = SOME (parseRealAt (ln, vS))
                         in step (rest, updateMat (curOpt, fn m => {
                              name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                              specular = #specular m, emissive = #emissive m,
                              shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                              metallic = #metallic m, roughness = prVal,
                              illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                              mapBump = #mapBump m, mapNormal = #mapNormal m,
                              mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                              mapEmissive = #mapEmissive m
                            }), revAcc)
                         end
                     | [] => step (rest, curOpt, revAcc))
                  else if kwl = "illum" then
                    (case args of
                       vS :: _ =>
                         let val iv = parseIntAt (ln, vS)
                         in step (rest, updateMat (curOpt, fn m => {
                              name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                              specular = #specular m, emissive = #emissive m,
                              shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                              metallic = #metallic m, roughness = #roughness m,
                              illumModel = iv, mapDiffuse = #mapDiffuse m,
                              mapBump = #mapBump m, mapNormal = #mapNormal m,
                              mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                              mapEmissive = #mapEmissive m
                            }), revAcc)
                         end
                     | [] => step (rest, curOpt, revAcc))
                  else if kwl = "map_kd" then
                    let val mp = extractMapFilename args
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = mp,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "map_bump" orelse kwl = "bump" then
                    let val mp = extractMapFilename args
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = mp, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "norm" orelse kwl = "map_kn" then
                    let val mp = extractMapFilename args
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = mp,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "map_pm" then
                    let val mp = extractMapFilename args
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = mp, mapRoughness = #mapRoughness m,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "map_pr" then
                    let val mp = extractMapFilename args
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = mp,
                         mapEmissive = #mapEmissive m
                       }), revAcc)
                    end
                  else if kwl = "map_ke" then
                    let val mp = extractMapFilename args
                    in step (rest, updateMat (curOpt, fn m => {
                         name = #name m, ambient = #ambient m, diffuse = #diffuse m,
                         specular = #specular m, emissive = #emissive m,
                         shininess = #shininess m, opacity = #opacity m, ior = #ior m,
                         metallic = #metallic m, roughness = #roughness m,
                         illumModel = #illumModel m, mapDiffuse = #mapDiffuse m,
                         mapBump = #mapBump m, mapNormal = #mapNormal m,
                         mapMetallic = #mapMetallic m, mapRoughness = #mapRoughness m,
                         mapEmissive = mp
                       }), revAcc)
                    end
                  else
                    step (rest, curOpt, revAcc)
                end
    in
      step (lines, NONE, [])
    end

  (* ---- OBJ parser ---- *)

  datatype parsed_face = Face of {
    objName : string,
    matName : string option,
    smoothGroup : int,
    corners : (int * int option * int option) list
  }

  type parsed_obj = {
    positions : real DynArray.t,
    colors : real DynArray.t,
    hasColors : bool,
    texcoords : real DynArray.t,
    normals : real DynArray.t,
    hasAnyVt : bool,
    hasAnyVn : bool,
    mtllibs : string list,
    faces : parsed_face DynArray.t,
    firstObjName : string option
  }

  fun resolveIndex (lineNo : int, kind : string, rawIdx : int, count : int) : int =
    let
      val idx = if rawIdx > 0 then rawIdx - 1 else if rawIdx < 0 then count + rawIdx else ~1
    in
      if idx < 0 orelse idx >= count then
        MeshError.failAt (MeshError.InvalidIndex, "OBJ_INDEX_OOB", lineSpan lineNo,
          kind ^ " index " ^ Int.toString rawIdx ^ " out of bounds for count " ^ Int.toString count)
      else idx
    end

  fun parseFaceCorner (lineNo : int, vCount : int, vtCount : int, vnCount : int, tok : string)
      : int * int option * int option =
    let
      val parts = String.fields (fn c => c = #"/") tok
      fun optIdx (kind, cnt, s) =
        if s = "" then NONE
        else SOME (resolveIndex (lineNo, kind, parseIntAt (lineNo, s), cnt))
    in
      case parts of
        [vS] =>
          if vS = "" then
            MeshError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
              "empty vertex index in face")
          else
            (resolveIndex (lineNo, "vertex", parseIntAt (lineNo, vS), vCount), NONE, NONE)
      | [vS, vtS] =>
          if vS = "" then
            MeshError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
              "empty vertex index in face")
          else
            (resolveIndex (lineNo, "vertex", parseIntAt (lineNo, vS), vCount),
             optIdx ("texcoord", vtCount, vtS),
             NONE)
      | [vS, vtS, vnS] =>
          if vS = "" then
            MeshError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
              "empty vertex index in face")
          else
            (resolveIndex (lineNo, "vertex", parseIntAt (lineNo, vS), vCount),
             optIdx ("texcoord", vtCount, vtS),
             optIdx ("normal", vnCount, vnS))
      | _ =>
          MeshError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
            "malformed face vertex tuple '" ^ tok ^ "'")
    end

  fun parseObjText (opts : read_options, text : string) : parsed_obj =
    let
      val lim = #limits opts
      val () = MeshLimits.checkBufferBytes (lim, IntInf.fromInt (String.size text))
      val posArr = DynArray.new (256, 0.0)
      val colArr = DynArray.new (256, 1.0)
      val hasColors = ref false
      val vtArr = DynArray.new (256, 0.0)
      val vnArr = DynArray.new (256, 0.0)
      val hasAnyVt = ref false
      val hasAnyVn = ref false
      val mtllibsRev = ref ([] : string list)
      val facesArr = DynArray.new (256, Face {objName = "", matName = NONE, smoothGroup = 0, corners = []})
      val curObj = ref "default"
      val firstObj = ref (NONE : string option)
      val curMat = ref (NONE : string option)
      val curSmooth = ref 0
      val vCountRef = ref 0
      val vtCountRef = ref 0
      val vnCountRef = ref 0

      fun pushCol4 (r, g, b, a) =
        (DynArray.push (colArr, r);
         DynArray.push (colArr, g);
         DynArray.push (colArr, b);
         DynArray.push (colArr, a))

      fun processLine (ln : int, line : string) =
        case splitSpaceTokens line of
          [] => ()
        | kw :: args =>
            if kw = "v" then
              let
                val nextV = !vCountRef + 1
                val () = MeshLimits.checkVertices (lim, nextV)
                val (x, y, z, colOpt) =
                  case args of
                    [xs, ys, zs] =>
                      (parseRealAt (ln, xs), parseRealAt (ln, ys), parseRealAt (ln, zs), NONE)
                  | [xs, ys, zs, ws] =>
                      let
                        val x = parseRealAt (ln, xs)
                        val y = parseRealAt (ln, ys)
                        val z = parseRealAt (ln, zs)
                        val w = parseRealAt (ln, ws)
                      in
                        if Real.abs w > 1.0e~12 andalso not (Real.== (w, 1.0)) then
                          (x / w, y / w, z / w, NONE)
                        else (x, y, z, NONE)
                      end
                  | [xs, ys, zs, rs, gs, bs] =>
                      (parseRealAt (ln, xs), parseRealAt (ln, ys), parseRealAt (ln, zs),
                       SOME (parseRealAt (ln, rs), parseRealAt (ln, gs), parseRealAt (ln, bs), 1.0))
                  | xs :: ys :: zs :: rs :: gs :: bs :: alS :: _ =>
                      (parseRealAt (ln, xs), parseRealAt (ln, ys), parseRealAt (ln, zs),
                       SOME (parseRealAt (ln, rs), parseRealAt (ln, gs), parseRealAt (ln, bs),
                             parseRealAt (ln, alS)))
                  | _ =>
                      MeshError.failAt (MeshError.Syntax, "OBJ_BAD_VERTEX", lineSpan ln,
                        "expected 'v x y z'")
              in
                DynArray.push (posArr, x);
                DynArray.push (posArr, y);
                DynArray.push (posArr, z);
                (case colOpt of
                   NONE => pushCol4 (1.0, 1.0, 1.0, 1.0)
                 | SOME c4 => (hasColors := true; pushCol4 c4));
                vCountRef := nextV
              end
            else if kw = "vt" then
              let
                val nextVt = !vtCountRef + 1
                val () = MeshLimits.checkVertices (lim, nextVt)
                val (u, v) =
                  case args of
                    [us] => (parseRealAt (ln, us), 0.0)
                  | us :: vs :: _ => (parseRealAt (ln, us), parseRealAt (ln, vs))
                  | _ =>
                      MeshError.failAt (MeshError.Syntax, "OBJ_BAD_TEXCOORD", lineSpan ln,
                        "expected 'vt u [v]'")
                val vFinal = if #flipV opts then 1.0 - v else v
              in
                DynArray.push (vtArr, u);
                DynArray.push (vtArr, vFinal);
                vtCountRef := nextVt
              end
            else if kw = "vn" then
              let
                val nextVn = !vnCountRef + 1
                val () = MeshLimits.checkVertices (lim, nextVn)
                val (dx, dy, dz) =
                  case args of
                    dxS :: dyS :: dzS :: _ =>
                      (parseRealAt (ln, dxS), parseRealAt (ln, dyS), parseRealAt (ln, dzS))
                  | _ =>
                      MeshError.failAt (MeshError.Syntax, "OBJ_BAD_NORMAL", lineSpan ln,
                        "expected 'vn x y z'")
              in
                DynArray.push (vnArr, dx);
                DynArray.push (vnArr, dy);
                DynArray.push (vnArr, dz);
                vnCountRef := nextVn
              end
            else if kw = "f" then
              let
                val arity = List.length args
                val () = MeshLimits.checkPolygons (lim, DynArray.length facesArr + 1)
                val () = MeshLimits.checkPolygonArity (lim, arity)
                val vc = !vCountRef
                val vtc = !vtCountRef
                val vnc = !vnCountRef
                val corners = List.map (fn tok =>
                  let val c as (_, vtOpt, vnOpt) = parseFaceCorner (ln, vc, vtc, vnc, tok)
                  in
                    if Option.isSome vtOpt then hasAnyVt := true else ();
                    if Option.isSome vnOpt then hasAnyVn := true else ();
                    c
                  end) args
              in
                DynArray.push (facesArr, Face {
                  objName = !curObj,
                  matName = !curMat,
                  smoothGroup = !curSmooth,
                  corners = corners
                })
              end
            else if kw = "o" then
              let val nm = joinRestTokens args
              in
                curObj := (if nm = "" then "default" else nm);
                if not (Option.isSome (!firstObj)) andalso nm <> "" then firstObj := SOME nm else ()
              end
            else if kw = "g" then
              let val nm = joinRestTokens args
              in
                if not (Option.isSome (!firstObj)) andalso nm <> "" then firstObj := SOME nm else ()
              end
            else if kw = "usemtl" then
              let val nm = joinRestTokens args
              in curMat := (if nm = "" then NONE else SOME nm) end
            else if kw = "mtllib" then
              let val path = joinRestTokens args
              in if path <> "" then mtllibsRev := path :: (!mtllibsRev) else () end
            else if kw = "s" then
              (case args of
                 [] => curSmooth := 0
               | a :: _ =>
                   let val al = Ascii.toLower a
                   in
                     if al = "off" orelse al = "0" then curSmooth := 0
                     else curSmooth := (case Int.fromString a of SOME k => k | NONE => 1)
                   end)
            else ()

      val () = List.app processLine (logicalLines text)
    in
      {
        positions = posArr,
        colors = colArr,
        hasColors = !hasColors,
        texcoords = vtArr,
        normals = vnArr,
        hasAnyVt = !hasAnyVt,
        hasAnyVn = !hasAnyVn,
        mtllibs = List.rev (!mtllibsRev),
        faces = facesArr,
        firstObjName = !firstObj
      }
    end

  fun buildPolyFromFaces (parsed : parsed_obj,
                          faceIndices : int vector,
                          matIdOf : string option -> int,
                          hasMats : bool,
                          nameOpt : string option) : PolyMesh.t =
    let
      val nFaces = Vector.length faceIndices
    in
      if nFaces = 0 andalso DynArray.length (#positions parsed) = 0 then PolyMesh.empty
      else
        let
          val facesArr = #faces parsed
          val needFallbackVt = ref false
          val needFallbackVn = ref false
          val totalCorners = ref 0
          val () =
            Vector.app (fn fi =>
              let val Face {corners, ...} = DynArray.sub (facesArr, fi)
              in
                totalCorners := !totalCorners + List.length corners;
                List.app (fn (_, vtOpt, vnOpt) =>
                  (if #hasAnyVt parsed andalso not (Option.isSome vtOpt) then needFallbackVt := true else ();
                   if #hasAnyVn parsed andalso not (Option.isSome vnOpt) then needFallbackVn := true else ()))
                  corners
              end) faceIndices
          val cc = !totalCorners
          val baseVtCount = DynArray.length (#texcoords parsed) div 2
          val baseVnCount = DynArray.length (#normals parsed) div 3
          val uvsOpt =
            if not (#hasAnyVt parsed) then NONE
            else
              let
                val extra = if !needFallbackVt then 2 else 0
                val n = DynArray.length (#texcoords parsed)
              in
                SOME (RealVector.tabulate (n + extra, fn i =>
                  if i < n then DynArray.sub (#texcoords parsed, i) else 0.0))
              end
          val normsOpt =
            if not (#hasAnyVn parsed) then NONE
            else
              let
                val extra = if !needFallbackVn then 3 else 0
                val n = DynArray.length (#normals parsed)
              in
                SOME (RealVector.tabulate (n + extra, fn i =>
                  if i < n then DynArray.sub (#normals parsed, i) else 0.0))
              end
          val colsOpt =
            if not (#hasColors parsed) then NONE
            else SOME (RealVector.tabulate (DynArray.length (#colors parsed), fn i =>
              DynArray.sub (#colors parsed, i)))
          val posVec = RealVector.tabulate (DynArray.length (#positions parsed), fn i =>
            DynArray.sub (#positions parsed, i))
          val offsArr = Array.array (nFaces + 1, 0)
          val fpArr = Array.array (cc, 0)
          val ftOptArr = if #hasAnyVt parsed then SOME (Array.array (cc, 0)) else NONE
          val fnOptArr = if #hasAnyVn parsed then SOME (Array.array (cc, 0)) else NONE
          val fcOptArr = if #hasColors parsed then SOME (Array.array (cc, 0)) else NONE
          val fmOptArr = if hasMats then SOME (Array.array (nFaces, 0)) else NONE
          val fsArr = Array.array (nFaces, 0)
          val hasAnySmooth = ref false
          val cursor = ref 0
          val () =
            Vector.appi (fn (fiOut, fiIn) =>
              let
                val Face {matName, smoothGroup, corners, ...} = DynArray.sub (facesArr, fiIn)
                val () = if smoothGroup <> 0 then hasAnySmooth := true else ()
                val () = Array.update (fsArr, fiOut, smoothGroup)
                val () =
                  case fmOptArr of
                    NONE => ()
                  | SOME a => Array.update (a, fiOut, matIdOf matName)
              in
                List.app (fn (vi, vtOpt, vnOpt) =>
                  let val c = !cursor
                  in
                    Array.update (fpArr, c, vi);
                    (case ftOptArr of
                       NONE => ()
                     | SOME a => Array.update (a, c, Option.getOpt (vtOpt, baseVtCount)));
                    (case fnOptArr of
                       NONE => ()
                     | SOME a => Array.update (a, c, Option.getOpt (vnOpt, baseVnCount)));
                    (case fcOptArr of
                       NONE => ()
                     | SOME a => Array.update (a, c, vi));
                    cursor := c + 1
                  end) corners;
                Array.update (offsArr, fiOut + 1, !cursor)
              end) faceIndices
        in
          PolyMesh.fromRaw {
            name = nameOpt,
            positions = posVec,
            normals = normsOpt,
            texcoords = uvsOpt,
            colors = colsOpt,
            faceOffsets = Array.vector offsArr,
            facePositions = Array.vector fpArr,
            faceNormals = Option.map Array.vector fnOptArr,
            faceTexcoords = Option.map Array.vector ftOptArr,
            faceColors = Option.map Array.vector fcOptArr,
            faceMaterialIds = Option.map Array.vector fmOptArr,
            faceSmoothingGroups = if !hasAnySmooth then SOME (Array.vector fsArr) else NONE
          }
        end
    end

  fun decodePoly (opts : read_options) (text : string) : PolyMesh.t =
    let
      val parsed = parseObjText (opts, text)
      val nFaces = DynArray.length (#faces parsed)
      val allFaces = Vector.tabulate (nFaces, fn i => i)
    in
      buildPolyFromFaces (parsed, allFaces, fn _ => 0, false, #firstObjName parsed)
    end

  fun decodeMesh (opts : read_options) (text : string) : Mesh.t =
    PolyMesh.toMesh (#triangulateMode opts) (decodePoly opts text)

  (* ---- Texture & Scene assembly ---- *)

  fun decodeImageBytes (limits : MeshLimits.limits, path : string, bytes : Word8Vector.vector) : Image.t option =
    let
      val n = Word8Vector.length bytes
      val () =
        if IntInf.fromInt n > #maxTextureBytes limits then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_TEXTURE_BYTES",
            "texture '" ^ path ^ "' size exceeds maxTextureBytes")
        else ()
      val maxPixels =
        let val mp = IntInf.toInt (#maxTextureBytes limits div IntInf.fromInt 4)
                     handle Overflow => 67108864
        in Int.min (67108864, Int.max (1024, mp)) end
      fun isPng () =
        n >= 8
        andalso Word8Vector.sub (bytes, 0) = 0wx89
        andalso Word8Vector.sub (bytes, 1) = 0wx50
        andalso Word8Vector.sub (bytes, 2) = 0wx4E
        andalso Word8Vector.sub (bytes, 3) = 0wx47
      fun isJpeg () =
        n >= 2
        andalso Word8Vector.sub (bytes, 0) = 0wxFF
        andalso Word8Vector.sub (bytes, 1) = 0wxD8
    in
      if isPng () then
        let
          val pngLim : Png.limits = {
            maxWidth = 32768,
            maxHeight = 32768,
            maxPixels = maxPixels,
            maxMetadataBytes = 16777216,
            maxFrames = 64
          }
          val img =
            Png.decodeWithLimits pngLim bytes
            handle Png.PngError {code = Png.LimitExceeded, message, ...} =>
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_TEXTURE_PNG", message)
            | Png.PngError {message, ...} =>
              MeshError.fail (MeshError.Format, "OBJ_PNG_DECODE", message)
        in
          SOME img
        end
      else if isJpeg () then
        let
          val jpegLim : Jpeg.limits = {
            maxWidth = 32768,
            maxHeight = 32768,
            maxPixels = maxPixels,
            maxMetadataBytes = 16777216,
            maxScans = 64
          }
          val img =
            Jpeg.decodeWithLimits jpegLim bytes
            handle Jpeg.JpegError {code = Jpeg.LimitExceeded, message, ...} =>
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_TEXTURE_JPEG", message)
            | Jpeg.JpegError {message, ...} =>
              MeshError.fail (MeshError.Format, "OBJ_JPEG_DECODE", message)
        in
          SOME img
        end
      else NONE
    end

  fun decodeScene (opts : read_options) (text : string) : loaded_obj =
    let
      val lim = #limits opts
      val parsed = parseObjText (opts, text)
      (* Deduplicate mtllibs while preserving order *)
      val seenMtlLib : unit StringTable.table = StringTable.new 8
      val loadedMtlsRev = ref ([] : mtl_material list)
      val () =
        List.app (fn libPath =>
          if StringTable.member (seenMtlLib, libPath) then ()
          else
            (StringTable.insert (seenMtlLib, libPath, ());
             case #resolver opts libPath of
               NONE => ()
             | SOME bytes =>
                 let
                   val () = MeshLimits.checkBufferBytes (lim, IntInf.fromInt (Word8Vector.length bytes))
                   val mats = decodeMtl lim (Byte.bytesToString bytes)
                 in
                   loadedMtlsRev := List.revAppend (mats, !loadedMtlsRev)
                 end))
          (#mtllibs parsed)
      val mtls = List.rev (!loadedMtlsRev)
      val matTable : int StringTable.table = StringTable.new 16
      val matsDyn = DynArray.fromList mtls
      val () =
        DynArray.appi (fn (i, m) => StringTable.insert (matTable, #name m, i)) matsDyn

      val facesArr = #faces parsed
      val nFaces = DynArray.length facesArr
      val hasUsedMats = ref false
      val () =
        let
          fun scan f =
            if f >= nFaces then ()
            else
              let val Face {matName, ...} = DynArray.sub (facesArr, f)
              in
                case matName of
                  NONE => scan (f + 1)
                | SOME nm =>
                    (hasUsedMats := true;
                     if not (StringTable.member (matTable, nm)) then
                       let val idx = DynArray.length matsDyn
                       in
                         StringTable.insert (matTable, nm, idx);
                         DynArray.push (matsDyn, emptyMtl nm)
                       end
                     else ();
                     scan (f + 1))
              end
        in
          scan 0
        end
      val allMtls = DynArray.toList matsDyn
      val matList =
        if null allMtls andalso not (!hasUsedMats) then [] else allMtls

      (* Load textures referenced by materials *)
      val imgIdxMap : int StringTable.table = StringTable.new 16
      val imgSlotsDyn = DynArray.new (8, {name = NONE, uri = NONE, mimeType = NONE} : MeshScene.image_slot)
      val texSlotsDyn = DynArray.new (8, {name = NONE, imageIndex = 0, samplerIndex = SOME 0} : MeshScene.texture_slot)
      val decodedImgsDyn = DynArray.new (8, NONE : Image.t option)

      fun registerTexture (pathOpt : string option) : MeshScene.texture_info option =
        case pathOpt of
          NONE => NONE
        | SOME path =>
            let
              val imgIdx =
                case StringTable.find (imgIdxMap, path) of
                  SOME idx => idx
                | NONE =>
                    let
                      val idx = DynArray.length imgSlotsDyn
                      val imgOpt =
                        if not (#loadTextures opts) then NONE
                        else
                          case #resolver opts path of
                            NONE => NONE
                          | SOME bytes => decodeImageBytes (lim, path, bytes)
                      val () = StringTable.insert (imgIdxMap, path, idx)
                      val () = DynArray.push (imgSlotsDyn, {
                        name = SOME path,
                        uri = SOME path,
                        mimeType = NONE
                      })
                      val () = DynArray.push (decodedImgsDyn, imgOpt)
                      val () = DynArray.push (texSlotsDyn, {
                        name = SOME path,
                        imageIndex = idx,
                        samplerIndex = SOME 0
                      })
                    in
                      idx
                    end
            in
              SOME {
                textureIndex = imgIdx,
                texCoord = 0,
                scale = 1.0,
                transform = NONE
              }
            end

      fun mtlToPbr (m : mtl_material) : MeshScene.pbr_material =
        let
          val (dr, dg, db) = #diffuse m
          val (er, eg, eb) = #emissive m
          val rough =
            case #roughness m of
              SOME r => r
            | NONE =>
                let val ns = Real.max (0.0, #shininess m)
                in Real.min (1.0, Real.max (0.04, Math.sqrt (2.0 / (ns + 2.0)))) end
          val metal = Option.getOpt (#metallic m, 0.0)
          val normTex =
            case #mapNormal m of
              SOME p => registerTexture (SOME p)
            | NONE => registerTexture (#mapBump m)
          val mrTex =
            case #mapRoughness m of
              SOME p => registerTexture (SOME p)
            | NONE => registerTexture (#mapMetallic m)
        in
          {
            name = SOME (#name m),
            baseColorFactor = (dr, dg, db, #opacity m),
            baseColorTexture = registerTexture (#mapDiffuse m),
            metallicFactor = metal,
            roughnessFactor = rough,
            metallicRoughnessTexture = mrTex,
            normalTexture = normTex,
            occlusionTexture = NONE,
            emissiveFactor = (er, eg, eb),
            emissiveStrength = 1.0,
            emissiveTexture = registerTexture (#mapEmissive m),
            alphaMode = if #opacity m < 0.999 then MeshScene.AlphaBlend else MeshScene.AlphaOpaque,
            doubleSided = false,
            unlit = false,
            ior = #ior m,
            specularFactor = 1.0,
            specularColorFactor = #specular m,
            transmissionFactor = 0.0,
            clearcoatFactor = 0.0,
            clearcoatRoughnessFactor = 0.0,
            sheenColorFactor = (0.0, 0.0, 0.0),
            sheenRoughnessFactor = 0.0
          }
        end

      val pbrMatsVec =
        if null matList then Vector.fromList [MeshScene.defaultMaterial]
        else Vector.fromList (List.map mtlToPbr matList)

      fun matIdOf (NONE) = 0
        | matIdOf (SOME nm) = Option.getOpt (StringTable.find (matTable, nm), 0)

      val hasMats = not (null matList)

      (* Group faces by object name preserving first-seen order *)
      val objOrderRev = ref ([] : string list)
      val objBuckets : int DynArray.t StringTable.table = StringTable.new 8
      val () =
        let
          fun loop f =
            if f >= nFaces then ()
            else
              let
                val Face {objName, ...} = DynArray.sub (facesArr, f)
                val da =
                  case StringTable.find (objBuckets, objName) of
                    SOME d => d
                  | NONE =>
                      let val d = DynArray.new (32, 0)
                      in
                        objOrderRev := objName :: (!objOrderRev);
                        StringTable.insert (objBuckets, objName, d);
                        d
                      end
              in
                DynArray.push (da, f);
                loop (f + 1)
              end
        in
          loop 0
        end
      val objNames = List.rev (!objOrderRev)

      val (meshesVec, nodesVec, rootsVec) =
        if null objNames then
          let
            val m = PolyMesh.toMesh (#triangulateMode opts)
              (buildPolyFromFaces (parsed, Vector.fromList [], matIdOf, hasMats, #firstObjName parsed))
          in
            if Mesh.vertexCount m = 0 then
              (Vector.fromList [], Vector.fromList [], Vector.fromList [])
            else
              (Vector.fromList [m],
               Vector.fromList [{
                 name = #firstObjName parsed,
                 transform = MeshScene.identityTransform,
                 children = Vector.fromList [],
                 meshIndex = SOME 0,
                 skinIndex = NONE,
                 cameraIndex = NONE,
                 lightIndex = NONE,
                 morphWeights = NONE,
                 instanceTransforms = NONE
               }],
               Vector.fromList [0])
          end
        else
          let
            val meshes = Vector.fromList (List.map (fn nm =>
              let
                val da = StringTable.lookup (objBuckets, nm)
                val pm = buildPolyFromFaces (parsed, DynArray.toVector da, matIdOf, hasMats, SOME nm)
                val rawTri = PolyMesh.toMesh (#triangulateMode opts) pm
              in
                MeshRepair.removeUnreferencedVertices rawTri
              end) objNames)
            val nodes = Vector.tabulate (List.length objNames, fn i => {
              name = SOME (List.nth (objNames, i)),
              transform = MeshScene.identityTransform,
              children = Vector.fromList [],
              meshIndex = SOME i,
              skinIndex = NONE,
              cameraIndex = NONE,
              lightIndex = NONE,
              morphWeights = NONE,
              instanceTransforms = NONE
            })
            val roots = Vector.tabulate (Vector.length nodes, fn i => i)
          in
            (meshes, nodes, roots)
          end

      val samplersVec =
        if DynArray.length texSlotsDyn > 0 then Vector.fromList [MeshScene.defaultSampler]
        else Vector.fromList []

      val scene : MeshScene.scene = {
        name = #firstObjName parsed,
        meshes = meshesVec,
        materials = pbrMatsVec,
        images = DynArray.toVector imgSlotsDyn,
        textures = DynArray.toVector texSlotsDyn,
        samplers = samplersVec,
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = nodesVec,
        roots = rootsVec,
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val () = MeshScene.validate lim scene
    in
      {
        scene = scene,
        images = DynArray.toVector decodedImgsDyn,
        materials = allMtls
      }
    end

  (* ---- Encoding OBJ and MTL ---- *)

  fun fmtReal (x : real) : string =
    let
      val v = if Real.== (x, 0.0) then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 9)) v
    in
      String.map (fn #"~" => #"-" | c => c) s
    end

  fun encodePoly (opts : write_options) (pm : PolyMesh.t) : string =
    let
      val buf = CharBuf.new 1024
      val () =
        case #mtlFilename opts of
          NONE => ()
        | SOME fnm => CharBuf.pushString (buf, "mtllib " ^ fnm ^ "\n")
      val raw = PolyMesh.toRaw pm
      val pos = #positions raw
      val vc = PolyMesh.vertexCount pm
      val hasCols = #writeVertexColors opts andalso Option.isSome (#colors raw)
      val () =
        let
          fun loopV i =
            if i >= vc then ()
            else
              let
                val x = fmtReal (RealVector.sub (pos, 3 * i))
                val y = fmtReal (RealVector.sub (pos, 3 * i + 1))
                val z = fmtReal (RealVector.sub (pos, 3 * i + 2))
              in
                CharBuf.pushString (buf, "v " ^ x ^ " " ^ y ^ " " ^ z);
                (case (hasCols, #colors raw) of
                   (true, SOME cs) =>
                     CharBuf.pushString (buf,
                       " " ^ fmtReal (RealVector.sub (cs, 4 * i))
                       ^ " " ^ fmtReal (RealVector.sub (cs, 4 * i + 1))
                       ^ " " ^ fmtReal (RealVector.sub (cs, 4 * i + 2)))
                 | _ => ());
                CharBuf.pushChar (buf, #"\n");
                loopV (i + 1)
              end
        in
          loopV 0
        end
      val writeUv = #writeTexcoords opts andalso Option.isSome (#texcoords raw)
      val () =
        if not writeUv then ()
        else
          let
            val uvs = valOf (#texcoords raw)
            val nUv = RealVector.length uvs div 2
            fun loopVt i =
              if i >= nUv then ()
              else
                let
                  val u = RealVector.sub (uvs, 2 * i)
                  val v0 = RealVector.sub (uvs, 2 * i + 1)
                  val v = if #flipV opts then 1.0 - v0 else v0
                in
                  CharBuf.pushString (buf, "vt " ^ fmtReal u ^ " " ^ fmtReal v ^ "\n");
                  loopVt (i + 1)
                end
          in
            loopVt 0
          end
      val writeNorm = #writeNormals opts andalso Option.isSome (#normals raw)
      val () =
        if not writeNorm then ()
        else
          let
            val ns = valOf (#normals raw)
            val nN = RealVector.length ns div 3
            fun loopVn i =
              if i >= nN then ()
              else
                (CharBuf.pushString (buf,
                   "vn " ^ fmtReal (RealVector.sub (ns, 3 * i))
                   ^ " " ^ fmtReal (RealVector.sub (ns, 3 * i + 1))
                   ^ " " ^ fmtReal (RealVector.sub (ns, 3 * i + 2)) ^ "\n");
                 loopVn (i + 1))
          in
            loopVn 0
          end
      val fc = PolyMesh.faceCount pm
      val offs = #faceOffsets raw
      val fp = #facePositions raw
      val ftOpt = if writeUv then #faceTexcoords raw else NONE
      val fnOpt = if writeNorm then #faceNormals raw else NONE
      val fmOpt = #faceMaterialIds raw
      val fsOpt = #faceSmoothingGroups raw
      val lastMat = ref (NONE : int option)
      val lastSmooth = ref (NONE : int option)
      val () =
        let
          fun loopF f =
            if f >= fc then ()
            else
              let
                val () =
                  case fmOpt of
                    NONE => ()
                  | SOME fm =>
                      let val mid = Vector.sub (fm, f)
                      in
                        if !lastMat <> SOME mid then
                          (lastMat := SOME mid;
                           CharBuf.pushString (buf, "usemtl mat_" ^ Int.toString mid ^ "\n"))
                        else ()
                      end
                val () =
                  case fsOpt of
                    NONE => ()
                  | SOME fs =>
                      let val sg = Vector.sub (fs, f)
                      in
                        if !lastSmooth <> SOME sg then
                          (lastSmooth := SOME sg;
                           CharBuf.pushString (buf,
                             "s " ^ (if sg = 0 then "off" else Int.toString sg) ^ "\n"))
                        else ()
                      end
                val a = Vector.sub (offs, f)
                val b = Vector.sub (offs, f + 1)
                fun loopC c =
                  if c >= b then ()
                  else
                    let
                      val vi = Vector.sub (fp, c) + 1
                      val vti = Option.map (fn ft => Vector.sub (ft, c) + 1) ftOpt
                      val vni = Option.map (fn fnv => Vector.sub (fnv, c) + 1) fnOpt
                    in
                      CharBuf.pushChar (buf, #" ");
                      CharBuf.pushString (buf, Int.toString vi);
                      (case (vti, vni) of
                         (NONE, NONE) => ()
                       | (SOME t, NONE) => CharBuf.pushString (buf, "/" ^ Int.toString t)
                       | (NONE, SOME n) => CharBuf.pushString (buf, "//" ^ Int.toString n)
                       | (SOME t, SOME n) => CharBuf.pushString (buf, "/" ^ Int.toString t ^ "/" ^ Int.toString n));
                      loopC (c + 1)
                    end
              in
                CharBuf.pushChar (buf, #"f");
                loopC a;
                CharBuf.pushChar (buf, #"\n");
                loopF (f + 1)
              end
        in
          loopF 0
        end
    in
      CharBuf.toString buf
    end

  fun encodeMesh (opts : write_options) (m : Mesh.t) : string =
    encodePoly opts (PolyMesh.fromMesh m)

  fun encodeMtl (mats : mtl_material list) : string =
    let
      val buf = CharBuf.new 512
      fun pushRgb (tag, (r, g, b)) =
        CharBuf.pushString (buf, tag ^ " " ^ fmtReal r ^ " " ^ fmtReal g ^ " " ^ fmtReal b ^ "\n")
      fun pushOptMap (tag, opt) =
        case opt of
          NONE => ()
        | SOME s => CharBuf.pushString (buf, tag ^ " " ^ s ^ "\n")
      fun writeOne (m : mtl_material) =
        (CharBuf.pushString (buf, "newmtl " ^ #name m ^ "\n");
         pushRgb ("Ka", #ambient m);
         pushRgb ("Kd", #diffuse m);
         pushRgb ("Ks", #specular m);
         pushRgb ("Ke", #emissive m);
         CharBuf.pushString (buf, "Ns " ^ fmtReal (#shininess m) ^ "\n");
         CharBuf.pushString (buf, "d " ^ fmtReal (#opacity m) ^ "\n");
         CharBuf.pushString (buf, "Ni " ^ fmtReal (#ior m) ^ "\n");
         CharBuf.pushString (buf, "illum " ^ Int.toString (#illumModel m) ^ "\n");
         Option.app (fn pm => CharBuf.pushString (buf, "Pm " ^ fmtReal pm ^ "\n")) (#metallic m);
         Option.app (fn pr => CharBuf.pushString (buf, "Pr " ^ fmtReal pr ^ "\n")) (#roughness m);
         pushOptMap ("map_Kd", #mapDiffuse m);
         pushOptMap ("map_Bump", #mapBump m);
         pushOptMap ("norm", #mapNormal m);
         pushOptMap ("map_Pm", #mapMetallic m);
         pushOptMap ("map_Pr", #mapRoughness m);
         pushOptMap ("map_Ke", #mapEmissive m);
         CharBuf.pushChar (buf, #"\n"))
    in
      List.app writeOne mats;
      CharBuf.toString buf
    end

  fun readFile (opts : read_options) (path : string) : loaded_obj =
    let
      val lim = #limits opts
      val bytes =
        FileIo.readBytesBounded (#maxBufferBytes lim, path)
        handle FileIo.FileTooLarge {limit, ...} =>
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_BUFFER_BYTES",
            "OBJ file exceeds maxBufferBytes (" ^ IntInf.toString limit ^ ")")
        | IO.Io {name, function, ...} =>
          MeshError.fail (MeshError.IoError, "OBJ_OPEN_FAILED",
            "cannot read OBJ file '" ^ name ^ "' (" ^ function ^ ")")
      val dir = OS.Path.dir path
      val baseDir = if dir = "" then "." else dir
      val opts' : read_options = {
        limits = lim,
        resolver = sandboxDirResolver baseDir,
        triangulateMode = #triangulateMode opts,
        flipV = #flipV opts,
        loadTextures = #loadTextures opts
      }
    in
      decodeScene opts' (Byte.bytesToString bytes)
    end

  fun writeFile (opts : write_options) (path : string) (m : Mesh.t) : unit =
    FileIo.writeText (path, encodeMesh opts m)
    handle IO.Io {name, function, ...} =>
      MeshError.fail (MeshError.IoError, "OBJ_WRITE_FAILED",
        "cannot write OBJ file '" ^ name ^ "' (" ^ function ^ ")")
end
