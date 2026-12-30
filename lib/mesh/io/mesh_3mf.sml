(* 3MF (3D Manufacturing Format Core 1.3 + Materials & Properties + Production
   extensions) reader and writer over `lib/zip` and `lib/xml` with strict
   ZIP-bomb, entry-count, and XML entity expansion defenses. *)

(* Implements: MESH_3MF *)
structure Mesh3mf :> MESH_3MF =
struct
  datatype unit_3mf =
      Micron
    | Millimeter
    | Centimeter
    | Inch
    | Foot
    | Meter

  type read_options = {
    limits : MeshIoLimits.limits,
    scaleToMeters : bool,
    loadTextures : bool
  }

  type write_options = {
    unit : unit_3mf,
    title : string option,
    designer : string option,
    compressLevel : int
  }

  type model_3mf = {
    unit : unit_3mf,
    metadata : (string * string) list,
    scene : MeshScene.scene,
    images : Image.t option vector
  }

  val defaultReadOptions : read_options = {
    limits = MeshIoLimits.default,
    scaleToMeters = false,
    loadTextures = true
  }

  val defaultWriteOptions : write_options = {
    unit = Millimeter,
    title = NONE,
    designer = NONE,
    compressLevel = 6
  }

  fun unitToMeters Micron = 1.0e~6
    | unitToMeters Millimeter = 1.0e~3
    | unitToMeters Centimeter = 1.0e~2
    | unitToMeters Inch = 0.0254
    | unitToMeters Foot = 0.3048
    | unitToMeters Meter = 1.0

  fun asciiLower (s : string) : string = String.map Char.toLower s

  fun asciiTrim (s : string) : string =
    let
      val n = String.size s
      fun left i =
        if i >= n then n
        else if Char.isSpace (String.sub (s, i)) then left (i + 1)
        else i
      fun right j =
        if j <= 0 then 0
        else if Char.isSpace (String.sub (s, j - 1)) then right (j - 1)
        else j
      val i = left 0
      val j = right n
    in
      if i >= j then "" else String.substring (s, i, j - i)
    end

  fun unitToString Micron = "micron"
    | unitToString Millimeter = "millimeter"
    | unitToString Centimeter = "centimeter"
    | unitToString Inch = "inch"
    | unitToString Foot = "foot"
    | unitToString Meter = "meter"

  fun parseUnitString (s : string) : unit_3mf =
    case asciiLower (asciiTrim s) of
      "micron" => Micron
    | "millimeter" => Millimeter
    | "centimeter" => Centimeter
    | "inch" => Inch
    | "foot" => Foot
    | "meter" => Meter
    | _ =>
        MeshError.fail (MeshError.Format, "THREEMF_UNKNOWN_UNIT",
          "unsupported 3MF model unit '" ^ s ^ "'")

  (* ---- ZIP / OPC helpers ---- *)

  fun mapZipError (Zip.ZipError {kind, entry, message, ...}) : 'a =
    let
      val whereStr = case entry of NONE => "" | SOME e => " (" ^ e ^ ")"
      val msg = message ^ whereStr
    in
      case kind of
        Zip.OutputLimitExceeded =>
          MeshError.fail (MeshError.LimitExceeded, "THREEMF_ZIP_OUTPUT_LIMIT", msg)
      | Zip.RatioLimitExceeded =>
          MeshError.fail (MeshError.LimitExceeded, "THREEMF_ZIP_RATIO_LIMIT", msg)
      | Zip.EntryLimitExceeded =>
          MeshError.fail (MeshError.LimitExceeded, "THREEMF_ZIP_ENTRY_LIMIT", msg)
      | Zip.CodecLimitExceeded =>
          MeshError.fail (MeshError.LimitExceeded, "THREEMF_ZIP_CODEC_LIMIT", msg)
      | Zip.UnsafePath _ =>
          MeshError.fail (MeshError.ExternalRef, "THREEMF_UNSAFE_PATH", msg)
      | Zip.UnsupportedMethod _ =>
          MeshError.fail (MeshError.Unsupported, "THREEMF_ZIP_METHOD", msg)
      | Zip.UnsupportedEncryption =>
          MeshError.fail (MeshError.Unsupported, "THREEMF_ZIP_ENCRYPTED", msg)
      | Zip.MultiDiskUnsupported =>
          MeshError.fail (MeshError.Unsupported, "THREEMF_ZIP_MULTIDISK", msg)
      | Zip.PasswordRequired =>
          MeshError.fail (MeshError.Unsupported, "THREEMF_ZIP_PASSWORD", msg)
      | Zip.WrongPassword =>
          MeshError.fail (MeshError.Unsupported, "THREEMF_ZIP_PASSWORD", msg)
      | Zip.AuthenticationFailed =>
          MeshError.fail (MeshError.Unsupported, "THREEMF_ZIP_AUTH", msg)
      | Zip.ChecksumMismatch =>
          MeshError.fail (MeshError.Compression, "THREEMF_ZIP_CRC", msg)
      | Zip.SizeMismatch =>
          MeshError.fail (MeshError.Compression, "THREEMF_ZIP_SIZE", msg)
      | Zip.IoError =>
          MeshError.fail (MeshError.IoError, "THREEMF_ZIP_IO", msg)
      | _ =>
          MeshError.fail (MeshError.Format, "THREEMF_ZIP_CORRUPT", msg)
    end
    | mapZipError ex = raise ex

  fun makeZipReadOptions (lim : MeshIoLimits.limits) : Zip.read_options =
    let
      val base = Zip.defaultLimits
      val zlim : Zip.limits = {
        maxEntries = SOME (#maxZipEntries lim),
        maxEntryUncompressed = SOME (#maxDecompressedBytes lim),
        maxTotalUncompressed = SOME (#maxDecompressedBytes lim),
        maxCompressionRatio = #maxCompressionRatio base,
        ratioMinBytes = #ratioMinBytes base,
        maxLzmaDictBytes = #maxLzmaDictBytes base,
        maxZstdWindowBytes = #maxZstdWindowBytes base,
        maxExtraBytes = #maxExtraBytes base,
        maxCommentBytes = #maxCommentBytes base,
        allowOverlappingEntries = #allowOverlappingEntries base,
        allowDuplicateNames = #allowDuplicateNames base,
        allowPrefixBytes = #allowPrefixBytes base,
        allowTrailingBytes = #allowTrailingBytes base,
        checkLocalCentralConsistency = #checkLocalCentralConsistency base,
        iso21320Only = #iso21320Only base
      }
    in
      {
        limits = zlim,
        legacyEncoding = #legacyEncoding Zip.defaultReadOptions,
        utf8Mode = #utf8Mode Zip.defaultReadOptions,
        codecs = #codecs Zip.defaultReadOptions
      }
    end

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

  fun normalizeOpcPath (baseDir : string, rawPath : string) : string =
    let
      val trimmed = asciiTrim rawPath
      val () =
        if hasNullByte trimmed then
          MeshError.fail (MeshError.ExternalRef, "THREEMF_NULL_PATH",
            "OPC path contains NUL byte")
        else ()
      val fromRoot =
        String.size trimmed > 0
        andalso (String.sub (trimmed, 0) = #"/" orelse String.sub (trimmed, 0) = #"\\")
      val combined =
        if fromRoot orelse baseDir = "" then trimmed
        else baseDir ^ "/" ^ trimmed
      val segs = String.fields (fn c => c = #"/" orelse c = #"\\") combined
      fun norm ([], revAcc) = List.rev revAcc
        | norm (s :: rest, revAcc) =
            if s = "" orelse s = "." then norm (rest, revAcc)
            else if s = ".." then
              case revAcc of
                [] =>
                  MeshError.fail (MeshError.ExternalRef, "THREEMF_PATH_TRAVERSAL",
                    "OPC path '" ^ rawPath ^ "' traverses above package root")
              | _ :: tl => norm (rest, tl)
            else norm (rest, s :: revAcc)
    in
      String.concatWith "/" (norm (segs, []))
    end

  fun opcDirOf (path : string) : string =
    let
      val segs = String.fields (fn c => c = #"/") path
      fun dropLast [] = []
        | dropLast [_] = []
        | dropLast (x :: xs) = x :: dropLast xs
    in
      String.concatWith "/" (dropLast segs)
    end

  fun findZipEntry (arch : Zip.archive, normPath : string) : Zip.entry option =
    let
      val clean = normalizeOpcPath ("", normPath)
      val all = Zip.entries arch
      fun stripSlash s =
        if String.size s > 0 andalso String.sub (s, 0) = #"/" then
          String.substring (s, 1, String.size s - 1)
        else s
      fun eqExact (e : Zip.entry) =
        stripSlash (String.map (fn #"\\" => #"/" | c => c) (#name e)) = clean
      val lowerClean = asciiLower clean
      fun eqLower (e : Zip.entry) =
        asciiLower (stripSlash (String.map (fn #"\\" => #"/" | c => c) (#name e))) = lowerClean
    in
      case List.find eqExact all of
        SOME e => SOME e
      | NONE => List.find eqLower all
    end

  fun readEntryBounded (lim : MeshIoLimits.limits, totalInflatedRef : IntInf.int ref,
                        capBytes : IntInf.int, arch : Zip.archive, entry : Zip.entry) : Word8Vector.vector =
    let
      val uncomp = #uncompressedSize entry
      val () =
        if uncomp < 0 orelse uncomp > capBytes then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_DECOMPRESSED_BYTES",
            "3MF entry '" ^ #name entry ^ "' uncompressed size (" ^ IntInf.toString uncomp
            ^ ") exceeds limit (" ^ IntInf.toString capBytes ^ ")")
        else ()
      val () =
        if IntInf.+ (!totalInflatedRef, uncomp) > #maxDecompressedBytes lim then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_DECOMPRESSED_BYTES",
            "cumulative 3MF inflated bytes exceed maxDecompressedBytes")
        else ()
      val bytes =
        Zip.readEntry (arch, entry)
        handle ex as Zip.ZipError _ => mapZipError ex
      val actualLen = IntInf.fromInt (Word8Vector.length bytes)
      val () =
        if actualLen > capBytes then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_DECOMPRESSED_BYTES",
            "3MF entry '" ^ #name entry ^ "' actual inflated size exceeds limit")
        else ()
      val newTotal = IntInf.+ (!totalInflatedRef, actualLen)
      val () =
        if newTotal > #maxDecompressedBytes lim then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_DECOMPRESSED_BYTES",
            "cumulative 3MF inflated bytes exceed maxDecompressedBytes")
        else ()
      val () = totalInflatedRef := newTotal
    in
      bytes
    end

  (* ---- XML parsing & attribute helpers ---- *)

  fun checkXmlDepth (lim : MeshIoLimits.limits, label : string, root : Xml.element) : unit =
    let
      val maxSceneDepth = #maxSceneDepth (MeshIoLimits.core lim)
      val maxDepth = Int.max (10, maxSceneDepth)
      fun loop [] = ()
        | loop ((depth, elem : Xml.element) :: rest) =
            if depth > maxDepth then
              MeshError.fail (MeshError.LimitExceeded, "LIMIT_SCENE_DEPTH",
                "3MF XML element nesting depth (" ^ Int.toString depth
                ^ ") exceeds maxSceneDepth (" ^ Int.toString maxSceneDepth ^ ")")
            else
              let
                fun pushChildren ([], acc) = acc
                  | pushChildren (node :: ns, acc) =
                      case node of
                        Xml.Element child => pushChildren (ns, (depth + 1, child) :: acc)
                      | Xml.UnexpandedEntity ent =>
                          MeshError.fail (MeshError.ExternalRef, "THREEMF_UNEXPANDED_ENTITY",
                            label ^ ": unexpanded XML entity '" ^ ent ^ "'")
                      | _ => pushChildren (ns, acc)
              in
                loop (pushChildren (#children elem, rest))
              end
    in
      loop [(1, root)]
    end

  fun parseXmlBytesBounded (lim : MeshIoLimits.limits, label : string, bytes : Word8Vector.vector) : Xml.document =
    let
      val () = MeshIoLimits.checkDecompressedBytes (lim, IntInf.fromInt (Word8Vector.length bytes))
      val maxDepth = Int.max (10, #maxSceneDepth (MeshIoLimits.core lim))
      val maxExpInf = IntInf.min (#maxDecompressedBytes lim, IntInf.fromInt 16777216)
      val maxExp = IntInf.toInt (IntInf.min (MeshIoUtil.maxIntInf, maxExpInf))
      val baseXmlLim = XmlConfig.defaultLimits
      val xmlLim : XmlConfig.limits = {
        maxInputBytes = SOME (Word8Vector.length bytes),
        maxElementDepth = SOME maxDepth,
        maxEntityDepth = #maxEntityDepth baseXmlLim,
        maxEntityExpansions = #maxEntityExpansions baseXmlLim,
        maxExpandedBytes = SOME maxExp,
        maxAttributes = #maxAttributes baseXmlLim,
        maxTokenBytes = #maxTokenBytes baseXmlLim,
        maxDtdStates = #maxDtdStates baseXmlLim
      }
      val xmlCfg = XmlConfig.withLimits xmlLim XmlConfig.default
      val doc =
        Xml.parseBytes xmlCfg bytes
        handle XmlPos.XmlError {category, code, message, ...} =>
          (case category of
             XmlPos.Limit =>
               MeshError.fail (MeshError.LimitExceeded, "THREEMF_XML_LIMIT",
                 label ^ ": " ^ message)
           | XmlPos.ExternalEntity =>
               MeshError.fail (MeshError.ExternalRef, "THREEMF_XML_XXE",
                 label ^ ": " ^ message)
           | XmlPos.Encoding =>
               MeshError.fail (MeshError.Format, "THREEMF_XML_ENCODING",
                 label ^ ": " ^ message)
           | _ =>
               MeshError.fail (MeshError.Syntax, "THREEMF_XML_" ^ code,
                 label ^ ": " ^ message))
      val () =
        case #doctype doc of
          NONE => ()
        | SOME _ =>
            MeshError.fail (MeshError.ExternalRef, "THREEMF_XML_DOCTYPE",
              label ^ ": DOCTYPE declarations are forbidden in 3MF")
      val () = checkXmlDepth (lim, label, #root doc)
    in
      doc
    end

  fun attrLocal (elem : Xml.element, lname : string) : string option =
    case Xml.attrVal (elem, lname) of
      SOME v => SOME v
    | NONE =>
        (case List.find (fn (a : Xml.attribute) => #localName (#name a) = lname) (#attributes elem) of
           SOME a => SOME (#value a)
         | NONE => NONE)

  fun attrPrefixedOrUri (elem : Xml.element, uriSubstr : string, prefixHint : string, lname : string) : string option =
    let
      fun matchesUri (a : Xml.attribute) =
        #localName (#name a) = lname
        andalso (case #uri (#name a) of
                   SOME u => String.isSubstring uriSubstr u
                 | NONE => #prefix (#name a) = SOME prefixHint)
    in
      case List.find matchesUri (#attributes elem) of
        SOME a => SOME (#value a)
      | NONE => NONE
    end

  fun elemLocalName (elem : Xml.element) : string =
    asciiLower (#localName (#name elem))

  fun childElemsNamed (elem : Xml.element, lname : string) : Xml.element list =
    List.filter (fn c => elemLocalName c = lname) (Xml.childElements elem)

  fun findChildNamed (elem : Xml.element, lname : string) : Xml.element option =
    List.find (fn c => elemLocalName c = lname) (Xml.childElements elem)

  (* ---- Numeric and color parsing ---- *)

  fun parseReal (what : string, s : string) : real =
    case MeshIoUtil.parseStrictReal (asciiTrim s) of
      MeshIoUtil.RealOk r => r
    | MeshIoUtil.RealNonFinite =>
        MeshError.fail (MeshError.Degenerate, "THREEMF_NONFINITE",
          what ^ " is non-finite: '" ^ s ^ "'")
    | MeshIoUtil.RealInvalid =>
        MeshError.fail (MeshError.Syntax, "THREEMF_BAD_REAL",
          "invalid real in " ^ what ^ ": '" ^ s ^ "'")

  fun parseInt (what : string, s : string) : int =
    case MeshIoUtil.parseStrictInt (asciiTrim s) of
      MeshIoUtil.IntOk k => k
    | MeshIoUtil.IntOverflow =>
        MeshError.fail (MeshError.LimitExceeded, "THREEMF_INT_OVERFLOW",
          "integer overflow in " ^ what ^ ": '" ^ s ^ "'")
    | MeshIoUtil.IntInvalid =>
        MeshError.fail (MeshError.Syntax, "THREEMF_BAD_INT",
          "invalid integer in " ^ what ^ ": '" ^ s ^ "'")

  fun hexDigit (c : char) : int option =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (10 + Char.ord c - Char.ord #"a")
    else if c >= #"A" andalso c <= #"F" then SOME (10 + Char.ord c - Char.ord #"A")
    else NONE

  fun parseHexByte (s : string, i : int) : int option =
    case (hexDigit (String.sub (s, i)), hexDigit (String.sub (s, i + 1))) of
      (SOME hi, SOME lo) => SOME (hi * 16 + lo)
    | _ => NONE

  fun parseHexColor (s : string) : MeshScene.rgba =
    let
      val t = asciiTrim s
      val n = String.size t
    in
      if n <> 7 andalso n <> 9 then
        MeshError.fail (MeshError.Syntax, "THREEMF_BAD_COLOR",
          "expected #RRGGBB or #RRGGBBAA color, got '" ^ s ^ "'")
      else if String.sub (t, 0) <> #"#" then
        MeshError.fail (MeshError.Syntax, "THREEMF_BAD_COLOR",
          "expected leading '#' in color '" ^ s ^ "'")
      else
        case (parseHexByte (t, 1), parseHexByte (t, 3), parseHexByte (t, 5),
              if n = 9 then parseHexByte (t, 7) else SOME 255) of
          (SOME r, SOME g, SOME b, SOME a) =>
            (Real.fromInt r / 255.0,
             Real.fromInt g / 255.0,
             Real.fromInt b / 255.0,
             Real.fromInt a / 255.0)
        | _ =>
            MeshError.fail (MeshError.Syntax, "THREEMF_BAD_COLOR",
              "invalid hex digits in color '" ^ s ^ "'")
    end

  (* Convert 3MF row-vector 4x3 affine matrix:
       m00 m01 m02  m10 m11 m12  m20 m21 m22  m30 m31 m32
     into column-major Geom3d.mat4 (transpose of the 3MF row-vector matrix). *)
  fun parseTransform (scaleFactor : real, s : string) : Geom3d.mat4 =
    let
      val toks = String.tokens Char.isSpace s
    in
      if List.length toks <> 12 then
        MeshError.fail (MeshError.Syntax, "THREEMF_BAD_TRANSFORM",
          "3MF transform must contain 12 numbers, found " ^ Int.toString (List.length toks))
      else
        let
          val v = Vector.fromList (List.map (fn tok => parseReal ("transform", tok)) toks)
          fun g i = Vector.sub (v, i)
          val tx = g 9 * scaleFactor
          val ty = g 10 * scaleFactor
          val tz = g 11 * scaleFactor
          val () =
            if Real.isFinite tx andalso Real.isFinite ty andalso Real.isFinite tz then ()
            else MeshError.fail (MeshError.Degenerate, "THREEMF_NONFINITE",
                   "scaled 3MF transform translation is non-finite")
        in
          Geom3d.fromCols4 (Vector.fromList [
            g 0, g 1, g 2, 0.0,
            g 3, g 4, g 5, 0.0,
            g 6, g 7, g 8, 0.0,
            tx, ty, tz, 1.0
          ])
        end
    end

  (* ---- Texture decoding ---- *)

  fun decodeTextureBytes (maxTexBytes : IntInf.int, path : string, bytes : Word8Vector.vector) : Image.t option =
    let
      val n = Word8Vector.length bytes
      val () =
        if IntInf.<= (maxTexBytes, IntInf.fromInt 0) orelse IntInf.> (IntInf.fromInt n, maxTexBytes) then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_TEXTURE_BYTES",
            "3MF texture '" ^ path ^ "' exceeds maxTextureBytes")
        else ()
      val maxPixels =
        let
          val mp = IntInf.toInt (IntInf.div (maxTexBytes, IntInf.fromInt 4))
                   handle Overflow => 67108864
        in
          Int.min (67108864, Int.max (1, mp))
        end
      val isPng =
        n >= 8
        andalso Word8Vector.sub (bytes, 0) = 0wx89
        andalso Word8Vector.sub (bytes, 1) = 0wx50
        andalso Word8Vector.sub (bytes, 2) = 0wx4E
        andalso Word8Vector.sub (bytes, 3) = 0wx47
      val isJpeg =
        n >= 2
        andalso Word8Vector.sub (bytes, 0) = 0wxFF
        andalso Word8Vector.sub (bytes, 1) = 0wxD8
    in
      if isPng then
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
              MeshError.fail (MeshError.Format, "THREEMF_PNG_DECODE", message)
        in
          SOME img
        end
      else if isJpeg then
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
              MeshError.fail (MeshError.Format, "THREEMF_JPEG_DECODE", message)
        in
          SOME img
        end
      else NONE
    end

  fun parseTileStyle (opt : string option) : MeshScene.wrap_mode =
    case Option.map (asciiLower o asciiTrim) opt of
      NONE => MeshScene.WrapRepeat
    | SOME "wrap" => MeshScene.WrapRepeat
    | SOME "mirror" => MeshScene.WrapMirroredRepeat
    | SOME "clamp" => MeshScene.WrapClampToEdge
    | SOME "none" => MeshScene.WrapClampToEdge
    | SOME _ => MeshScene.WrapRepeat

  fun parseTexFilter (opt : string option) : MeshScene.filter_mode option =
    case Option.map (asciiLower o asciiTrim) opt of
      NONE => SOME MeshScene.FilterLinear
    | SOME "auto" => SOME MeshScene.FilterLinear
    | SOME "linear" => SOME MeshScene.FilterLinear
    | SOME "nearest" => SOME MeshScene.FilterNearest
    | SOME _ => SOME MeshScene.FilterLinear

  (* ---- OPC discovery ---- *)

  fun discoverRootModelPath (lim : MeshIoLimits.limits, totalInflatedRef : IntInf.int ref,
                             arch : Zip.archive) : string =
    let
      val relType3dModel = "http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"
      fun checkRels () : string option =
        case findZipEntry (arch, "_rels/.rels") of
          NONE => NONE
        | SOME entry =>
            let
              val bytes = readEntryBounded (lim, totalInflatedRef, #maxDecompressedBytes lim, arch, entry)
              val doc = parseXmlBytesBounded (lim, "_rels/.rels", bytes)
              val rels = childElemsNamed (#root doc, "relationship")
              fun isModelRel (r : Xml.element) =
                case attrLocal (r, "Type") of
                  NONE => false
                | SOME t =>
                    let val tl = asciiLower (asciiTrim t)
                    in tl = relType3dModel orelse String.isSuffix "/3dmodel" tl end
            in
              case List.find isModelRel rels of
                SOME r => Option.map (fn t => normalizeOpcPath ("", t)) (attrLocal (r, "Target"))
              | NONE => NONE
            end
      fun checkContentTypes () : string option =
        case findZipEntry (arch, "[Content_Types].xml") of
          NONE => NONE
        | SOME entry =>
            let
              val bytes = readEntryBounded (lim, totalInflatedRef, #maxDecompressedBytes lim, arch, entry)
              val doc = parseXmlBytesBounded (lim, "[Content_Types].xml", bytes)
              val overrides = childElemsNamed (#root doc, "override")
              fun isModelCt (ov : Xml.element) =
                case attrLocal (ov, "ContentType") of
                  NONE => false
                | SOME ct =>
                    String.isSubstring "3dmanufacturing-3dmodel" (asciiLower ct)
            in
              case List.find isModelCt overrides of
                SOME ov => Option.map (fn p => normalizeOpcPath ("", p)) (attrLocal (ov, "PartName"))
              | NONE => NONE
            end
    in
      case checkRels () of
        SOME p => p
      | NONE =>
          (case checkContentTypes () of
             SOME p => p
           | NONE => "3D/3dmodel.model")
    end

  (* ---- Model part parsing ---- *)

  datatype prop_group =
      GrpBaseMaterials of int vector
    | GrpColorGroup of MeshScene.rgba vector
    | GrpTexture2dGroup of {matIndex : int, coords : (real * real) vector}

  type comp_ref = {
    objectId : int,
    transform : Geom3d.mat4 option,
    subPath : string option
  }

  datatype parsed_object =
      ObjMesh of int
    | ObjComponents of {name : string option, comps : comp_ref list}

  type parsed_model = {
    unit : unit_3mf,
    metadata : (string * string) list,
    objects : parsed_object IntTable.table,
    buildItems : comp_ref list
  }

  fun decode (opts : read_options) (bytes : Word8Vector.vector) : model_3mf =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val () = MeshIoLimits.checkBufferBytes (lim, IntInf.fromInt (Word8Vector.length bytes))
      val zipOpts = makeZipReadOptions lim
      val arch =
        Zip.openBytesWith zipOpts bytes
        handle ex as Zip.ZipError _ => mapZipError ex
      val totalInflatedRef = ref (IntInf.fromInt 0)

      fun runDecode () : model_3mf =
        let
          val rootModelPath = discoverRootModelPath (lim, totalInflatedRef, arch)

          (* Shared global scene tables *)
          val meshesDyn = DynArray.new (8, Mesh.empty)
          val materialsDyn = DynArray.new (8, MeshScene.defaultMaterial)
          val imagesDyn = DynArray.new (4, {name = NONE, uri = NONE, mimeType = NONE} : MeshScene.image_slot)
          val decodedImgsDyn = DynArray.new (4, NONE : Image.t option)
          val texturesDyn = DynArray.new (4, {name = NONE, imageIndex = 0, samplerIndex = NONE} : MeshScene.texture_slot)
          val samplersDyn = DynArray.new (4, MeshScene.defaultSampler)
          val imagePathMap : int StringTable.table = StringTable.new 8

          val totalVertsRef = ref 0
          val totalTrisRef = ref 0
          val totalDecodedTexBytesRef = ref (IntInf.fromInt 0)
          val rootUnitRef = ref (NONE : unit_3mf option)
          val modelCache : parsed_model StringTable.table = StringTable.new 4

          fun registerTexture (baseDir : string, rawTexPath : string,
                               wrapS : MeshScene.wrap_mode, wrapT : MeshScene.wrap_mode,
                               magFilter : MeshScene.filter_mode option,
                               mimeOpt : string option) : int =
            let
              val normPath = normalizeOpcPath (baseDir, rawTexPath)
              val imgIdx =
                case StringTable.find (imagePathMap, normPath) of
                  SOME idx => idx
                | NONE =>
                    let
                      val idx = DynArray.length imagesDyn
                      val imgOpt =
                        if not (#loadTextures opts) then NONE
                        else
                          case findZipEntry (arch, normPath) of
                            NONE =>
                              MeshError.fail (MeshError.ExternalRef, "THREEMF_MISSING_TEXTURE",
                                "missing 3MF texture entry '" ^ normPath ^ "'")
                          | SOME entry =>
                              let
                                val remBudget = IntInf.- (#maxTextureBytes lim, !totalDecodedTexBytesRef)
                                val texBytes =
                                  readEntryBounded (lim, totalInflatedRef, IntInf.max (IntInf.fromInt 0, remBudget), arch, entry)
                                val imOpt = decodeTextureBytes (remBudget, normPath, texBytes)
                                val () =
                                  case imOpt of
                                    NONE => ()
                                  | SOME im =>
                                      let
                                        val sz = IntInf.* (IntInf.fromInt (Image.width im),
                                                   IntInf.* (IntInf.fromInt (Image.height im), IntInf.fromInt 4))
                                        val nextTot = IntInf.+ (!totalDecodedTexBytesRef, sz)
                                      in
                                        if IntInf.> (nextTot, #maxTextureBytes lim) then
                                          MeshError.fail (MeshError.LimitExceeded, "LIMIT_TEXTURE_BYTES",
                                            "cumulative decoded 3MF texture bytes exceed maxTextureBytes")
                                        else totalDecodedTexBytesRef := nextTot
                                      end
                              in
                                imOpt
                              end
                      val () = StringTable.insert (imagePathMap, normPath, idx)
                      val () = DynArray.push (imagesDyn, {
                        name = SOME normPath,
                        uri = SOME ("/" ^ normPath),
                        mimeType = mimeOpt
                      })
                      val () = DynArray.push (decodedImgsDyn, imgOpt)
                    in
                      idx
                    end
              val samplerIdx = DynArray.length samplersDyn
              val () = DynArray.push (samplersDyn, {
                magFilter = magFilter,
                minFilter = magFilter,
                wrapS = wrapS,
                wrapT = wrapT
              })
              val texIdx = DynArray.length texturesDyn
              val () = DynArray.push (texturesDyn, {
                name = SOME normPath,
                imageIndex = imgIdx,
                samplerIndex = SOME samplerIdx
              })
              val matIdx = DynArray.length materialsDyn
              val texInfo : MeshScene.texture_info = {
                textureIndex = texIdx,
                texCoord = 0,
                scale = 1.0,
                transform = NONE
              }
              val mat : MeshScene.pbr_material = {
                name = SOME normPath,
                baseColorFactor = (1.0, 1.0, 1.0, 1.0),
                baseColorTexture = SOME texInfo,
                metallicFactor = 0.0,
                roughnessFactor = 1.0,
                metallicRoughnessTexture = NONE,
                normalTexture = NONE,
                occlusionTexture = NONE,
                emissiveFactor = (0.0, 0.0, 0.0),
                emissiveStrength = 1.0,
                emissiveTexture = NONE,
                alphaMode = MeshScene.AlphaOpaque,
                doubleSided = false,
                unlit = false,
                ior = 1.5,
                specularFactor = 1.0,
                specularColorFactor = (1.0, 1.0, 1.0),
                transmissionFactor = 0.0,
                clearcoatFactor = 0.0,
                clearcoatRoughnessFactor = 0.0,
                sheenColorFactor = (0.0, 0.0, 0.0),
                sheenRoughnessFactor = 0.0
              }
              val () = DynArray.push (materialsDyn, mat)
            in
              matIdx
            end

          fun loadModel (normModelPath : string) : parsed_model =
            case StringTable.find (modelCache, normModelPath) of
              SOME pm => pm
            | NONE =>
                let
                  val entry =
                    case findZipEntry (arch, normModelPath) of
                      SOME e => e
                    | NONE =>
                        MeshError.fail (MeshError.Format, "THREEMF_MISSING_MODEL",
                          "missing 3MF model part '" ^ normModelPath ^ "'")
                  val xmlBytes =
                    readEntryBounded (lim, totalInflatedRef, #maxDecompressedBytes lim, arch, entry)
                  val doc = parseXmlBytesBounded (lim, normModelPath, xmlBytes)
                  val root = #root doc
                  val () =
                    if elemLocalName root <> "model" then
                      MeshError.fail (MeshError.Format, "THREEMF_BAD_ROOT",
                        "expected <model> root element in '" ^ normModelPath ^ "'")
                    else ()
                  val modelUnit =
                    case attrLocal (root, "unit") of
                      NONE => Millimeter
                    | SOME u => parseUnitString u
                  val rootUnit =
                    case !rootUnitRef of
                      SOME ru => ru
                    | NONE => (rootUnitRef := SOME modelUnit; modelUnit)
                  val scaleFactor =
                    if #scaleToMeters opts then unitToMeters modelUnit
                    else if modelUnit = rootUnit then 1.0
                    else unitToMeters modelUnit / unitToMeters rootUnit
                  val baseDir = opcDirOf normModelPath

                  val metaPairs =
                    List.mapPartial (fn elem =>
                      if elemLocalName elem = "metadata" then
                        case attrLocal (elem, "name") of
                          SOME k => SOME (k, Xml.textContent elem)
                        | NONE => NONE
                      else NONE)
                      (Xml.childElements root)

                  val propTable : prop_group IntTable.table = IntTable.new 8
                  val tex2dMatTable : int IntTable.table = IntTable.new 8
                  val objTable : parsed_object IntTable.table = IntTable.new 16

                  fun parseBaseMaterials (bmElem : Xml.element) =
                    case attrLocal (bmElem, "id") of
                      NONE =>
                        MeshError.fail (MeshError.Format, "THREEMF_MISSING_ID",
                          "<basematerials> missing id attribute")
                    | SOME idS =>
                        let
                          val id = parseInt ("basematerials id", idS)
                          val baseChildren = childElemsNamed (bmElem, "base")
                          val matIndices = Vector.fromList (List.map (fn bElem =>
                            let
                              val bName = attrLocal (bElem, "name")
                              val (r, g, bl, a) =
                                case attrLocal (bElem, "displaycolor") of
                                  SOME cs => parseHexColor cs
                                | NONE => (1.0, 1.0, 1.0, 1.0)
                              val matIdx = DynArray.length materialsDyn
                              val alphaMode =
                                if a < 0.999 then MeshScene.AlphaBlend
                                else MeshScene.AlphaOpaque
                              val mat : MeshScene.pbr_material = {
                                name = bName,
                                baseColorFactor = (r, g, bl, a),
                                baseColorTexture = NONE,
                                metallicFactor = 0.0,
                                roughnessFactor = 1.0,
                                metallicRoughnessTexture = NONE,
                                normalTexture = NONE,
                                occlusionTexture = NONE,
                                emissiveFactor = (0.0, 0.0, 0.0),
                                emissiveStrength = 1.0,
                                emissiveTexture = NONE,
                                alphaMode = alphaMode,
                                doubleSided = false,
                                unlit = false,
                                ior = 1.5,
                                specularFactor = 1.0,
                                specularColorFactor = (1.0, 1.0, 1.0),
                                transmissionFactor = 0.0,
                                clearcoatFactor = 0.0,
                                clearcoatRoughnessFactor = 0.0,
                                sheenColorFactor = (0.0, 0.0, 0.0),
                                sheenRoughnessFactor = 0.0
                              }
                              val () = DynArray.push (materialsDyn, mat)
                            in
                              matIdx
                            end) baseChildren)
                        in
                          IntTable.insert (propTable, id, GrpBaseMaterials matIndices)
                        end

                  fun parseColorGroup (cgElem : Xml.element) =
                    case attrLocal (cgElem, "id") of
                      NONE =>
                        MeshError.fail (MeshError.Format, "THREEMF_MISSING_ID",
                          "<colorgroup> missing id attribute")
                    | SOME idS =>
                        let
                          val id = parseInt ("colorgroup id", idS)
                          val cols = Vector.fromList (List.map (fn cElem =>
                            case attrLocal (cElem, "color") of
                              SOME cs => parseHexColor cs
                            | NONE => (1.0, 1.0, 1.0, 1.0))
                            (childElemsNamed (cgElem, "color")))
                        in
                          IntTable.insert (propTable, id, GrpColorGroup cols)
                        end

                  fun parseTexture2d (tElem : Xml.element) =
                    case (attrLocal (tElem, "id"), attrLocal (tElem, "path")) of
                      (SOME idS, SOME p) =>
                        let
                          val id = parseInt ("texture2d id", idS)
                          val wrapS = parseTileStyle (attrLocal (tElem, "tilestyleu"))
                          val wrapT = parseTileStyle (attrLocal (tElem, "tilestylev"))
                          val magFilter = parseTexFilter (attrLocal (tElem, "filter"))
                          val mimeOpt = attrLocal (tElem, "contenttype")
                          val matIdx = registerTexture (baseDir, p, wrapS, wrapT, magFilter, mimeOpt)
                        in
                          IntTable.insert (tex2dMatTable, id, matIdx)
                        end
                    | _ =>
                        MeshError.fail (MeshError.Format, "THREEMF_BAD_TEXTURE2D",
                          "<texture2d> requires id and path attributes")

                  fun parseTexture2dGroup (tgElem : Xml.element) =
                    case (attrLocal (tgElem, "id"), attrLocal (tgElem, "texid")) of
                      (SOME idS, SOME texIdS) =>
                        let
                          val id = parseInt ("texture2dgroup id", idS)
                          val texId = parseInt ("texture2dgroup texid", texIdS)
                          val matIdx =
                            case IntTable.find (tex2dMatTable, texId) of
                              SOME mi => mi
                            | NONE =>
                                MeshError.fail (MeshError.InvalidIndex, "THREEMF_TEXID_OOB",
                                  "texture2dgroup references unknown texid " ^ Int.toString texId)
                          val coords = Vector.fromList (List.map (fn tcElem =>
                            let
                              val u = case attrLocal (tcElem, "u") of
                                        SOME s => parseReal ("tex2coord u", s)
                                      | NONE => 0.0
                              val v = case attrLocal (tcElem, "v") of
                                        SOME s => parseReal ("tex2coord v", s)
                                      | NONE => 0.0
                            in
                              (u, v)
                            end)
                            (childElemsNamed (tgElem, "tex2coord")))
                        in
                          IntTable.insert (propTable, id,
                            GrpTexture2dGroup {matIndex = matIdx, coords = coords})
                        end
                    | _ =>
                        MeshError.fail (MeshError.Format, "THREEMF_BAD_TEXGROUP",
                          "<texture2dgroup> requires id and texid attributes")

                  fun parseMeshElem (objName : string option, objPidOpt : int option,
                                     objPindexOpt : int option, meshElem : Xml.element) : int =
                    let
                      val vertsElem =
                        case findChildNamed (meshElem, "vertices") of
                          SOME ve => ve
                        | NONE =>
                            MeshError.fail (MeshError.Format, "THREEMF_MISSING_VERTICES",
                              "<mesh> missing <vertices>")
                      val trisElemOpt = findChildNamed (meshElem, "triangles")
                      val vertNodes = childElemsNamed (vertsElem, "vertex")
                      val triNodes =
                        case trisElemOpt of
                          NONE => []
                        | SOME te => childElemsNamed (te, "triangle")

                      (* Pre-allocation limit checks on raw vertex & triangle counts *)
                      val nV = List.length vertNodes
                      val nT = List.length triNodes
                      val nextTotV = IntInf.+ (IntInf.fromInt (!totalVertsRef), IntInf.fromInt nV)
                      val maxVInf = IntInf.fromInt (#maxVertices (MeshIoLimits.core lim))
                      val () =
                        if IntInf.> (nextTotV, maxVInf) then
                          MeshError.fail (MeshError.LimitExceeded, "LIMIT_VERTICES",
                            "3MF vertex count (" ^ IntInf.toString nextTotV ^ ") exceeds limit ("
                            ^ IntInf.toString maxVInf ^ ")")
                        else totalVertsRef := IntInf.toInt nextTotV
                      val nextTotT = IntInf.+ (IntInf.fromInt (!totalTrisRef), IntInf.fromInt nT)
                      val maxTInf = IntInf.fromInt (#maxTriangles (MeshIoLimits.core lim))
                      val () =
                        if IntInf.> (nextTotT, maxTInf) then
                          MeshError.fail (MeshError.LimitExceeded, "LIMIT_TRIANGLES",
                            "3MF triangle count (" ^ IntInf.toString nextTotT ^ ") exceeds limit ("
                            ^ IntInf.toString maxTInf ^ ")")
                        else totalTrisRef := IntInf.toInt nextTotT

                      val rawPosArr = RealArray.array (3 * nV, 0.0)
                      fun reqCoord (vElem, attrName) =
                        case attrLocal (vElem, attrName) of
                          SOME s =>
                            let val v = parseReal ("vertex " ^ attrName, s) * scaleFactor
                            in
                              if Real.isFinite v then v
                              else MeshError.fail (MeshError.Degenerate, "THREEMF_NONFINITE",
                                     "scaled vertex " ^ attrName ^ " is non-finite")
                            end
                        | NONE =>
                            MeshError.fail (MeshError.Format, "THREEMF_MISSING_COORD",
                              "<vertex> missing required '" ^ attrName ^ "' attribute")
                      fun fillVert (i, []) = ()
                        | fillVert (i, vElem :: rest) =
                            let
                              val x = reqCoord (vElem, "x")
                              val y = reqCoord (vElem, "y")
                              val z = reqCoord (vElem, "z")
                            in
                              RealArray.update (rawPosArr, 3 * i, x);
                              RealArray.update (rawPosArr, 3 * i + 1, y);
                              RealArray.update (rawPosArr, 3 * i + 2, z);
                              fillVert (i + 1, rest)
                            end
                      val () = fillVert (0, vertNodes)

                      (* Parse triangles and determine whether corner splitting (UVs / vertex colors) is needed *)
                      val defaultPindex = Option.getOpt (objPindexOpt, 0)
                      val hasMatIds = ref false
                      val hasColors = ref false
                      val hasUvs = ref false

                      val triV1 = Array.array (nT, 0)
                      val triV2 = Array.array (nT, 0)
                      val triV3 = Array.array (nT, 0)
                      val triMat = Array.array (nT, 0)
                      val triUv1 = Array.array (nT, (0.0, 0.0))
                      val triUv2 = Array.array (nT, (0.0, 0.0))
                      val triUv3 = Array.array (nT, (0.0, 0.0))
                      val triCol1 = Array.array (nT, (1.0, 1.0, 1.0, 1.0))
                      val triCol2 = Array.array (nT, (1.0, 1.0, 1.0, 1.0))
                      val triCol3 = Array.array (nT, (1.0, 1.0, 1.0, 1.0))
                      (* Key (pid, index) pairs per corner so multiple colorgroups / texture2dgroups never collide *)
                      val triUvPid = Array.array (nT, ~1)
                      val triUvKey1 = Array.array (nT, ~1)
                      val triUvKey2 = Array.array (nT, ~1)
                      val triUvKey3 = Array.array (nT, ~1)
                      val triColPid = Array.array (nT, ~1)
                      val triColKey1 = Array.array (nT, ~1)
                      val triColKey2 = Array.array (nT, ~1)
                      val triColKey3 = Array.array (nT, ~1)

                      fun checkVIdx idx =
                        if idx < 0 orelse idx >= nV then
                          MeshError.fail (MeshError.InvalidIndex, "THREEMF_VERT_OOB",
                            "triangle vertex index " ^ Int.toString idx ^ " out of bounds [0, "
                            ^ Int.toString nV ^ ")")
                        else ()

                      fun fillTri (f, []) = ()
                        | fillTri (f, tElem :: rest) =
                            let
                              val v1 = parseInt ("triangle v1", Option.getOpt (attrLocal (tElem, "v1"), ""))
                              val v2 = parseInt ("triangle v2", Option.getOpt (attrLocal (tElem, "v2"), ""))
                              val v3 = parseInt ("triangle v3", Option.getOpt (attrLocal (tElem, "v3"), ""))
                              val () = (checkVIdx v1; checkVIdx v2; checkVIdx v3)
                              val () =
                                (Array.update (triV1, f, v1);
                                 Array.update (triV2, f, v2);
                                 Array.update (triV3, f, v3))
                              val pidOpt =
                                case attrLocal (tElem, "pid") of
                                  SOME ps => SOME (parseInt ("triangle pid", ps))
                                | NONE => objPidOpt
                              val () =
                                case pidOpt of
                                  NONE => ()
                                | SOME pid =>
                                    let
                                      val p1 =
                                        case attrLocal (tElem, "p1") of
                                          SOME ps => parseInt ("triangle p1", ps)
                                        | NONE => defaultPindex
                                      val p2 =
                                        case attrLocal (tElem, "p2") of
                                          SOME ps => parseInt ("triangle p2", ps)
                                        | NONE => p1
                                      val p3 =
                                        case attrLocal (tElem, "p3") of
                                          SOME ps => parseInt ("triangle p3", ps)
                                        | NONE => p1
                                    in
                                      case IntTable.find (propTable, pid) of
                                        NONE => ()
                                      | SOME (GrpBaseMaterials mats) =>
                                          if p1 < 0 orelse p1 >= Vector.length mats then
                                            MeshError.fail (MeshError.InvalidIndex, "THREEMF_MAT_OOB",
                                              "triangle material property index " ^ Int.toString p1 ^ " out of bounds")
                                          else
                                            (hasMatIds := true;
                                             Array.update (triMat, f, Vector.sub (mats, p1)))
                                      | SOME (GrpColorGroup cols) =>
                                          let
                                            val nc = Vector.length cols
                                            fun getC idx =
                                              if idx < 0 orelse idx >= nc then
                                                MeshError.fail (MeshError.InvalidIndex, "THREEMF_COLOR_OOB",
                                                  "colorgroup index " ^ Int.toString idx ^ " out of bounds")
                                              else Vector.sub (cols, idx)
                                          in
                                            hasColors := true;
                                            Array.update (triCol1, f, getC p1);
                                            Array.update (triCol2, f, getC p2);
                                            Array.update (triCol3, f, getC p3);
                                            Array.update (triColPid, f, pid);
                                            Array.update (triColKey1, f, p1);
                                            Array.update (triColKey2, f, p2);
                                            Array.update (triColKey3, f, p3)
                                          end
                                      | SOME (GrpTexture2dGroup {matIndex, coords}) =>
                                          let
                                            val nu = Vector.length coords
                                            fun getUv idx =
                                              if idx < 0 orelse idx >= nu then
                                                MeshError.fail (MeshError.InvalidIndex, "THREEMF_UV_OOB",
                                                  "tex2coord index " ^ Int.toString idx ^ " out of bounds")
                                              else Vector.sub (coords, idx)
                                          in
                                            hasUvs := true;
                                            hasMatIds := true;
                                            Array.update (triMat, f, matIndex);
                                            Array.update (triUv1, f, getUv p1);
                                            Array.update (triUv2, f, getUv p2);
                                            Array.update (triUv3, f, getUv p3);
                                            Array.update (triUvPid, f, pid);
                                            Array.update (triUvKey1, f, p1);
                                            Array.update (triUvKey2, f, p2);
                                            Array.update (triUvKey3, f, p3)
                                          end
                                    end
                            in
                              fillTri (f + 1, rest)
                            end
                      val () = fillTri (0, triNodes)

                      val (finalPos, finalIdx, finalUvs, finalCols) =
                        if not (!hasUvs) andalso not (!hasColors) then
                          let
                            val idxVec = Vector.tabulate (3 * nT, fn i =>
                              let val f = i div 3 val c = i mod 3
                              in
                                if c = 0 then Array.sub (triV1, f)
                                else if c = 1 then Array.sub (triV2, f)
                                else Array.sub (triV3, f)
                              end)
                          in
                            (RealArray.vector rawPosArr, idxVec, NONE, NONE)
                          end
                        else
                          let
                            val cornerMap : int StringTable.table = StringTable.new (Int.max (16, nV))
                            val posDyn = DynArray.new (Int.max (16, 3 * nV), 0.0)
                            val uvDyn = DynArray.new (Int.max (16, 2 * nV), 0.0)
                            val colDyn = DynArray.new (Int.max (16, 4 * nV), 1.0)
                            val newIdxArr = Array.array (3 * nT, 0)
                            val outVCount = ref 0
                            fun getOrAddCorner (origV, uvPid, uvK, colPid, colK, (u, v), (r, g, b, a)) : int =
                              let
                                val key =
                                  Int.toString origV ^ ":" ^ Int.toString uvPid ^ ":" ^ Int.toString uvK
                                  ^ ":" ^ Int.toString colPid ^ ":" ^ Int.toString colK
                              in
                                case StringTable.find (cornerMap, key) of
                                  SOME vid => vid
                                | NONE =>
                                    let
                                      val vid = !outVCount
                                      val () = outVCount := vid + 1
                                      val () =
                                        if vid >= nV then
                                          (totalVertsRef := !totalVertsRef + 1;
                                           MeshIoLimits.checkVertices (lim, !totalVertsRef))
                                        else ()
                                    in
                                      StringTable.insert (cornerMap, key, vid);
                                      DynArray.push (posDyn, RealArray.sub (rawPosArr, 3 * origV));
                                      DynArray.push (posDyn, RealArray.sub (rawPosArr, 3 * origV + 1));
                                      DynArray.push (posDyn, RealArray.sub (rawPosArr, 3 * origV + 2));
                                      if !hasUvs then
                                        (DynArray.push (uvDyn, u);
                                         DynArray.push (uvDyn, v))
                                      else ();
                                      if !hasColors then
                                        (DynArray.push (colDyn, r);
                                         DynArray.push (colDyn, g);
                                         DynArray.push (colDyn, b);
                                         DynArray.push (colDyn, a))
                                      else ();
                                      vid
                                    end
                              end
                            fun splitTris f =
                              if f >= nT then ()
                              else
                                let
                                  val uPid = Array.sub (triUvPid, f)
                                  val cPid = Array.sub (triColPid, f)
                                  val j0 = getOrAddCorner (Array.sub (triV1, f),
                                    uPid, Array.sub (triUvKey1, f), cPid, Array.sub (triColKey1, f),
                                    Array.sub (triUv1, f), Array.sub (triCol1, f))
                                  val j1 = getOrAddCorner (Array.sub (triV2, f),
                                    uPid, Array.sub (triUvKey2, f), cPid, Array.sub (triColKey2, f),
                                    Array.sub (triUv2, f), Array.sub (triCol2, f))
                                  val j2 = getOrAddCorner (Array.sub (triV3, f),
                                    uPid, Array.sub (triUvKey3, f), cPid, Array.sub (triColKey3, f),
                                    Array.sub (triUv3, f), Array.sub (triCol3, f))
                                in
                                  Array.update (newIdxArr, 3 * f, j0);
                                  Array.update (newIdxArr, 3 * f + 1, j1);
                                  Array.update (newIdxArr, 3 * f + 2, j2);
                                  splitTris (f + 1)
                                end
                            val () = splitTris 0
                            fun dynToRealVec da =
                              RealVector.tabulate (DynArray.length da, fn i => DynArray.sub (da, i))
                          in
                            (dynToRealVec posDyn,
                             Array.vector newIdxArr,
                             if !hasUvs then SOME (dynToRealVec uvDyn) else NONE,
                             if !hasColors then SOME (dynToRealVec colDyn) else NONE)
                          end

                      val meshVal = Mesh.fromRaw {
                        name = objName,
                        positions = finalPos,
                        indices = finalIdx,
                        normals = NONE,
                        tangents = NONE,
                        texcoords0 = finalUvs,
                        texcoords1 = NONE,
                        colors = finalCols,
                        joints = NONE,
                        weights = NONE,
                        materialIds = if !hasMatIds then SOME (Array.vector triMat) else NONE,
                        morphTargets = Vector.fromList [],
                        customVertexAttrs = [],
                        customFaceAttrs = []
                      }
                      val meshIdx = DynArray.length meshesDyn
                      val () = DynArray.push (meshesDyn, meshVal)
                    in
                      meshIdx
                    end

                  fun parseCompRef (elem : Xml.element) : comp_ref =
                    let
                      val objId =
                        case attrLocal (elem, "objectid") of
                          SOME s => parseInt ("objectid", s)
                        | NONE =>
                            MeshError.fail (MeshError.Format, "THREEMF_MISSING_OBJECTID",
                              "component/item missing objectid attribute")
                      val xform =
                        Option.map (fn s => parseTransform (scaleFactor, s))
                          (attrLocal (elem, "transform"))
                      val subPath =
                        case attrPrefixedOrUri (elem, "production", "p", "path") of
                          SOME p => SOME (normalizeOpcPath ("", p))
                        | NONE => NONE
                    in
                      {objectId = objId, transform = xform, subPath = subPath}
                    end

                  val () =
                    case findChildNamed (root, "resources") of
                      NONE => ()
                    | SOME resElem =>
                        List.app (fn child =>
                          let val ln = elemLocalName child
                          in
                            if ln = "basematerials" then parseBaseMaterials child
                            else if ln = "colorgroup" then parseColorGroup child
                            else if ln = "texture2d" then parseTexture2d child
                            else if ln = "texture2dgroup" then parseTexture2dGroup child
                            else if ln = "object" then
                              let
                                val oid =
                                  case attrLocal (child, "id") of
                                    SOME s => parseInt ("object id", s)
                                  | NONE =>
                                      MeshError.fail (MeshError.Format, "THREEMF_MISSING_ID",
                                        "<object> missing id attribute")
                                val oName = attrLocal (child, "name")
                                val oPid = Option.map (fn s => parseInt ("object pid", s)) (attrLocal (child, "pid"))
                                val oPindex = Option.map (fn s => parseInt ("object pindex", s)) (attrLocal (child, "pindex"))
                              in
                                case (findChildNamed (child, "mesh"), findChildNamed (child, "components")) of
                                  (SOME mElem, _) =>
                                    let val mi = parseMeshElem (oName, oPid, oPindex, mElem)
                                    in IntTable.insert (objTable, oid, ObjMesh mi) end
                                | (NONE, SOME cElem) =>
                                    let
                                      val comps = List.map parseCompRef (childElemsNamed (cElem, "component"))
                                    in
                                      IntTable.insert (objTable, oid, ObjComponents {name = oName, comps = comps})
                                    end
                                | (NONE, NONE) =>
                                    let
                                      val mi = DynArray.length meshesDyn
                                      val () = DynArray.push (meshesDyn, Mesh.withName (Mesh.empty, oName))
                                    in
                                      IntTable.insert (objTable, oid, ObjMesh mi)
                                    end
                              end
                            else ()
                          end)
                          (Xml.childElements resElem)

                  val buildItems =
                    case findChildNamed (root, "build") of
                      NONE => []
                    | SOME bElem => List.map parseCompRef (childElemsNamed (bElem, "item"))

                  val parsed : parsed_model = {
                    unit = modelUnit,
                    metadata = metaPairs,
                    objects = objTable,
                    buildItems = buildItems
                  }
                  val () = StringTable.insert (modelCache, normModelPath, parsed)
                in
                  parsed
                end

          val rootParsed = loadModel rootModelPath

          (* Expand <build> items and <components> into MeshScene.scene_node array *)
          val dummyNode : MeshScene.scene_node = {
            name = NONE,
            transform = MeshScene.identityTransform,
            children = Vector.fromList [],
            meshIndex = NONE,
            skinIndex = NONE,
            cameraIndex = NONE,
            lightIndex = NONE,
            morphWeights = NONE,
            instanceTransforms = NONE
          }
          val nodesDyn = DynArray.new (16, dummyNode)

          fun isCycle (key : string * int, stack : (string * int) list) : bool =
            List.exists (fn (p, oid) => p = #1 key andalso oid = #2 key) stack

          fun buildNodeIter (initModelPath : string, initRef : comp_ref) : int =
            let
              val maxSceneNodes = #maxSceneNodes (MeshIoLimits.core lim)
              fun enterNode (curModelPath : string, depth : int, activeStack : (string * int) list, cref : comp_ref)
                  : int * (string * int * (string * int) list * string option * MeshScene.node_transform * comp_ref list) option =
                let
                  val () = MeshIoLimits.checkSceneDepth (lim, depth)
                  val targetPath = Option.getOpt (#subPath cref, curModelPath)
                  val targetOid = #objectId cref
                  val () =
                    if isCycle ((targetPath, targetOid), activeStack) then
                      MeshError.fail (MeshError.Topology, "THREEMF_COMPONENT_CYCLE",
                        "cyclic 3MF component reference to object " ^ Int.toString targetOid
                        ^ " in '" ^ targetPath ^ "'")
                    else ()
                  val targetModel = loadModel targetPath
                  val obj =
                    case IntTable.find (#objects targetModel, targetOid) of
                      SOME ob => ob
                    | NONE =>
                        MeshError.fail (MeshError.InvalidIndex, "THREEMF_UNKNOWN_OBJECT",
                          "reference to unknown objectid " ^ Int.toString targetOid
                          ^ " in '" ^ targetPath ^ "'")
                  val nodeXform =
                    case #transform cref of
                      NONE => MeshScene.identityTransform
                    | SOME m4 => MeshScene.TransformMatrix m4
                  val nodeIdx = DynArray.length nodesDyn
                  val () =
                    if nodeIdx >= maxSceneNodes then
                      MeshError.fail (MeshError.LimitExceeded, "LIMIT_SCENE_NODES",
                        "3MF scene node count exceeds maxSceneNodes ("
                        ^ Int.toString maxSceneNodes ^ ")")
                    else ()
                in
                  case obj of
                    ObjMesh mi =>
                      (DynArray.push (nodesDyn, {
                         name = Mesh.name (DynArray.sub (meshesDyn, mi)),
                         transform = nodeXform,
                         children = Vector.fromList [],
                         meshIndex = SOME mi,
                         skinIndex = NONE,
                         cameraIndex = NONE,
                         lightIndex = NONE,
                         morphWeights = NONE,
                         instanceTransforms = NONE
                       });
                       (nodeIdx, NONE))
                  | ObjComponents {name, comps} =>
                      (DynArray.push (nodesDyn, dummyNode);
                       (nodeIdx, SOME (targetPath, depth + 1, (targetPath, targetOid) :: activeStack, name, nodeXform, comps)))
                end

              (* Explicit frame stack for stack-safe iterative DFS over arbitrary component depth *)
              fun stepFrames [] = ~1
                | stepFrames ((nodeIdx, modelPath, childDepth, activeStack, name, xform, remComps, revChildIds) :: frames) =
                    case remComps of
                      [] =>
                        let
                          val () = DynArray.update (nodesDyn, nodeIdx, {
                            name = name,
                            transform = xform,
                            children = Vector.fromList (List.rev revChildIds),
                            meshIndex = NONE,
                            skinIndex = NONE,
                            cameraIndex = NONE,
                            lightIndex = NONE,
                            morphWeights = NONE,
                            instanceTransforms = NONE
                          })
                        in
                          case frames of
                            [] => nodeIdx
                          | (pIdx, pPath, pDepth, pActive, pName, pXf, pRem, pChildren) :: pRest =>
                              stepFrames ((pIdx, pPath, pDepth, pActive, pName, pXf, pRem, nodeIdx :: pChildren) :: pRest)
                        end
                    | c :: cs =>
                        let
                          val (cIdx, compOpt) = enterNode (modelPath, childDepth, activeStack, c)
                        in
                          case compOpt of
                            NONE =>
                              stepFrames ((nodeIdx, modelPath, childDepth, activeStack, name, xform, cs, cIdx :: revChildIds) :: frames)
                          | SOME (cPath, cDepth, cActive, cName, cXf, cComps) =>
                              stepFrames (
                                (cIdx, cPath, cDepth, cActive, cName, cXf, cComps, [])
                                :: (nodeIdx, modelPath, childDepth, activeStack, name, xform, cs, revChildIds)
                                :: frames)
                        end
              val (rootIdx, compOpt) = enterNode (initModelPath, 0, [], initRef)
            in
              case compOpt of
                NONE => rootIdx
              | SOME (cPath, cDepth, cActive, cName, cXf, cComps) =>
                  stepFrames [(rootIdx, cPath, cDepth, cActive, cName, cXf, cComps, [])]
            end

          val rootNodeIndices =
            Vector.fromList (List.map (fn item =>
              buildNodeIter (rootModelPath, item))
              (#buildItems rootParsed))

          val matsVec =
            if DynArray.length materialsDyn = 0 then Vector.fromList [MeshScene.defaultMaterial]
            else DynArray.toVector materialsDyn

          val titleOpt =
            case List.find (fn (k, _) => asciiLower k = "title") (#metadata rootParsed) of
              SOME (_, v) => SOME v
            | NONE => NONE

          val scene : MeshScene.scene = {
            name = titleOpt,
            meshes = DynArray.toVector meshesDyn,
            materials = matsVec,
            images = DynArray.toVector imagesDyn,
            textures = DynArray.toVector texturesDyn,
            samplers = DynArray.toVector samplersDyn,
            cameras = Vector.fromList [],
            lights = Vector.fromList [],
            nodes = DynArray.toVector nodesDyn,
            roots = rootNodeIndices,
            skins = Vector.fromList [],
            animations = Vector.fromList []
          }
          val () = MeshScene.validate (MeshIoLimits.core lim) scene
        in
          {
            unit = #unit rootParsed,
            metadata = #metadata rootParsed,
            scene = scene,
            images = DynArray.toVector decodedImgsDyn
          }
        end
    in
      let
        val res = runDecode () handle ex => (Zip.close arch; raise ex)
      in
        Zip.close arch;
        res
      end
    end

  fun decodeMesh (opts : read_options) (bytes : Word8Vector.vector) : Mesh.t =
    let
      val mdl = decode opts bytes
      val sc = #scene mdl
      val () = MeshIoUtil.checkFlattenedSceneLimits (MeshIoLimits.core (#limits opts), sc)
      val pose = MeshScene.restPose sc
    in
      MeshScene.flattenToMesh pose sc
    end

  (* ---- Encoding ---- *)

  fun xmlEscape (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 16)
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          (case String.sub (s, i) of
             #"&" => CharBuf.pushString (buf, "&amp;")
           | #"<" => CharBuf.pushString (buf, "&lt;")
           | #">" => CharBuf.pushString (buf, "&gt;")
           | #"\"" => CharBuf.pushString (buf, "&quot;")
           | #"'" => CharBuf.pushString (buf, "&apos;")
           | c => CharBuf.pushChar (buf, c);
           loop (i + 1))
    in
      loop 0;
      CharBuf.toString buf
    end

  fun fmtReal (x : real) : string =
    let
      val v = if Real.== (x, 0.0) then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 9)) v
    in
      String.map (fn #"~" => #"-" | c => c) s
    end

  fun clampByte (x : real) : int =
    if not (Real.isFinite x) then 0
    else if x <= 0.0 then 0
    else if x >= 1.0 then 255
    else Int.min (255, Int.max (0, Real.round (x * 255.0)))

  fun hexByte (n : int) : string =
    let
      val digits = "0123456789ABCDEF"
      val hi = n div 16
      val lo = n mod 16
    in
      String.implode [String.sub (digits, hi), String.sub (digits, lo)]
    end

  fun formatHexRgba ((r, g, b, a) : MeshScene.rgba) : string =
    "#" ^ hexByte (clampByte r) ^ hexByte (clampByte g) ^ hexByte (clampByte b)
    ^ (if clampByte a = 255 then "" else hexByte (clampByte a))

  fun mat4To3mfTransform (transScale : real, m : Geom3d.mat4) : string =
    let
      val cols = Geom3d.toCols4 m
      fun c i = Vector.sub (cols, i)
      val nums = [
        c 0, c 1, c 2,
        c 4, c 5, c 6,
        c 8, c 9, c 10,
        c 12 * transScale, c 13 * transScale, c 14 * transScale
      ]
    in
      String.concatWith " " (List.map fmtReal nums)
    end

  fun isIdentityMat4 (m : Geom3d.mat4) : bool =
    let
      val cols = Geom3d.toCols4 m
      val id = Geom3d.toCols4 Geom3d.identity4
      fun loop i =
        if i >= 16 then true
        else if Real.abs (Vector.sub (cols, i) - Vector.sub (id, i)) <= 1.0e~12 then loop (i + 1)
        else false
    in
      loop 0
    end

  fun zipMethodOf (lvl : int) : ZipFormat.method =
    if lvl <= 0 then ZipFormat.Store
    else ZipFormat.Deflate

  fun encode (opts : write_options) (model : model_3mf) : Word8Vector.vector =
    let
      val sc = #scene model
      val () = MeshScene.validate MeshLimits.unlimited sc
      val outUnit = #unit opts
      val scaleFactor =
        if #unit model = outUnit then 1.0
        else unitToMeters (#unit model) / unitToMeters outUnit

      val nextResIdRef = ref 1
      fun allocId () =
        let val id = !nextResIdRef
        in nextResIdRef := id + 1; id end

      val buf = CharBuf.new 4096
      val () = CharBuf.pushString (buf,
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        ^ "<model unit=\"" ^ unitToString outUnit ^ "\" xml:lang=\"en-US\" "
        ^ "xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\" "
        ^ "xmlns:m=\"http://schemas.microsoft.com/3dmanufacturing/material/2015/02\" "
        ^ "xmlns:p=\"http://schemas.microsoft.com/3dmanufacturing/production/2015/06\">\n")

      (* Merge metadata from write_options and model_3mf *)
      val metaOutRev = ref ([] : (string * string) list)
      val seenMeta : unit StringTable.table = StringTable.new 8
      fun pushMeta (k, v) =
        let val kl = asciiLower k
        in
          if StringTable.member (seenMeta, kl) then ()
          else (StringTable.insert (seenMeta, kl, ()); metaOutRev := (k, v) :: !metaOutRev)
        end
      val () = Option.app (fn t => pushMeta ("Title", t)) (#title opts)
      val () = Option.app (fn d => pushMeta ("Designer", d)) (#designer opts)
      val () = List.app pushMeta (#metadata model)
      val () =
        List.app (fn (k, v) =>
          CharBuf.pushString (buf,
            "  <metadata name=\"" ^ xmlEscape k ^ "\">" ^ xmlEscape v ^ "</metadata>\n"))
          (List.rev (!metaOutRev))

      val () = CharBuf.pushString (buf, "  <resources>\n")

      (* Export textures from model.images *)
      val extraZipSpecsRev = ref ([] : Zip.entry_spec list)
      val imgModelLen = Vector.length (#images model)
      val tex2dIdByTexIdx = Array.array (Vector.length (#textures sc), NONE : int option)

      val () =
        Vector.appi (fn (ti, tslot) =>
          let
            val imgIdx = #imageIndex tslot
          in
            if imgIdx >= 0 andalso imgIdx < imgModelLen then
              case Vector.sub (#images model, imgIdx) of
                NONE => ()
              | SOME img =>
                  let
                    val texResId = allocId ()
                    val texPath = "3D/Textures/tex_" ^ Int.toString ti ^ ".png"
                    val pngBytes = Png.encode img
                    val hdr = Zip.makeEntryHeader texPath
                    val () = extraZipSpecsRev := {header = hdr, data = pngBytes} :: !extraZipSpecsRev
                    val (uStyle, vStyle, filtStr) =
                      case #samplerIndex tslot of
                        NONE => ("wrap", "wrap", "linear")
                      | SOME si =>
                          let
                            val samp = Vector.sub (#samplers sc, si)
                            fun wStr MeshScene.WrapRepeat = "wrap"
                              | wStr MeshScene.WrapMirroredRepeat = "mirror"
                              | wStr MeshScene.WrapClampToEdge = "clamp"
                            val fStr =
                              case #magFilter samp of
                                SOME MeshScene.FilterNearest => "nearest"
                              | _ => "linear"
                          in
                            (wStr (#wrapS samp), wStr (#wrapT samp), fStr)
                          end
                  in
                    Array.update (tex2dIdByTexIdx, ti, SOME texResId);
                    CharBuf.pushString (buf,
                      "    <m:texture2d id=\"" ^ Int.toString texResId
                      ^ "\" path=\"/" ^ texPath ^ "\" contenttype=\"image/png\" "
                      ^ "tilestyleu=\"" ^ uStyle ^ "\" tilestylev=\"" ^ vStyle
                      ^ "\" filter=\"" ^ filtStr ^ "\"/>\n")
                  end
            else ()
          end)
          (#textures sc)

      (* Export basematerials if any materials exist *)
      val nMats = Vector.length (#materials sc)
      val baseMatsIdOpt =
        if nMats = 0 then NONE
        else
          let val bid = allocId ()
          in
            CharBuf.pushString (buf, "    <basematerials id=\"" ^ Int.toString bid ^ "\">\n");
            Vector.appi (fn (i, mat) =>
              let
                val mName = Option.getOpt (#name mat, "material_" ^ Int.toString i)
                val hex = formatHexRgba (#baseColorFactor mat)
              in
                CharBuf.pushString (buf,
                  "      <base name=\"" ^ xmlEscape mName ^ "\" displaycolor=\"" ^ hex ^ "\"/>\n")
              end)
              (#materials sc);
            CharBuf.pushString (buf, "    </basematerials>\n");
            SOME bid
          end

      (* Export each mesh in sc.meshes *)
      val nMeshes = Vector.length (#meshes sc)
      val meshObjIds = Array.array (nMeshes, 0)

      fun exportMesh (mi : int, m : Mesh.t) =
        let
          val vc = Mesh.vertexCount m
          val tc = Mesh.triangleCount m
          val pos = Mesh.positions m
          val idxs = Mesh.indices m
          val midsOpt = Mesh.materialIds m

          (* Determine if mesh uses a textured material *)
          val meshTex2dIdOpt =
            case (Mesh.texcoords0 m, midsOpt) of
              (SOME _, SOME mids) =>
                if Vector.length mids > 0 then
                  let
                    val firstMat = Vector.sub (mids, 0)
                  in
                    if firstMat >= 0 andalso firstMat < nMats then
                      case #baseColorTexture (Vector.sub (#materials sc, firstMat)) of
                        SOME ti =>
                          if #textureIndex ti >= 0 andalso #textureIndex ti < Array.length tex2dIdByTexIdx then
                            Array.sub (tex2dIdByTexIdx, #textureIndex ti)
                          else NONE
                      | NONE => NONE
                    else NONE
                  end
                else NONE
            | (SOME _, NONE) =>
                if nMats > 0 then
                  case #baseColorTexture (Vector.sub (#materials sc, 0)) of
                    SOME ti =>
                      if #textureIndex ti >= 0 andalso #textureIndex ti < Array.length tex2dIdByTexIdx then
                        Array.sub (tex2dIdByTexIdx, #textureIndex ti)
                      else NONE
                  | NONE => NONE
                else NONE
            | _ => NONE

          val texGroupIdOpt =
            case (meshTex2dIdOpt, Mesh.texcoords0 m) of
              (SOME tid, SOME uvs) =>
                let val tgid = allocId ()
                in
                  CharBuf.pushString (buf,
                    "    <m:texture2dgroup id=\"" ^ Int.toString tgid ^ "\" texid=\""
                    ^ Int.toString tid ^ "\">\n");
                  let
                    fun loopUv i =
                      if i >= vc then ()
                      else
                        (CharBuf.pushString (buf,
                           "      <m:tex2coord u=\"" ^ fmtReal (RealVector.sub (uvs, 2 * i))
                           ^ "\" v=\"" ^ fmtReal (RealVector.sub (uvs, 2 * i + 1)) ^ "\"/>\n");
                         loopUv (i + 1))
                  in
                    loopUv 0
                  end;
                  CharBuf.pushString (buf, "    </m:texture2dgroup>\n");
                  SOME tgid
                end
            | _ => NONE

          val colorGroupIdOpt =
            case (texGroupIdOpt, Mesh.colors m) of
              (NONE, SOME cols) =>
                let val cgid = allocId ()
                in
                  CharBuf.pushString (buf, "    <m:colorgroup id=\"" ^ Int.toString cgid ^ "\">\n");
                  let
                    fun loopCol i =
                      if i >= vc then ()
                      else
                        let
                          val r = RealVector.sub (cols, 4 * i)
                          val g = RealVector.sub (cols, 4 * i + 1)
                          val b = RealVector.sub (cols, 4 * i + 2)
                          val a = RealVector.sub (cols, 4 * i + 3)
                        in
                          CharBuf.pushString (buf,
                            "      <m:color color=\"" ^ formatHexRgba (r, g, b, a) ^ "\"/>\n");
                          loopCol (i + 1)
                        end
                  in
                    loopCol 0
                  end;
                  CharBuf.pushString (buf, "    </m:colorgroup>\n");
                  SOME cgid
                end
            | _ => NONE

          val objId = allocId ()
          val () = Array.update (meshObjIds, mi, objId)
          val nameAttr =
            case Mesh.name m of
              NONE => ""
            | SOME nm => " name=\"" ^ xmlEscape nm ^ "\""
        in
          CharBuf.pushString (buf,
            "    <object id=\"" ^ Int.toString objId ^ "\" type=\"model\"" ^ nameAttr ^ ">\n");
          CharBuf.pushString (buf, "      <mesh>\n");
          CharBuf.pushString (buf, "        <vertices>\n");
          let
            fun loopV i =
              if i >= vc then ()
              else
                (CharBuf.pushString (buf,
                   "          <vertex x=\"" ^ fmtReal (RealVector.sub (pos, 3 * i) * scaleFactor)
                   ^ "\" y=\"" ^ fmtReal (RealVector.sub (pos, 3 * i + 1) * scaleFactor)
                   ^ "\" z=\"" ^ fmtReal (RealVector.sub (pos, 3 * i + 2) * scaleFactor) ^ "\"/>\n");
                 loopV (i + 1))
          in
            loopV 0
          end;
          CharBuf.pushString (buf, "        </vertices>\n");
          CharBuf.pushString (buf, "        <triangles>\n");
          let
            fun loopT f =
              if f >= tc then ()
              else
                let
                  val i0 = Vector.sub (idxs, 3 * f)
                  val i1 = Vector.sub (idxs, 3 * f + 1)
                  val i2 = Vector.sub (idxs, 3 * f + 2)
                  val propAttrs =
                    case texGroupIdOpt of
                      SOME tgid =>
                        " pid=\"" ^ Int.toString tgid ^ "\" p1=\"" ^ Int.toString i0
                        ^ "\" p2=\"" ^ Int.toString i1 ^ "\" p3=\"" ^ Int.toString i2 ^ "\""
                    | NONE =>
                        (case colorGroupIdOpt of
                           SOME cgid =>
                             " pid=\"" ^ Int.toString cgid ^ "\" p1=\"" ^ Int.toString i0
                             ^ "\" p2=\"" ^ Int.toString i1 ^ "\" p3=\"" ^ Int.toString i2 ^ "\""
                         | NONE =>
                             (case (baseMatsIdOpt, midsOpt) of
                                (SOME bid, SOME mids) =>
                                  " pid=\"" ^ Int.toString bid ^ "\" p1=\""
                                  ^ Int.toString (Vector.sub (mids, f)) ^ "\""
                              | (SOME bid, NONE) =>
                                  " pid=\"" ^ Int.toString bid ^ "\" p1=\"0\""
                              | (NONE, _) => ""))
                in
                  CharBuf.pushString (buf,
                    "          <triangle v1=\"" ^ Int.toString i0
                    ^ "\" v2=\"" ^ Int.toString i1
                    ^ "\" v3=\"" ^ Int.toString i2 ^ "\"" ^ propAttrs ^ "/>\n");
                  loopT (f + 1)
                end
          in
            loopT 0
          end;
          CharBuf.pushString (buf, "        </triangles>\n");
          CharBuf.pushString (buf, "      </mesh>\n");
          CharBuf.pushString (buf, "    </object>\n")
        end

      val () = Vector.appi exportMesh (#meshes sc)

      (* Emit component-assembly objects iteratively (post-order) for scene nodes *)
      val nNodes = Vector.length (#nodes sc)
      val nodeObjIds = Array.array (nNodes, NONE : int option)

      fun emitNodeFinished (ni : int) : int =
        case Array.sub (nodeObjIds, ni) of
          SOME oid => oid
        | NONE =>
            let
              val nd = Vector.sub (#nodes sc, ni)
              val hasChildren = Vector.length (#children nd) > 0
              val hasInsts = Option.isSome (#instanceTransforms nd)
            in
              if not hasChildren andalso not hasInsts then
                case #meshIndex nd of
                  SOME mi =>
                    let val oid = Array.sub (meshObjIds, mi)
                    in Array.update (nodeObjIds, ni, SOME oid); oid end
                | NONE =>
                    let val oid = allocId ()
                    in
                      CharBuf.pushString (buf,
                        "    <object id=\"" ^ Int.toString oid ^ "\" type=\"model\"><components/></object>\n");
                      Array.update (nodeObjIds, ni, SOME oid);
                      oid
                    end
              else
                let
                  val childCompsRev = ref ([] : (int * Geom3d.mat4 option) list)
                  val () =
                    case (#meshIndex nd, #instanceTransforms nd) of
                      (SOME mi, NONE) =>
                        childCompsRev := (Array.sub (meshObjIds, mi), NONE) :: !childCompsRev
                    | (SOME mi, SOME insts) =>
                        let val moid = Array.sub (meshObjIds, mi)
                        in
                          Vector.app (fn m4 =>
                            childCompsRev := (moid, SOME m4) :: !childCompsRev) insts
                        end
                    | (NONE, _) => ()
                  val () =
                    Vector.app (fn ci =>
                      let
                        val cNode = Vector.sub (#nodes sc, ci)
                        val cOid = valOf (Array.sub (nodeObjIds, ci))
                        val cMat = MeshScene.nodeToMat4 (#transform cNode)
                        val cXformOpt = if isIdentityMat4 cMat then NONE else SOME cMat
                      in
                        childCompsRev := (cOid, cXformOpt) :: !childCompsRev
                      end)
                      (#children nd)
                  val oid = allocId ()
                  val nameAttr =
                    case #name nd of
                      NONE => ""
                    | SOME nm => " name=\"" ^ xmlEscape nm ^ "\""
                in
                  CharBuf.pushString (buf,
                    "    <object id=\"" ^ Int.toString oid ^ "\" type=\"model\"" ^ nameAttr ^ ">\n"
                    ^ "      <components>\n");
                  List.app (fn (cid, xfOpt) =>
                    let
                      val xfAttr =
                        case xfOpt of
                          NONE => ""
                        | SOME m4 => " transform=\"" ^ mat4To3mfTransform (scaleFactor, m4) ^ "\""
                    in
                      CharBuf.pushString (buf,
                        "        <component objectid=\"" ^ Int.toString cid ^ "\"" ^ xfAttr ^ "/>\n")
                    end)
                    (List.rev (!childCompsRev));
                  CharBuf.pushString (buf, "      </components>\n    </object>\n");
                  Array.update (nodeObjIds, ni, SOME oid);
                  oid
                end
            end

      fun ensureNodeObject (startNi : int) : int =
        let
          fun loop [] = valOf (Array.sub (nodeObjIds, startNi))
            | loop ((ni, expanded) :: rest) =
                if Option.isSome (Array.sub (nodeObjIds, ni)) then loop rest
                else if expanded then
                  (ignore (emitNodeFinished ni); loop rest)
                else
                  let
                    val nd = Vector.sub (#nodes sc, ni)
                    val nextStack =
                      Vector.foldr (fn (ci, acc) => (ci, false) :: acc)
                        ((ni, true) :: rest)
                        (#children nd)
                  in
                    loop nextStack
                  end
        in
          loop [(startNi, false)]
        end

      (* Prepare build items before closing <resources> *)
      val buildItemsList : (int * Geom3d.mat4 option) list =
        if Vector.length (#roots sc) > 0 then
          List.map (fn ri =>
            let
              val rNode = Vector.sub (#nodes sc, ri)
              val rOid = ensureNodeObject ri
              val rMat = MeshScene.nodeToMat4 (#transform rNode)
              val rXformOpt = if isIdentityMat4 rMat then NONE else SOME rMat
            in
              (rOid, rXformOpt)
            end)
            (Vector.foldr (op ::) [] (#roots sc))
        else
          List.tabulate (nMeshes, fn mi => (Array.sub (meshObjIds, mi), NONE))

      val () = CharBuf.pushString (buf, "  </resources>\n")
      val () = CharBuf.pushString (buf, "  <build>\n")
      val () =
        List.app (fn (oid, xfOpt) =>
          let
            val xfAttr =
              case xfOpt of
                NONE => ""
              | SOME m4 => " transform=\"" ^ mat4To3mfTransform (scaleFactor, m4) ^ "\""
          in
            CharBuf.pushString (buf,
              "    <item objectid=\"" ^ Int.toString oid ^ "\"" ^ xfAttr ^ "/>\n")
          end)
          buildItemsList
      val () = CharBuf.pushString (buf, "  </build>\n</model>\n")

      val modelXmlBytes = Byte.stringToBytes (CharBuf.toString buf)
      val contentTypesBytes = Byte.stringToBytes (
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        ^ "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">\n"
        ^ "  <Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>\n"
        ^ "  <Default Extension=\"model\" ContentType=\"application/vnd.ms-package.3dmanufacturing-3dmodel+xml\"/>\n"
        ^ "  <Default Extension=\"png\" ContentType=\"image/png\"/>\n"
        ^ "  <Default Extension=\"jpg\" ContentType=\"image/jpeg\"/>\n"
        ^ "</Types>\n")
      val rootRelsBytes = Byte.stringToBytes (
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        ^ "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\n"
        ^ "  <Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" "
        ^ "Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/>\n"
        ^ "</Relationships>\n")

      val zipMethod = zipMethodOf (#compressLevel opts)
      val deflateLvl =
        if #compressLevel opts <= 0 then Deflate.Store
        else if #compressLevel opts <= 3 then Deflate.Fast
        else if #compressLevel opts >= 8 then Deflate.Best
        else Deflate.Default
      val baseWOpts = Zip.reproducibleWriteOptions
      val zipWOpts : Zip.write_options = {
        defaultMethod = zipMethod,
        deflateLevel = deflateLvl,
        bzip2BlockSize = #bzip2BlockSize baseWOpts,
        lzmaProps = #lzmaProps baseWOpts,
        zstdOptions = #zstdOptions baseWOpts,
        comment = #comment baseWOpts,
        prefix = #prefix baseWOpts,
        forceZip64 = #forceZip64 baseWOpts,
        useDataDescriptor = #useDataDescriptor baseWOpts,
        emitExtendedTimestamp = #emitExtendedTimestamp baseWOpts,
        reproducible = #reproducible baseWOpts,
        fixedTime = #fixedTime baseWOpts,
        sortEntries = #sortEntries baseWOpts,
        rngSeed = #rngSeed baseWOpts,
        codecs = #codecs baseWOpts
      }
      val specs : Zip.entry_spec list =
        [
          {header = Zip.makeEntryHeader "[Content_Types].xml", data = contentTypesBytes},
          {header = Zip.makeEntryHeader "_rels/.rels", data = rootRelsBytes},
          {header = Zip.makeEntryHeader "3D/3dmodel.model", data = modelXmlBytes}
        ]
        @ List.rev (!extraZipSpecsRev)
    in
      Zip.createBytes zipWOpts specs
      handle ex as Zip.ZipError _ => mapZipError ex
    end

  fun encodeMesh (opts : write_options) (m : Mesh.t) : Word8Vector.vector =
    let
      val sc = MeshScene.fromMesh m
      val meta =
        case Mesh.name m of
          NONE => []
        | SOME nm => [("Title", nm)]
      val mdl : model_3mf = {
        unit = #unit opts,
        metadata = meta,
        scene = sc,
        images = Vector.fromList []
      }
    in
      encode opts mdl
    end

  fun readFile (opts : read_options) (path : string) : model_3mf =
    let
      val lim = #limits opts
      val () = MeshIoLimits.validate lim
      val maxBytes = #maxBufferBytes lim
      val ins =
        BinIO.openIn path
        handle IO.Io {name, function, ...} =>
          MeshError.fail (MeshError.IoError, "THREEMF_OPEN_FAILED",
            "cannot open 3MF file '" ^ name ^ "' (" ^ function ^ ")")
      fun readLoop (total : IntInf.int, revChunks : Word8Vector.vector list) : Word8Vector.vector =
        let
          val chunk = BinIO.inputN (ins, 65536)
          val clen = Word8Vector.length chunk
        in
          if clen = 0 then Word8Vector.concat (List.rev revChunks)
          else
            let
              val total' = IntInf.+ (total, IntInf.fromInt clen)
            in
              if total' > maxBytes then
                MeshError.fail (MeshError.LimitExceeded, "LIMIT_BUFFER_BYTES",
                  "3MF file exceeds maxBufferBytes (" ^ IntInf.toString maxBytes ^ ")")
              else readLoop (total', chunk :: revChunks)
            end
        end
      val bytes =
        (readLoop (IntInf.fromInt 0, []) before BinIO.closeIn ins)
        handle ex =>
          ((BinIO.closeIn ins handle _ => ());
           case ex of
             MeshError.MeshError _ => raise ex
           | IO.Io {name, function, ...} =>
               MeshError.fail (MeshError.IoError, "THREEMF_OPEN_FAILED",
                 "cannot read 3MF file '" ^ name ^ "' (" ^ function ^ ")")
           | _ => raise ex)
    in
      decode opts bytes
    end

  fun writeFile (opts : write_options) (path : string) (model : model_3mf) : unit =
    let
      val bytes = encode opts model
      val outs =
        BinIO.openOut path
        handle IO.Io {name, function, ...} =>
          MeshError.fail (MeshError.IoError, "THREEMF_WRITE_FAILED",
            "cannot open 3MF file '" ^ name ^ "' (" ^ function ^ ")")
    in
      (BinIO.output (outs, bytes); BinIO.closeOut outs)
      handle ex =>
        ((BinIO.closeOut outs handle _ => ());
         case ex of
           MeshError.MeshError _ => raise ex
         | IO.Io {name, function, ...} =>
             MeshError.fail (MeshError.IoError, "THREEMF_WRITE_FAILED",
               "cannot write 3MF file '" ^ name ^ "' (" ^ function ^ ")")
         | _ => raise ex)
    end
end
