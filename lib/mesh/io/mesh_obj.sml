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
    limits : MeshIoLimits.limits,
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

  val sandboxDirResolver : string -> resolver =
    MeshIoUtil.sandboxDirResolver {
      prefix = "OBJ",
      percentDecode = false,
      rejectUriScheme = false
    }

  val defaultReadOptions : read_options = {
    limits = MeshIoLimits.default,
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

  val lineSpan = MeshIoError.lineSpan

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

  fun logicalLines (rawText : string) : (int * string) list =
    let
      val text = MeshIoUtil.stripUtf8Bom rawText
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
        in
          if m > 0 andalso String.sub (s, m - 1) = #"\\" then
            SOME (String.substring (s, 0, m - 1))
          else NONE
        end
      fun merge ([], curOpt, outRev) =
            (case curOpt of
               NONE => List.rev outRev
             | SOME (ln, fragsRev) => List.rev ((ln, String.concat (List.rev fragsRev)) :: outRev))
        | merge ((ln, rawLine) :: rest, curOpt, outRev) =
            let
              val line = stripCommentAndCr rawLine
            in
              case endsWithBackslash line of
                SOME prefix =>
                  (case curOpt of
                     NONE => merge (rest, SOME (ln, [" ", prefix]), outRev)
                   | SOME (ln0, fragsRev) => merge (rest, SOME (ln0, " " :: prefix :: fragsRev), outRev))
              | NONE =>
                  (case curOpt of
                     NONE => merge (rest, NONE, (ln, line) :: outRev)
                   | SOME (ln0, fragsRev) =>
                       merge (rest, NONE, (ln0, String.concat (List.rev (line :: fragsRev))) :: outRev))
            end
    in
      merge (raw, NONE, [])
    end

  fun parseRealAt (lineNo : int, s : string) : real =
    case MeshIoUtil.parseStrictReal s of
      MeshIoUtil.RealOk r => r
    | MeshIoUtil.RealNonFinite =>
        MeshIoError.failAt (MeshError.Degenerate, "OBJ_NONFINITE_FLOAT", lineSpan lineNo,
          "non-finite floating-point value '" ^ s ^ "'")
    | MeshIoUtil.RealInvalid =>
        MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_FLOAT", lineSpan lineNo,
          "invalid floating-point value '" ^ s ^ "'")

  fun parseIntAt (lineNo : int, s : string) : int =
    case MeshIoUtil.parseStrictInt s of
      MeshIoUtil.IntOk k => k
    | MeshIoUtil.IntOverflow =>
        MeshIoError.failAt (MeshError.InvalidIndex, "OBJ_INT_OVERFLOW", lineSpan lineNo,
          "integer value out of range '" ^ s ^ "'")
    | MeshIoUtil.IntInvalid =>
        MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_INT", lineSpan lineNo,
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
        MeshIoError.failAt (MeshError.Syntax, "MTL_BAD_RGB", lineSpan lineNo,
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
                        (case MeshIoUtil.parseStrictReal x of
                           MeshIoUtil.RealOk _ => dropNums (k + 1, ys)
                         | _ => xs)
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

  fun decodeMtl (limits : MeshIoLimits.limits) (text : string) : mtl_material list =
    let
      val () = MeshIoLimits.validate limits
      val () = MeshIoLimits.checkBufferBytes (limits, IntInf.fromInt (String.size text))
      val lines = logicalLines text
      fun updateMat (curOpt : mtl_material option, f : mtl_material -> mtl_material) =
        case curOpt of
          NONE => NONE
        | SOME m => SOME (f m)
      val maxMtls = #maxBuffers (MeshIoLimits.core limits)
      fun step ([], curOpt, revAcc, _) =
            (case curOpt of
               NONE => List.rev revAcc
             | SOME m => List.rev (m :: revAcc))
        | step ((ln, line) :: rest, curOpt, revAcc, matCount) =
            case splitSpaceTokens line of
              [] => step (rest, curOpt, revAcc, matCount)
            | kw :: args =>
                let val kwl = Ascii.toLower kw
                in
                  if kwl = "newmtl" then
                    let
                      val name = joinRestTokens args
                      val (nextRev, nextCount) =
                        case curOpt of
                          NONE => (revAcc, matCount)
                        | SOME m => (m :: revAcc, matCount + 1)
                      val () =
                        if nextCount >= maxMtls then
                          MeshError.fail (MeshError.LimitExceeded, "LIMIT_MTL_COUNT",
                            "MTL material count exceeds limit")
                        else ()
                    in
                      step (rest, SOME (emptyMtl name), nextRev, nextCount)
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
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
                            }), revAcc, matCount)
                         end
                     | [] => step (rest, curOpt, revAcc, matCount))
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
                            }), revAcc, matCount)
                         end
                     | [] => step (rest, curOpt, revAcc, matCount))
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
                            }), revAcc, matCount)
                         end
                     | [] => step (rest, curOpt, revAcc, matCount))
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
                            }), revAcc, matCount)
                         end
                     | [] => step (rest, curOpt, revAcc, matCount))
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
                            }), revAcc, matCount)
                         end
                     | [] => step (rest, curOpt, revAcc, matCount))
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
                            }), revAcc, matCount)
                         end
                     | [] => step (rest, curOpt, revAcc, matCount))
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
                            }), revAcc, matCount)
                         end
                     | [] => step (rest, curOpt, revAcc, matCount))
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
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
                       }), revAcc, matCount)
                    end
                  else
                    step (rest, curOpt, revAcc, matCount)
                end
    in
      step (lines, NONE, [], 0)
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
        MeshIoError.failAt (MeshError.InvalidIndex, "OBJ_INDEX_OOB", lineSpan lineNo,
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
            MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
              "empty vertex index in face")
          else
            (resolveIndex (lineNo, "vertex", parseIntAt (lineNo, vS), vCount), NONE, NONE)
      | [vS, vtS] =>
          if vS = "" then
            MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
              "empty vertex index in face")
          else
            (resolveIndex (lineNo, "vertex", parseIntAt (lineNo, vS), vCount),
             optIdx ("texcoord", vtCount, vtS),
             NONE)
      | [vS, vtS, vnS] =>
          if vS = "" then
            MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
              "empty vertex index in face")
          else
            (resolveIndex (lineNo, "vertex", parseIntAt (lineNo, vS), vCount),
             optIdx ("texcoord", vtCount, vtS),
             optIdx ("normal", vnCount, vnS))
      | _ =>
          MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_FACE_VERTEX", lineSpan lineNo,
            "malformed face vertex tuple '" ^ tok ^ "'")
    end

  fun parseObjText (opts : read_options, text : string) : parsed_obj =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val () = MeshIoLimits.checkBufferBytes (lim, IntInf.fromInt (String.size text))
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
                val () = MeshIoLimits.checkVertices (lim, nextV)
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
                          let
                            val px = x / w
                            val py = y / w
                            val pz = z / w
                          in
                            if Real.isFinite px andalso Real.isFinite py andalso Real.isFinite pz then
                              (px, py, pz, NONE)
                            else
                              MeshIoError.failAt (MeshError.Degenerate, "OBJ_NONFINITE_FLOAT", lineSpan ln,
                                "homogeneous vertex division produced non-finite coordinate")
                          end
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
                      MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_VERTEX", lineSpan ln,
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
                val () = MeshIoLimits.checkVertices (lim, nextVt)
                val (u, v) =
                  case args of
                    [us] => (parseRealAt (ln, us), 0.0)
                  | us :: vs :: _ => (parseRealAt (ln, us), parseRealAt (ln, vs))
                  | _ =>
                      MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_TEXCOORD", lineSpan ln,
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
                val () = MeshIoLimits.checkVertices (lim, nextVn)
                val (dx, dy, dz) =
                  case args of
                    dxS :: dyS :: dzS :: _ =>
                      (parseRealAt (ln, dxS), parseRealAt (ln, dyS), parseRealAt (ln, dzS))
                  | _ =>
                      MeshIoError.failAt (MeshError.Syntax, "OBJ_BAD_NORMAL", lineSpan ln,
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
                val () = MeshIoLimits.checkPolygons (lim, DynArray.length facesArr + 1)
                val () = MeshIoLimits.checkPolygonArity (lim, arity)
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
                     else
                       curSmooth :=
                         (case MeshIoUtil.parseStrictInt a of
                            MeshIoUtil.IntOk k => k
                          | _ => 1)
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

  (* Compact PolyMesh builder for a single object's face subset, remapping only
     referenced positions/texcoords/normals to avoid O(numObjects * totalVertices). *)
  fun buildCompactPolyFromFaces (parsed : parsed_obj,
                                 faceIndices : int vector,
                                 matIdOf : string option -> int,
                                 hasMats : bool,
                                 nameOpt : string option) : PolyMesh.t =
    let
      val nFaces = Vector.length faceIndices
    in
      if nFaces = 0 then PolyMesh.empty
      else
        let
          val facesArr = #faces parsed
          val posSrc = #positions parsed
          val colSrc = #colors parsed
          val vtSrc = #texcoords parsed
          val vnSrc = #normals parsed
          val hasCols = #hasColors parsed

          val posMap : int IntTable.table = IntTable.new 32
          val vtMap : int IntTable.table = IntTable.new 32
          val vnMap : int IntTable.table = IntTable.new 32
          val posOut = DynArray.new (64, 0.0)
          val colOut = DynArray.new (if hasCols then 64 else 1, 1.0)
          val vtOut = DynArray.new (32, 0.0)
          val vnOut = DynArray.new (32, 0.0)

          val hasObjVt = ref false
          val hasObjVn = ref false
          val needFallbackVt = ref false
          val needFallbackVn = ref false
          val totalCorners = ref 0
          val () =
            Vector.app (fn fi =>
              let val Face {corners, ...} = DynArray.sub (facesArr, fi)
              in
                totalCorners := !totalCorners + List.length corners;
                List.app (fn (_, vtOpt, vnOpt) =>
                  (if Option.isSome vtOpt then hasObjVt := true else ();
                   if Option.isSome vnOpt then hasObjVn := true else ()))
                  corners
              end) faceIndices
          val () =
            if !hasObjVt orelse !hasObjVn then
              Vector.app (fn fi =>
                let val Face {corners, ...} = DynArray.sub (facesArr, fi)
                in
                  List.app (fn (_, vtOpt, vnOpt) =>
                    (if !hasObjVt andalso not (Option.isSome vtOpt) then needFallbackVt := true else ();
                     if !hasObjVn andalso not (Option.isSome vnOpt) then needFallbackVn := true else ()))
                    corners
                end) faceIndices
            else ()

          fun mapPos origV =
            case IntTable.find (posMap, origV) of
              SOME nv => nv
            | NONE =>
                let val nv = DynArray.length posOut div 3
                in
                  IntTable.insert (posMap, origV, nv);
                  DynArray.push (posOut, DynArray.sub (posSrc, 3 * origV));
                  DynArray.push (posOut, DynArray.sub (posSrc, 3 * origV + 1));
                  DynArray.push (posOut, DynArray.sub (posSrc, 3 * origV + 2));
                  if hasCols then
                    (DynArray.push (colOut, DynArray.sub (colSrc, 4 * origV));
                     DynArray.push (colOut, DynArray.sub (colSrc, 4 * origV + 1));
                     DynArray.push (colOut, DynArray.sub (colSrc, 4 * origV + 2));
                     DynArray.push (colOut, DynArray.sub (colSrc, 4 * origV + 3)))
                  else ();
                  nv
                end

          fun mapVt origT =
            case IntTable.find (vtMap, origT) of
              SOME nt => nt
            | NONE =>
                let val nt = DynArray.length vtOut div 2
                in
                  IntTable.insert (vtMap, origT, nt);
                  DynArray.push (vtOut, DynArray.sub (vtSrc, 2 * origT));
                  DynArray.push (vtOut, DynArray.sub (vtSrc, 2 * origT + 1));
                  nt
                end

          fun mapVn origN =
            case IntTable.find (vnMap, origN) of
              SOME nn => nn
            | NONE =>
                let val nn = DynArray.length vnOut div 3
                in
                  IntTable.insert (vnMap, origN, nn);
                  DynArray.push (vnOut, DynArray.sub (vnSrc, 3 * origN));
                  DynArray.push (vnOut, DynArray.sub (vnSrc, 3 * origN + 1));
                  DynArray.push (vnOut, DynArray.sub (vnSrc, 3 * origN + 2));
                  nn
                end

          val cc = !totalCorners
          val offsArr = Array.array (nFaces + 1, 0)
          val fpArr = Array.array (cc, 0)
          val ftOptArr = if !hasObjVt then SOME (Array.array (cc, ~1)) else NONE
          val fnOptArr = if !hasObjVn then SOME (Array.array (cc, ~1)) else NONE
          val fcOptArr = if hasCols then SOME (Array.array (cc, 0)) else NONE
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
                  let
                    val c = !cursor
                    val nv = mapPos vi
                  in
                    Array.update (fpArr, c, nv);
                    (case (ftOptArr, vtOpt) of
                       (SOME a, SOME vt) => Array.update (a, c, mapVt vt)
                     | _ => ());
                    (case (fnOptArr, vnOpt) of
                       (SOME a, SOME vn) => Array.update (a, c, mapVn vn)
                     | _ => ());
                    (case fcOptArr of
                       NONE => ()
                     | SOME a => Array.update (a, c, nv));
                    cursor := c + 1
                  end) corners;
                Array.update (offsArr, fiOut + 1, !cursor)
              end) faceIndices

          val () =
            case ftOptArr of
              NONE => ()
            | SOME a =>
                if !needFallbackVt then
                  let
                    val fb = DynArray.length vtOut div 2
                    val () = (DynArray.push (vtOut, 0.0); DynArray.push (vtOut, 0.0))
                    fun patch i =
                      if i >= cc then ()
                      else (if Array.sub (a, i) < 0 then Array.update (a, i, fb) else (); patch (i + 1))
                  in
                    patch 0
                  end
                else ()
          val () =
            case fnOptArr of
              NONE => ()
            | SOME a =>
                if !needFallbackVn then
                  let
                    val fb = DynArray.length vnOut div 3
                    val () = (DynArray.push (vnOut, 0.0); DynArray.push (vnOut, 0.0); DynArray.push (vnOut, 0.0))
                    fun patch i =
                      if i >= cc then ()
                      else (if Array.sub (a, i) < 0 then Array.update (a, i, fb) else (); patch (i + 1))
                  in
                    patch 0
                  end
                else ()

          fun dynToRv da = RealVector.tabulate (DynArray.length da, fn i => DynArray.sub (da, i))
        in
          PolyMesh.fromRaw {
            name = nameOpt,
            positions = dynToRv posOut,
            normals = if !hasObjVn then SOME (dynToRv vnOut) else NONE,
            texcoords = if !hasObjVt then SOME (dynToRv vtOut) else NONE,
            colors = if hasCols then SOME (dynToRv colOut) else NONE,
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

  fun decodeImageBytes (maxTexBytes : IntInf.int, path : string, bytes : Word8Vector.vector) : Image.t option =
    let
      val n = Word8Vector.length bytes
      val () =
        if IntInf.<= (maxTexBytes, IntInf.fromInt 0) orelse IntInf.> (IntInf.fromInt n, maxTexBytes) then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_TEXTURE_BYTES",
            "texture '" ^ path ^ "' size exceeds maxTextureBytes")
        else ()
      val maxPixels =
        let val mp = IntInf.toInt (IntInf.div (maxTexBytes, IntInf.fromInt 4))
                     handle Overflow => 67108864
        in Int.min (67108864, Int.max (1, mp)) end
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
      val maxMtls = #maxBuffers (MeshIoLimits.core lim)
      val seenMtlLib : unit StringTable.table = StringTable.new 8
      val mtlLibCount = ref 0
      val loadedMtlsRev = ref ([] : mtl_material list)
      val loadedMtlCount = ref 0
      val () =
        List.app (fn libPath =>
          if StringTable.member (seenMtlLib, libPath) then ()
          else
            let
              val () = mtlLibCount := !mtlLibCount + 1
              val () =
                if !mtlLibCount > maxMtls then
                  MeshError.fail (MeshError.LimitExceeded, "LIMIT_MTLLIB_COUNT",
                    "OBJ mtllib count exceeds maxBuffers")
                else ()
            in
              StringTable.insert (seenMtlLib, libPath, ());
              case #resolver opts libPath of
                NONE => ()
              | SOME bytes =>
                  let
                    val () = MeshIoLimits.checkBufferBytes (lim, IntInf.fromInt (Word8Vector.length bytes))
                    val mats = decodeMtl lim (Byte.bytesToString bytes)
                    val nextMtlCnt = !loadedMtlCount + List.length mats
                    val () =
                      if nextMtlCnt > maxMtls then
                        MeshError.fail (MeshError.LimitExceeded, "LIMIT_MTL_COUNT",
                          "cumulative MTL material count exceeds limit")
                      else loadedMtlCount := nextMtlCnt
                  in
                    loadedMtlsRev := List.revAppend (mats, !loadedMtlsRev)
                  end
            end)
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
                       let
                         val idx = DynArray.length matsDyn
                         val () =
                           if idx >= maxMtls then
                             MeshError.fail (MeshError.LimitExceeded, "LIMIT_MTL_COUNT",
                               "OBJ material count exceeds limit")
                           else ()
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
      val totalTexBytesRef = ref (IntInf.fromInt 0)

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
                          | SOME bytes =>
                              let
                                val remBudget = IntInf.- (#maxTextureBytes lim, !totalTexBytesRef)
                                val imOpt = decodeImageBytes (remBudget, path, bytes)
                                val () =
                                  case imOpt of
                                    NONE => ()
                                  | SOME im =>
                                      let
                                        val sz = IntInf.* (IntInf.fromInt (Image.width im),
                                                   IntInf.* (IntInf.fromInt (Image.height im), IntInf.fromInt 4))
                                        val nextTotal = IntInf.+ (!totalTexBytesRef, sz)
                                      in
                                        if IntInf.> (nextTotal, #maxTextureBytes lim) then
                                          MeshError.fail (MeshError.LimitExceeded, "LIMIT_TEXTURE_BYTES",
                                            "cumulative decoded OBJ texture bytes exceed maxTextureBytes")
                                        else totalTexBytesRef := nextTotal
                                      end
                              in
                                imOpt
                              end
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
      val maxSceneNodes = #maxSceneNodes (MeshIoLimits.core lim)
      val objOrderRev = ref ([] : string list)
      val objCountRef = ref 0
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
                      let
                        val nextObjCnt = !objCountRef + 1
                        val () =
                          if nextObjCnt > maxSceneNodes then
                            MeshError.fail (MeshError.LimitExceeded, "LIMIT_SCENE_NODES",
                              "OBJ object count exceeds maxSceneNodes (" ^ Int.toString maxSceneNodes ^ ")")
                          else objCountRef := nextObjCnt
                        val d = DynArray.new (32, 0)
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
      val objNamesVec = Vector.fromList (List.rev (!objOrderRev))
      val nObjs = Vector.length objNamesVec

      val (meshesVec, nodesVec, rootsVec) =
        if nObjs = 0 then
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
            val meshes = Vector.tabulate (nObjs, fn i =>
              let
                val nm = Vector.sub (objNamesVec, i)
                val da = StringTable.lookup (objBuckets, nm)
                val pm = buildCompactPolyFromFaces (parsed, DynArray.toVector da, matIdOf, hasMats, SOME nm)
              in
                PolyMesh.toMesh (#triangulateMode opts) pm
              end)
            val nodes = Vector.tabulate (nObjs, fn i => {
              name = SOME (Vector.sub (objNamesVec, i)),
              transform = MeshScene.identityTransform,
              children = Vector.fromList [],
              meshIndex = SOME i,
              skinIndex = NONE,
              cameraIndex = NONE,
              lightIndex = NONE,
              morphWeights = NONE,
              instanceTransforms = NONE
            })
            val roots = Vector.tabulate (nObjs, fn i => i)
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
      val () = MeshScene.validate (MeshIoLimits.core lim) scene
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
      val hasCols =
        #writeVertexColors opts
        andalso (case #colors raw of
                   SOME cs => RealVector.length cs >= 4 * vc
                 | NONE => false)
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
                             "s " ^ (if sg = 0 then "off" else MeshIoUtil.fmtInt sg) ^ "\n"))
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
         CharBuf.pushString (buf, "illum " ^ MeshIoUtil.fmtInt (#illumModel m) ^ "\n");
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
      val () = MeshIoLimits.validate lim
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
        resolver = MeshIoUtil.sandboxDirResolverBounded {
          prefix = "OBJ",
          percentDecode = false,
          rejectUriScheme = false,
          maxBytes = SOME (IntInf.max (#maxBufferBytes lim, #maxTextureBytes lim))
        } baseDir,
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
