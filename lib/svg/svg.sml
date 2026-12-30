(* Typed W3C SVG 1.1 and SVG 2 DOM, dual-profile XML and Pretty codec, and
   native .svgz I/O (docs/plans/lib/svg.md, M7). *)

(* Implements: SVG *)
structure Svg : SVG =
struct
  datatype profile = Svg1_1 | Svg2 | Auto

  datatype coord_units = UserSpaceOnUse | ObjectBoundingBox
  datatype spread_method = Pad | Reflect | Repeat
  datatype mask_type = MaskLuminance | MaskAlpha

  datatype marker_orient =
      OrientAuto
    | OrientAutoStartReverse
    | OrientAngleDeg of real

  datatype ref_coord =
      RefLen of CssValue.length
    | RefLeft | RefCenter | RefRight | RefTop | RefBottom

  type view_box = {minX : real, minY : real, width : real, height : real}
  type preserve_aspect_ratio = {
    align : Geom2d.align,
    meetOrSlice : Geom2d.meet_or_slice
  }

  type common = {
    id : string option,
    classes : string list,
    lang : string option,
    tabindex : int option,
    transform : SvgTransform.t,
    style : SvgStyle.props,
    inlineStyle : CssSyntax.declaration list,
    ariaLabel : string option,
    role : string option,
    dataAttrs : (string * string) list,
    extraAttrs : Xml.attribute list
  }

  val emptyCommon : common = {
    id = NONE,
    classes = [],
    lang = NONE,
    tabindex = NONE,
    transform = [],
    style = SvgStyle.empty,
    inlineStyle = [],
    ariaLabel = NONE,
    role = NONE,
    dataAttrs = [],
    extraAttrs = []
  }

  datatype shape =
      Rect of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length, height : CssValue.length,
        rx : CssValue.length option, ry : CssValue.length option
      }
    | Circle of {
        cx : CssValue.length option, cy : CssValue.length option,
        r : CssValue.length
      }
    | Ellipse of {
        cx : CssValue.length option, cy : CssValue.length option,
        rx : CssValue.length, ry : CssValue.length
      }
    | Line of {
        x1 : CssValue.length option, y1 : CssValue.length option,
        x2 : CssValue.length option, y2 : CssValue.length option
      }
    | Polyline of Geom2d.point list
    | Polygon of Geom2d.point list
    | Path of {d : SvgPath.t, pathLength : real option}

  type gradient_stop = {
    offset : real,
    color : Color.t option,
    opacity : real option,
    common : common
  }

  datatype filter_primitive =
      FeBlend of {in1 : string option, in2 : string option, mode : string, result : string option, common : common}
    | FeColorMatrix of {in1 : string option, matrixType : string, values : real list, result : string option, common : common}
    | FeComponentTransfer of {in1 : string option, funcs : Xml.element list, result : string option, common : common}
    | FeComposite of {in1 : string option, in2 : string option, operator : string, k : (real * real * real * real) option, result : string option, common : common}
    | FeConvolveMatrix of {in1 : string option, order : int * int, kernel : real list, result : string option, common : common}
    | FeDiffuseLighting of {in1 : string option, surfaceScale : real option, diffuseConstant : real option, light : Xml.element option, result : string option, common : common}
    | FeDisplacementMap of {in1 : string option, in2 : string option, scale : real option, xChannel : string option, yChannel : string option, result : string option, common : common}
    | FeDropShadow of {in1 : string option, dx : real option, dy : real option, stdDeviation : real * real option, floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}
    | FeFlood of {floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}
    | FeGaussianBlur of {in1 : string option, stdDeviation : real * real option, edgeMode : string option, result : string option, common : common}
    | FeImage of {href : string option, preserveAspectRatio : preserve_aspect_ratio option, result : string option, common : common}
    | FeMerge of {nodes : string list, result : string option, common : common}
    | FeMorphology of {in1 : string option, operator : string, radius : real * real option, result : string option, common : common}
    | FeOffset of {in1 : string option, dx : real option, dy : real option, result : string option, common : common}
    | FeSpecularLighting of {in1 : string option, surfaceScale : real option, specularConstant : real option, specularExponent : real option, light : Xml.element option, result : string option, common : common}
    | FeTile of {in1 : string option, result : string option, common : common}
    | FeTurbulence of {baseFrequency : real * real option, numOctaves : int option, seed : real option, turbType : string option, result : string option, common : common}
    | FeRaw of Xml.element

  datatype animation_kind =
      Animate | SetAnim | AnimateMotion | AnimateTransform | AnimateColor

  type animation = {
    kind : animation_kind,
    attributeName : string option,
    fromVal : string option,
    toVal : string option,
    values : string option,
    dur : string option,
    beginSpec : string option,
    repeatCount : string option,
    fillMode : string option,
    extraXml : Xml.element
  }

  datatype text_child =
      TextChars of string
    | TSpan of {
        x : CssValue.length list, y : CssValue.length list,
        dx : CssValue.length list, dy : CssValue.length list,
        rotate : real list,
        common : common,
        children : text_child list
      }
    | TextPath of {
        href : string option,
        path : SvgPath.t option,
        startOffset : CssValue.length option,
        side : string option,
        common : common,
        children : text_child list
      }
    | TextAnchor of {
        href : string option,
        target : string option,
        common : common,
        children : text_child list
      }
    | TextRaw of Xml.node

  datatype node =
      SvgEl of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        common : common,
        children : node list
      }
    | Group of {common : common, children : node list}
    | Defs of {common : common, children : node list}
    | Symbol of {
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        refX : ref_coord option, refY : ref_coord option,
        width : CssValue.length option, height : CssValue.length option,
        common : common,
        children : node list
      }
    | Use of {
        href : string,
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        common : common
      }
    | Switch of {common : common, children : node list}
    | Anchor of {
        href : string option,
        target : string option,
        download : string option,
        rel : string option,
        common : common,
        children : node list
      }
    | Shape of {shape : shape, common : common, children : node list}
    | Text of {
        x : CssValue.length list, y : CssValue.length list,
        dx : CssValue.length list, dy : CssValue.length list,
        rotate : real list,
        textLength : CssValue.length option,
        common : common,
        children : text_child list
      }
    | Image of {
        href : string option,
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        preserveAspectRatio : preserve_aspect_ratio option,
        common : common
      }
    | ForeignObject of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        common : common,
        xmlChildren : Xml.node list
      }
    | LinearGradient of {
        x1 : CssValue.length option, y1 : CssValue.length option,
        x2 : CssValue.length option, y2 : CssValue.length option,
        gradientUnits : coord_units option,
        gradientTransform : SvgTransform.t,
        spreadMethod : spread_method option,
        href : string option,
        common : common,
        stops : gradient_stop list
      }
    | RadialGradient of {
        cx : CssValue.length option, cy : CssValue.length option,
        r : CssValue.length option,
        fx : CssValue.length option, fy : CssValue.length option,
        fr : CssValue.length option,
        gradientUnits : coord_units option,
        gradientTransform : SvgTransform.t,
        spreadMethod : spread_method option,
        href : string option,
        common : common,
        stops : gradient_stop list
      }
    | Pattern of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        patternUnits : coord_units option,
        patternContentUnits : coord_units option,
        patternTransform : SvgTransform.t,
        href : string option,
        common : common,
        children : node list
      }
    | ClipPath of {
        clipPathUnits : coord_units option,
        common : common,
        children : node list
      }
    | Mask of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        maskUnits : coord_units option,
        maskContentUnits : coord_units option,
        maskType : mask_type option,
        common : common,
        children : node list
      }
    | Marker of {
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        refX : ref_coord option, refY : ref_coord option,
        markerWidth : CssValue.length option, markerHeight : CssValue.length option,
        markerUnits : string option,
        orient : marker_orient option,
        common : common,
        children : node list
      }
    | Filter of {
        x : CssValue.length option, y : CssValue.length option,
        width : CssValue.length option, height : CssValue.length option,
        filterUnits : coord_units option,
        primitiveUnits : coord_units option,
        common : common,
        primitives : filter_primitive list
      }
    | StyleSheet of {
        media : string option,
        cssType : string option,
        rawText : string,
        sheet : CssSheet.t,
        common : common
      }
    | Title of {text : string, common : common}
    | Desc of {text : string, common : common}
    | Metadata of {xmlChildren : Xml.node list, common : common}
    | View of {
        viewBox : view_box option,
        preserveAspectRatio : preserve_aspect_ratio option,
        common : common
      }
    | Anim of animation
    | RawElement of Xml.element
    | Comment of string
    | PI of {target : string, data : string}

  type document = {
    profile : profile,
    baseUri : Uri.t option,
    prolog : Xml.prolog_item list,
    root : {
      width : CssValue.length option,
      height : CssValue.length option,
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      namespaces : XmlStream.ns_decl list,
      common : common,
      children : node list
    },
    epilog : Xml.prolog_item list
  }

  val svgNamespace : string = "http://www.w3.org/2000/svg"

  exception SvgError of {code : string, message : string}

  type parse_config = {
    profile : profile,
    xmlConfig : XmlConfig.config,
    allowSvgz : bool,
    maxDecompressedBytes : int option
  }

  type write_config = {
    profile : profile,
    precision : int,
    writeXmlDecl : bool,
    pretty : bool,
    prettyWidth : int,
    compactPaths : bool,
    gzipLevel : Deflate.level
  }

  val defaultParseConfig : parse_config = {
    profile = Auto,
    xmlConfig = XmlConfig.default,
    allowSvgz = true,
    maxDecompressedBytes = SOME (64 * 1024 * 1024)
  }

  val defaultWriteConfig : write_config = {
    profile = Svg2,
    precision = 6,
    writeXmlDecl = false,
    pretty = false,
    prettyWidth = 80,
    compactPaths = false,
    gzipLevel = Deflate.Default
  }

  (* ---- Small ASCII and string helpers (via lib/unicode Ascii) ---- *)

  val asciiLower = Ascii.toLower
  val isWsp = Ascii.isSpace
  val trimAscii = Ascii.trim

  fun splitWhitespace (s : string) : string list =
    String.tokens isWsp s

  fun isAllXmlSpace (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in (c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") andalso loop (i + 1) end
    in
      loop 0
    end

  fun parseSignedInt (s : string) : int option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          (* Accumulate negatively so Int.minInt parses without Overflow. *)
          fun loop (i, negAcc) =
            if i >= n then
              if i = start then NONE
              else SOME (if neg then negAcc else ~negAcc)
            else
              let val c = String.sub (t, i)
              in
                if c >= #"0" andalso c <= #"9" then
                  loop (i + 1, negAcc * 10 - (Char.ord c - Char.ord #"0"))
                else NONE
              end
        in
          (loop (start, 0)) handle Overflow => NONE
        end
    end

  fun parseIntList (s : string) : int list option =
    let
      val t = trimAscii s
    in
      if t = "" then SOME []
      else
        let
          val parts = String.tokens (fn c => isWsp c orelse c = #",") t
          fun go ([], acc) = SOME (List.rev acc)
            | go (p :: rest, acc) =
                (case parseSignedInt p of
                   SOME n => go (rest, n :: acc)
                 | NONE => NONE)
        in
          go (parts, [])
        end
    end

  (* ---- Micro-attribute parsers ---- *)

  fun parseSvgLength (s : string) : CssValue.length option =
    let val t = trimAscii s
    in
      if t = "" then NONE
      else CssValue.parseLengthOrNumber (CssSyntax.parseComponentValues t)
    end

  fun parseLengthList (s : string) : CssValue.length list =
    let
      val t = trimAscii s
    in
      if t = "" then []
      else
        let
          val cvs = CssSyntax.parseComponentValues t
          fun go ([], acc) = List.rev acc
            | go (CssSyntax.Token CssSyntax.Whitespace :: rest, acc) = go (rest, acc)
            | go (CssSyntax.Token CssSyntax.Comma :: rest, acc) = go (rest, acc)
            | go (cv :: rest, acc) =
                (case CssValue.parseLengthOrNumber [cv] of
                   SOME l => go (rest, l :: acc)
                 | NONE => go (rest, acc))
        in
          go (cvs, [])
        end
    end

  fun parseViewBox (s : string) : view_box option =
    case SvgNum.parseList s of
      SOME [minX, minY, w, h] =>
        SOME {minX = minX, minY = minY, width = w, height = h}
    | _ => NONE

  fun parseAlign (s : string) : Geom2d.align option =
    case s of
      "none" => SOME Geom2d.AlignNone
    | "xMinYMin" => SOME Geom2d.XMinYMin
    | "xMidYMin" => SOME Geom2d.XMidYMin
    | "xMaxYMin" => SOME Geom2d.XMaxYMin
    | "xMinYMid" => SOME Geom2d.XMinYMid
    | "xMidYMid" => SOME Geom2d.XMidYMid
    | "xMaxYMid" => SOME Geom2d.XMaxYMid
    | "xMinYMax" => SOME Geom2d.XMinYMax
    | "xMidYMax" => SOME Geom2d.XMidYMax
    | "xMaxYMax" => SOME Geom2d.XMaxYMax
    | _ => NONE

  fun parsePreserveAspectRatio (s : string) : preserve_aspect_ratio option =
    let
      val toks0 = splitWhitespace s
      val toks =
        case toks0 of
          "defer" :: rest => rest
        | _ => toks0
    in
      case toks of
        [aStr] =>
          Option.map (fn a => {align = a, meetOrSlice = Geom2d.Meet}) (parseAlign aStr)
      | [aStr, mosStr] =>
          (case (parseAlign aStr, mosStr) of
             (SOME a, "meet") => SOME {align = a, meetOrSlice = Geom2d.Meet}
           | (SOME a, "slice") => SOME {align = a, meetOrSlice = Geom2d.Slice}
           | _ => NONE)
      | _ => NONE
    end

  fun parseCoordUnits (s : string) : coord_units option =
    case trimAscii s of
      "userSpaceOnUse" => SOME UserSpaceOnUse
    | "objectBoundingBox" => SOME ObjectBoundingBox
    | _ => NONE

  fun parseSpreadMethod (s : string) : spread_method option =
    case trimAscii s of
      "pad" => SOME Pad
    | "reflect" => SOME Reflect
    | "repeat" => SOME Repeat
    | _ => NONE

  fun parseMaskType (s : string) : mask_type option =
    case asciiLower (trimAscii s) of
      "luminance" => SOME MaskLuminance
    | "alpha" => SOME MaskAlpha
    | _ => NONE

  fun parseMarkerOrient (s : string) : marker_orient option =
    let val t = trimAscii s
    in
      case asciiLower t of
        "auto" => SOME OrientAuto
      | "auto-start-reverse" => SOME OrientAutoStartReverse
      | _ =>
          (case SvgNum.parse t of
             SOME deg => SOME (OrientAngleDeg deg)
           | NONE =>
               Option.map OrientAngleDeg
                 (CssValue.parseAngleDeg (CssSyntax.parseComponentValues t)))
    end

  fun parseRefCoord (s : string) : ref_coord option =
    let val t = trimAscii s
    in
      case asciiLower t of
        "left" => SOME RefLeft
      | "center" => SOME RefCenter
      | "right" => SOME RefRight
      | "top" => SOME RefTop
      | "bottom" => SOME RefBottom
      | _ => Option.map RefLen (parseSvgLength t)
    end

  fun parseAlpha (s : string) : real option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n > 0 andalso String.sub (t, n - 1) = #"%" then
        Option.map (fn v => v / 100.0) (SvgNum.parse (String.substring (t, 0, n - 1)))
      else
        SvgNum.parse t
    end

  fun parseOffset (s : string) : real option =
    parseAlpha s

  fun parseNumOptNum (s : string) : (real * real option) option =
    case SvgNum.parseList s of
      SOME [a] => SOME (a, NONE)
    | SOME [a, b] => SOME (a, SOME b)
    | _ => NONE

  fun parseOrder (s : string) : (int * int) option =
    case parseIntList s of
      SOME [n] => SOME (n, n)
    | SOME [nx, ny] => SOME (nx, ny)
    | _ => NONE

  fun parsePathStrict (s : string) : SvgPath.t =
    SvgPath.parse s
    handle SvgPath.PathError {offset, message} =>
      raise SvgError {
        code = "SVG-PATH",
        message = "invalid path data at offset " ^ Int.toString offset ^ ": " ^ message
      }

  fun parseTransformStrict (s : string) : SvgTransform.t =
    SvgTransform.parse s
    handle SvgTransform.TransformError {offset, message} =>
      raise SvgError {
        code = "SVG-TRANSFORM",
        message = "invalid transform at offset " ^ Int.toString offset ^ ": " ^ message
      }

  (* ---- XML attribute extraction helpers ---- *)

  fun isBareAttr (lname : string) (a : Xml.attribute) : bool =
    #uri (#name a) = NONE andalso #localName (#name a) = lname

  fun isNsAttr (nsUri : string, lname : string) (a : Xml.attribute) : bool =
    #uri (#name a) = SOME nsUri andalso #localName (#name a) = lname

  fun takeBare (lname : string, attrs : Xml.attribute list) : string option * Xml.attribute list =
    let
      fun go ([], found, keptRev) = (found, List.rev keptRev)
        | go (a :: rest, found, keptRev) =
            if isBareAttr lname a then
              go (rest, (case found of NONE => SOME (#value a) | _ => found), keptRev)
            else
              go (rest, found, a :: keptRev)
    in
      go (attrs, NONE, [])
    end

  fun takeBareParsed (lname : string, f : string -> 'a option, attrs : Xml.attribute list)
      : 'a option * Xml.attribute list =
    let
      fun go ([], keptRev) = (NONE, List.rev keptRev)
        | go (a :: rest, keptRev) =
            if isBareAttr lname a then
              (case f (#value a) of
                 SOME v => (SOME v, List.rev keptRev @ rest)
               | NONE => go (rest, a :: keptRev))
            else
              go (rest, a :: keptRev)
    in
      go (attrs, [])
    end

  fun takeXmlNsAttr (lname : string, attrs : Xml.attribute list) : string option * Xml.attribute list =
    let
      fun go ([], found, keptRev) = (found, List.rev keptRev)
        | go (a :: rest, found, keptRev) =
            if isNsAttr (XmlName.xmlNamespace, lname) a then
              go (rest, (case found of NONE => SOME (#value a) | _ => found), keptRev)
            else
              go (rest, found, a :: keptRev)
    in
      go (attrs, NONE, [])
    end

  (* SVG 2 section 5.12: bare href takes precedence over xlink:href when both exist. *)
  fun takeHref (attrs : Xml.attribute list) : string option * Xml.attribute list =
    let
      fun go ([], bareOpt, xlinkOpt, keptRev) =
            let
              val chosen =
                case bareOpt of
                  SOME _ => bareOpt
                | NONE => xlinkOpt
            in
              (chosen, List.rev keptRev)
            end
        | go (a :: rest, bareOpt, xlinkOpt, keptRev) =
            if isBareAttr "href" a then
              go (rest, (case bareOpt of NONE => SOME (#value a) | _ => bareOpt), xlinkOpt, keptRev)
            else if isNsAttr (XLink.xlinkNamespace, "href") a then
              go (rest, bareOpt, (case xlinkOpt of NONE => SOME (#value a) | _ => xlinkOpt), keptRev)
            else
              go (rest, bareOpt, xlinkOpt, a :: keptRev)
    in
      go (attrs, NONE, NONE, [])
    end

  fun isPresentationAttr (name : string) : bool =
    case name of
      "fill" => true
    | "fill-rule" => true
    | "fill-opacity" => true
    | "stroke" => true
    | "stroke-width" => true
    | "stroke-opacity" => true
    | "stroke-linecap" => true
    | "stroke-linejoin" => true
    | "stroke-miterlimit" => true
    | "stroke-dasharray" => true
    | "stroke-dashoffset" => true
    | "opacity" => true
    | "paint-order" => true
    | "vector-effect" => true
    | "marker" => true
    | "marker-start" => true
    | "marker-mid" => true
    | "marker-end" => true
    | "clip-path" => true
    | "clip-rule" => true
    | "mask" => true
    | "filter" => true
    | "color" => true
    | "color-interpolation" => true
    | "color-interpolation-filters" => true
    | "display" => true
    | "visibility" => true
    | "overflow" => true
    | "mix-blend-mode" => true
    | "isolation" => true
    | "font-family" => true
    | "font-size" => true
    | "font-weight" => true
    | "font-style" => true
    | "text-anchor" => true
    | "dominant-baseline" => true
    | "letter-spacing" => true
    | "white-space" => true
    | _ => false

  fun parseCommon (attrs0 : Xml.attribute list) : common =
    let
      val (bareId, attrs1) = takeBare ("id", attrs0)
      val (idOpt, attrs2) =
        case bareId of
          SOME _ => (bareId, attrs1)
        | NONE => takeXmlNsAttr ("id", attrs1)
      val (classOpt, attrs3) = takeBare ("class", attrs2)
      val classes =
        case classOpt of
          SOME s => splitWhitespace s
        | NONE => []
      val (bareLang, attrs4) = takeBare ("lang", attrs3)
      val (xmlLang, attrs5) = takeXmlNsAttr ("lang", attrs4)
      val langOpt =
        case bareLang of
          SOME _ => bareLang
        | NONE => xmlLang
      val (tabindexOpt, attrs6) = takeBareParsed ("tabindex", parseSignedInt, attrs5)
      val (transformStrOpt, attrs7) = takeBare ("transform", attrs6)
      val transform =
        case transformStrOpt of
          SOME s => parseTransformStrict s
        | NONE => []
      val (styleStrOpt, attrs8) = takeBare ("style", attrs7)
      val inlineStyle =
        case styleStrOpt of
          SOME s => CssSyntax.parseDeclarations s
        | NONE => []
      val (ariaLabelOpt, attrs9) = takeBare ("aria-label", attrs8)
      val (roleOpt, attrs10) = takeBare ("role", attrs9)

      fun partition ([], presRev, dataRev, extraRev) =
            (List.rev presRev, List.rev dataRev, List.rev extraRev)
        | partition (a :: rest, presRev, dataRev, extraRev) =
            let val lname = #localName (#name a)
            in
              if #uri (#name a) = NONE andalso String.isPrefix "data-" lname
                 andalso String.size lname > 5
              then
                let val key = String.extract (lname, 5, NONE)
                in partition (rest, presRev, (key, #value a) :: dataRev, extraRev) end
              else if #uri (#name a) = NONE andalso isPresentationAttr lname then
                let
                  val d : CssSyntax.declaration = {
                    name = lname,
                    value = CssSyntax.parseComponentValues (#value a),
                    important = false
                  }
                in
                  partition (rest, d :: presRev, dataRev, extraRev)
                end
              else
                partition (rest, presRev, dataRev, a :: extraRev)
            end

      val (presDecls, dataAttrs, extraAttrs) = partition (attrs10, [], [], [])
    in
      {
        id = idOpt,
        classes = classes,
        lang = langOpt,
        tabindex = tabindexOpt,
        transform = transform,
        style = SvgStyle.fromDeclarations presDecls,
        inlineStyle = inlineStyle,
        ariaLabel = ariaLabelOpt,
        role = roleOpt,
        dataAttrs = dataAttrs,
        extraAttrs = extraAttrs
      }
    end

  (* ---- XML -> Svg DOM lifting ---- *)

  fun isSvgElem (allowUnns : bool) (e : Xml.element) : bool =
    case #uri (#name e) of
      SOME u => u = svgNamespace
    | NONE => allowUnns

  fun collectElementText (children : Xml.node list) : string =
    let
      fun go ([], acc) = String.concat (List.rev acc)
        | go (Xml.Text s :: rest, acc) = go (rest, s :: acc)
        | go (_ :: rest, acc) = go (rest, acc)
    in
      go (children, [])
    end

  fun parseStop (e : Xml.element) : gradient_stop =
    let
      val attrs0 = #attributes e
      val (offOpt, attrs1) = takeBareParsed ("offset", parseOffset, attrs0)
      val (colOpt, attrs2) = takeBareParsed ("stop-color", Color.parse, attrs1)
      val (opOpt, attrs3) = takeBareParsed ("stop-opacity", parseAlpha, attrs2)
    in
      {
        offset = Option.getOpt (offOpt, 0.0),
        color = colOpt,
        opacity = opOpt,
        common = parseCommon attrs3
      }
    end

  fun parseStops (allowUnns : bool) (children : Xml.node list) : gradient_stop list =
    let
      fun go ([], acc) = List.rev acc
        | go (Xml.Element e :: rest, acc) =
            if isSvgElem allowUnns e andalso #localName (#name e) = "stop" then
              go (rest, parseStop e :: acc)
            else
              go (rest, acc)
        | go (_ :: rest, acc) = go (rest, acc)
    in
      go (children, [])
    end

  fun childElements (children : Xml.node list) : Xml.element list =
    let
      fun go ([], acc) = List.rev acc
        | go (Xml.Element e :: rest, acc) = go (rest, e :: acc)
        | go (_ :: rest, acc) = go (rest, acc)
    in
      go (children, [])
    end

  fun firstChildElement (children : Xml.node list) : Xml.element option =
    case children of
      [] => NONE
    | Xml.Element e :: _ => SOME e
    | _ :: rest => firstChildElement rest

  fun parseFilterPrimitive (allowUnns : bool) (e : Xml.element) : filter_primitive =
    if not (isSvgElem allowUnns e) then FeRaw e
    else
      let
        val lname = #localName (#name e)
        val attrs0 = #attributes e
        val ch = #children e
      in
        case lname of
          "feBlend" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (in2, a2) = takeBare ("in2", a1)
              val (modeOpt, a3) = takeBare ("mode", a2)
              val (res, a4) = takeBare ("result", a3)
            in
              FeBlend {
                in1 = in1, in2 = in2, mode = Option.getOpt (modeOpt, "normal"),
                result = res, common = parseCommon a4
              }
            end
        | "feColorMatrix" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (mTypeOpt, a2) = takeBare ("type", a1)
              val (valsOpt, a3) = takeBareParsed ("values", SvgNum.parseList, a2)
              val (res, a4) = takeBare ("result", a3)
            in
              FeColorMatrix {
                in1 = in1, matrixType = Option.getOpt (mTypeOpt, "matrix"),
                values = Option.getOpt (valsOpt, []),
                result = res, common = parseCommon a4
              }
            end
        | "feComponentTransfer" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (res, a2) = takeBare ("result", a1)
            in
              FeComponentTransfer {
                in1 = in1, funcs = childElements ch,
                result = res, common = parseCommon a2
              }
            end
        | "feComposite" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (in2, a2) = takeBare ("in2", a1)
              val (opOpt, a3) = takeBare ("operator", a2)
              val (k1Opt, a4) = takeBareParsed ("k1", SvgNum.parse, a3)
              val (k2Opt, a5) = takeBareParsed ("k2", SvgNum.parse, a4)
              val (k3Opt, a6) = takeBareParsed ("k3", SvgNum.parse, a5)
              val (k4Opt, a7) = takeBareParsed ("k4", SvgNum.parse, a6)
              val (res, a8) = takeBare ("result", a7)
              val kOpt =
                if isSome k1Opt orelse isSome k2Opt orelse isSome k3Opt orelse isSome k4Opt then
                  SOME (Option.getOpt (k1Opt, 0.0), Option.getOpt (k2Opt, 0.0),
                        Option.getOpt (k3Opt, 0.0), Option.getOpt (k4Opt, 0.0))
                else NONE
            in
              FeComposite {
                in1 = in1, in2 = in2, operator = Option.getOpt (opOpt, "over"),
                k = kOpt, result = res, common = parseCommon a8
              }
            end
        | "feConvolveMatrix" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (ordOpt, a2) = takeBareParsed ("order", parseOrder, a1)
              val (kernOpt, a3) = takeBareParsed ("kernelMatrix", SvgNum.parseList, a2)
              val (res, a4) = takeBare ("result", a3)
            in
              FeConvolveMatrix {
                in1 = in1, order = Option.getOpt (ordOpt, (3, 3)),
                kernel = Option.getOpt (kernOpt, []),
                result = res, common = parseCommon a4
              }
            end
        | "feDiffuseLighting" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (ss, a2) = takeBareParsed ("surfaceScale", SvgNum.parse, a1)
              val (dc, a3) = takeBareParsed ("diffuseConstant", SvgNum.parse, a2)
              val (res, a4) = takeBare ("result", a3)
            in
              FeDiffuseLighting {
                in1 = in1, surfaceScale = ss, diffuseConstant = dc,
                light = firstChildElement ch, result = res, common = parseCommon a4
              }
            end
        | "feDisplacementMap" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (in2, a2) = takeBare ("in2", a1)
              val (sc, a3) = takeBareParsed ("scale", SvgNum.parse, a2)
              val (xc, a4) = takeBare ("xChannelSelector", a3)
              val (yc, a5) = takeBare ("yChannelSelector", a4)
              val (res, a6) = takeBare ("result", a5)
            in
              FeDisplacementMap {
                in1 = in1, in2 = in2, scale = sc, xChannel = xc, yChannel = yc,
                result = res, common = parseCommon a6
              }
            end
        | "feDropShadow" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (dx, a2) = takeBareParsed ("dx", SvgNum.parse, a1)
              val (dy, a3) = takeBareParsed ("dy", SvgNum.parse, a2)
              val (sdOpt, a4) = takeBareParsed ("stdDeviation", parseNumOptNum, a3)
              val (fc, a5) = takeBareParsed ("flood-color", Color.parse, a4)
              val (fo, a6) = takeBareParsed ("flood-opacity", parseAlpha, a5)
              val (res, a7) = takeBare ("result", a6)
            in
              FeDropShadow {
                in1 = in1, dx = dx, dy = dy,
                stdDeviation = Option.getOpt (sdOpt, (2.0, NONE)),
                floodColor = fc, floodOpacity = fo,
                result = res, common = parseCommon a7
              }
            end
        | "feFlood" =>
            let
              val (fc, a1) = takeBareParsed ("flood-color", Color.parse, attrs0)
              val (fo, a2) = takeBareParsed ("flood-opacity", parseAlpha, a1)
              val (res, a3) = takeBare ("result", a2)
            in
              FeFlood {floodColor = fc, floodOpacity = fo, result = res, common = parseCommon a3}
            end
        | "feGaussianBlur" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (sdOpt, a2) = takeBareParsed ("stdDeviation", parseNumOptNum, a1)
              val (em, a3) = takeBare ("edgeMode", a2)
              val (res, a4) = takeBare ("result", a3)
            in
              FeGaussianBlur {
                in1 = in1, stdDeviation = Option.getOpt (sdOpt, (0.0, NONE)),
                edgeMode = em, result = res, common = parseCommon a4
              }
            end
        | "feImage" =>
            let
              val (href, a1) = takeHref attrs0
              val (par, a2) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a1)
              val (res, a3) = takeBare ("result", a2)
            in
              FeImage {href = href, preserveAspectRatio = par, result = res, common = parseCommon a3}
            end
        | "feMerge" =>
            let
              val (res, a1) = takeBare ("result", attrs0)
              fun extractNodes ([], acc) = List.rev acc
                | extractNodes (Xml.Element ce :: rest, acc) =
                    if isSvgElem allowUnns ce andalso #localName (#name ce) = "feMergeNode" then
                      let val (inOpt, _) = takeBare ("in", #attributes ce)
                      in
                        case inOpt of
                          SOME s => extractNodes (rest, s :: acc)
                        | NONE => extractNodes (rest, "" :: acc)
                      end
                    else
                      extractNodes (rest, acc)
                | extractNodes (_ :: rest, acc) = extractNodes (rest, acc)
            in
              FeMerge {nodes = extractNodes (ch, []), result = res, common = parseCommon a1}
            end
        | "feMorphology" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (opOpt, a2) = takeBare ("operator", a1)
              val (radOpt, a3) = takeBareParsed ("radius", parseNumOptNum, a2)
              val (res, a4) = takeBare ("result", a3)
            in
              FeMorphology {
                in1 = in1, operator = Option.getOpt (opOpt, "erode"),
                radius = Option.getOpt (radOpt, (0.0, NONE)),
                result = res, common = parseCommon a4
              }
            end
        | "feOffset" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (dx, a2) = takeBareParsed ("dx", SvgNum.parse, a1)
              val (dy, a3) = takeBareParsed ("dy", SvgNum.parse, a2)
              val (res, a4) = takeBare ("result", a3)
            in
              FeOffset {in1 = in1, dx = dx, dy = dy, result = res, common = parseCommon a4}
            end
        | "feSpecularLighting" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (ss, a2) = takeBareParsed ("surfaceScale", SvgNum.parse, a1)
              val (sc, a3) = takeBareParsed ("specularConstant", SvgNum.parse, a2)
              val (se, a4) = takeBareParsed ("specularExponent", SvgNum.parse, a3)
              val (res, a5) = takeBare ("result", a4)
            in
              FeSpecularLighting {
                in1 = in1, surfaceScale = ss, specularConstant = sc,
                specularExponent = se, light = firstChildElement ch,
                result = res, common = parseCommon a5
              }
            end
        | "feTile" =>
            let
              val (in1, a1) = takeBare ("in", attrs0)
              val (res, a2) = takeBare ("result", a1)
            in
              FeTile {in1 = in1, result = res, common = parseCommon a2}
            end
        | "feTurbulence" =>
            let
              val (bfOpt, a1) = takeBareParsed ("baseFrequency", parseNumOptNum, attrs0)
              val (oct, a2) = takeBareParsed ("numOctaves", parseSignedInt, a1)
              val (sd, a3) = takeBareParsed ("seed", SvgNum.parse, a2)
              val (tt, a4) = takeBare ("type", a3)
              val (res, a5) = takeBare ("result", a4)
            in
              FeTurbulence {
                baseFrequency = Option.getOpt (bfOpt, (0.0, NONE)),
                numOctaves = oct, seed = sd, turbType = tt,
                result = res, common = parseCommon a5
              }
            end
        | _ => FeRaw e
      end

  fun parseFilterPrimitives (allowUnns : bool) (children : Xml.node list) : filter_primitive list =
    let
      fun go ([], acc) = List.rev acc
        | go (Xml.Element e :: rest, acc) = go (rest, parseFilterPrimitive allowUnns e :: acc)
        | go (_ :: rest, acc) = go (rest, acc)
    in
      go (children, [])
    end

  fun parseAnimation (kind : animation_kind, e : Xml.element) : animation =
    let
      val attrs0 = #attributes e
      val (attrName, a1) = takeBare ("attributeName", attrs0)
      val (fromVal, a2) = takeBare ("from", a1)
      val (toVal, a3) = takeBare ("to", a2)
      val (values, a4) = takeBare ("values", a3)
      val (dur, a5) = takeBare ("dur", a4)
      val (beginSpec, a6) = takeBare ("begin", a5)
      val (repeatCount, a7) = takeBare ("repeatCount", a6)
      val (fillMode, a8) = takeBare ("fill", a7)
      val extraElem : Xml.element = {
        name = #name e,
        namespaces = #namespaces e,
        attributes = a8,
        children = #children e
      }
    in
      {
        kind = kind,
        attributeName = attrName,
        fromVal = fromVal,
        toVal = toVal,
        values = values,
        dur = dur,
        beginSpec = beginSpec,
        repeatCount = repeatCount,
        fillMode = fillMode,
        extraXml = extraElem
      }
    end

  datatype text_parse_step =
      TextParseLeaf of text_child
    | TextParseContainer of (text_child list -> text_child) * Xml.node list

  fun parseTextChildStep (allowUnns : bool) (n : Xml.node) : text_parse_step =
    case n of
      Xml.Text s => TextParseLeaf (TextChars s)
    | Xml.Element e =>
        if not (isSvgElem allowUnns e) then TextParseLeaf (TextRaw n)
        else
          let
            val lname = #localName (#name e)
            val attrs0 = #attributes e
            val ch = #children e
          in
            case lname of
              "tspan" =>
                let
                  val (xOpt, a1) = takeBare ("x", attrs0)
                  val (yOpt, a2) = takeBare ("y", a1)
                  val (dxOpt, a3) = takeBare ("dx", a2)
                  val (dyOpt, a4) = takeBare ("dy", a3)
                  val (rotOpt, a5) = takeBareParsed ("rotate", SvgNum.parseList, a4)
                  val x = Option.getOpt (Option.map parseLengthList xOpt, [])
                  val y = Option.getOpt (Option.map parseLengthList yOpt, [])
                  val dx = Option.getOpt (Option.map parseLengthList dxOpt, [])
                  val dy = Option.getOpt (Option.map parseLengthList dyOpt, [])
                  val rot = Option.getOpt (rotOpt, [])
                  val com = parseCommon a5
                in
                  TextParseContainer (fn kids =>
                    TSpan {
                      x = x, y = y, dx = dx, dy = dy, rotate = rot,
                      common = com, children = kids
                    }, ch)
                end
            | "textPath" =>
                let
                  val (href, a1) = takeHref attrs0
                  val (pathStr, a2) = takeBare ("path", a1)
                  val pathOpt = Option.map parsePathStrict pathStr
                  val (startOff, a3) = takeBareParsed ("startOffset", parseSvgLength, a2)
                  val (side, a4) = takeBare ("side", a3)
                  val com = parseCommon a4
                in
                  TextParseContainer (fn kids =>
                    TextPath {
                      href = href, path = pathOpt, startOffset = startOff,
                      side = side, common = com, children = kids
                    }, ch)
                end
            | "a" =>
                let
                  val (href, a1) = takeHref attrs0
                  val (target, a2) = takeBare ("target", a1)
                  val com = parseCommon a2
                in
                  TextParseContainer (fn kids =>
                    TextAnchor {
                      href = href, target = target, common = com, children = kids
                    }, ch)
                end
            | _ => TextParseLeaf (TextRaw n)
          end
    | _ => TextParseLeaf (TextRaw n)

  fun parseTextChildren (allowUnns : bool) (rootNodes : Xml.node list) : text_child list =
    let
      fun step (pending : Xml.node list, accRev : text_child list,
                stack : ((text_child list -> text_child) * Xml.node list * text_child list) list)
          : text_child list =
        case pending of
          [] =>
            let val built = List.rev accRev
            in
              case stack of
                [] => built
              | (finish, parentRest, parentAccRev) :: stackRest =>
                  step (parentRest, finish built :: parentAccRev, stackRest)
            end
        | n :: rest =>
            (case parseTextChildStep allowUnns n of
               TextParseLeaf tc => step (rest, tc :: accRev, stack)
             | TextParseContainer (finish, ch) =>
                 step (ch, [], (finish, rest, accRev) :: stack))
    in
      step (rootNodes, [], [])
    end

  datatype parse_step =
      ParseLeaf of node
    | ParseContainer of (node list -> node) * Xml.node list

  fun parseElementStep (allowUnns : bool) (e : Xml.element) : parse_step =
    if not (isSvgElem allowUnns e) then ParseLeaf (RawElement e)
    else
      let
        val lname = #localName (#name e)
        val attrs0 = #attributes e
        val ch = #children e
      in
        case lname of
          "svg" =>
            let
              val (x, a1) = takeBareParsed ("x", parseSvgLength, attrs0)
              val (y, a2) = takeBareParsed ("y", parseSvgLength, a1)
              val (w, a3) = takeBareParsed ("width", parseSvgLength, a2)
              val (h, a4) = takeBareParsed ("height", parseSvgLength, a3)
              val (vb, a5) = takeBareParsed ("viewBox", parseViewBox, a4)
              val (par, a6) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a5)
              val com = parseCommon a6
            in
              ParseContainer (fn kids =>
                SvgEl {
                  x = x, y = y, width = w, height = h,
                  viewBox = vb, preserveAspectRatio = par,
                  common = com, children = kids
                }, ch)
            end
        | "g" =>
            let val com = parseCommon attrs0
            in ParseContainer (fn kids => Group {common = com, children = kids}, ch) end
        | "defs" =>
            let val com = parseCommon attrs0
            in ParseContainer (fn kids => Defs {common = com, children = kids}, ch) end
        | "symbol" =>
            let
              val (vb, a1) = takeBareParsed ("viewBox", parseViewBox, attrs0)
              val (par, a2) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a1)
              val (rx, a3) = takeBareParsed ("refX", parseRefCoord, a2)
              val (ry, a4) = takeBareParsed ("refY", parseRefCoord, a3)
              val (w, a5) = takeBareParsed ("width", parseSvgLength, a4)
              val (h, a6) = takeBareParsed ("height", parseSvgLength, a5)
              val com = parseCommon a6
            in
              ParseContainer (fn kids =>
                Symbol {
                  viewBox = vb, preserveAspectRatio = par,
                  refX = rx, refY = ry, width = w, height = h,
                  common = com, children = kids
                }, ch)
            end
        | "use" =>
            let
              val (hrefOpt, a1) = takeHref attrs0
              val (x, a2) = takeBareParsed ("x", parseSvgLength, a1)
              val (y, a3) = takeBareParsed ("y", parseSvgLength, a2)
              val (w, a4) = takeBareParsed ("width", parseSvgLength, a3)
              val (h, a5) = takeBareParsed ("height", parseSvgLength, a4)
            in
              ParseLeaf (Use {
                href = Option.getOpt (hrefOpt, ""),
                x = x, y = y, width = w, height = h,
                common = parseCommon a5
              })
            end
        | "switch" =>
            let val com = parseCommon attrs0
            in ParseContainer (fn kids => Switch {common = com, children = kids}, ch) end
        | "a" =>
            let
              val (href, a1) = takeHref attrs0
              val (target, a2) = takeBare ("target", a1)
              val (download, a3) = takeBare ("download", a2)
              val (rel, a4) = takeBare ("rel", a3)
              val com = parseCommon a4
            in
              ParseContainer (fn kids =>
                Anchor {
                  href = href, target = target, download = download, rel = rel,
                  common = com, children = kids
                }, ch)
            end
        | "rect" =>
            let
              val (x, a1) = takeBareParsed ("x", parseSvgLength, attrs0)
              val (y, a2) = takeBareParsed ("y", parseSvgLength, a1)
              val (wOpt, a3) = takeBareParsed ("width", parseSvgLength, a2)
              val (hOpt, a4) = takeBareParsed ("height", parseSvgLength, a3)
              val (rx, a5) = takeBareParsed ("rx", parseSvgLength, a4)
              val (ry, a6) = takeBareParsed ("ry", parseSvgLength, a5)
              val sh = Rect {
                x = x, y = y,
                width = Option.getOpt (wOpt, CssValue.ZeroLen),
                height = Option.getOpt (hOpt, CssValue.ZeroLen),
                rx = rx, ry = ry
              }
              val com = parseCommon a6
            in
              ParseContainer (fn kids => Shape {shape = sh, common = com, children = kids}, ch)
            end
        | "circle" =>
            let
              val (cx, a1) = takeBareParsed ("cx", parseSvgLength, attrs0)
              val (cy, a2) = takeBareParsed ("cy", parseSvgLength, a1)
              val (rOpt, a3) = takeBareParsed ("r", parseSvgLength, a2)
              val sh = Circle {cx = cx, cy = cy, r = Option.getOpt (rOpt, CssValue.ZeroLen)}
              val com = parseCommon a3
            in
              ParseContainer (fn kids => Shape {shape = sh, common = com, children = kids}, ch)
            end
        | "ellipse" =>
            let
              val (cx, a1) = takeBareParsed ("cx", parseSvgLength, attrs0)
              val (cy, a2) = takeBareParsed ("cy", parseSvgLength, a1)
              val (rxOpt, a3) = takeBareParsed ("rx", parseSvgLength, a2)
              val (ryOpt, a4) = takeBareParsed ("ry", parseSvgLength, a3)
              val sh = Ellipse {
                cx = cx, cy = cy,
                rx = Option.getOpt (rxOpt, CssValue.ZeroLen),
                ry = Option.getOpt (ryOpt, CssValue.ZeroLen)
              }
              val com = parseCommon a4
            in
              ParseContainer (fn kids => Shape {shape = sh, common = com, children = kids}, ch)
            end
        | "line" =>
            let
              val (x1, a1) = takeBareParsed ("x1", parseSvgLength, attrs0)
              val (y1, a2) = takeBareParsed ("y1", parseSvgLength, a1)
              val (x2, a3) = takeBareParsed ("x2", parseSvgLength, a2)
              val (y2, a4) = takeBareParsed ("y2", parseSvgLength, a3)
              val sh = Line {x1 = x1, y1 = y1, x2 = x2, y2 = y2}
              val com = parseCommon a4
            in
              ParseContainer (fn kids => Shape {shape = sh, common = com, children = kids}, ch)
            end
        | "polyline" =>
            let
              val (ptsOpt, a1) = takeBareParsed ("points", SvgNum.parsePointList, attrs0)
              val sh = Polyline (Option.getOpt (ptsOpt, []))
              val com = parseCommon a1
            in
              ParseContainer (fn kids => Shape {shape = sh, common = com, children = kids}, ch)
            end
        | "polygon" =>
            let
              val (ptsOpt, a1) = takeBareParsed ("points", SvgNum.parsePointList, attrs0)
              val sh = Polygon (Option.getOpt (ptsOpt, []))
              val com = parseCommon a1
            in
              ParseContainer (fn kids => Shape {shape = sh, common = com, children = kids}, ch)
            end
        | "path" =>
            let
              val (dStrOpt, a1) = takeBare ("d", attrs0)
              val d =
                case dStrOpt of
                  SOME s => parsePathStrict s
                | NONE => []
              val (pl, a2) = takeBareParsed ("pathLength", SvgNum.parse, a1)
              val sh = Path {d = d, pathLength = pl}
              val com = parseCommon a2
            in
              ParseContainer (fn kids => Shape {shape = sh, common = com, children = kids}, ch)
            end
        | "text" =>
            let
              val (xOpt, a1) = takeBare ("x", attrs0)
              val (yOpt, a2) = takeBare ("y", a1)
              val (dxOpt, a3) = takeBare ("dx", a2)
              val (dyOpt, a4) = takeBare ("dy", a3)
              val (rotOpt, a5) = takeBareParsed ("rotate", SvgNum.parseList, a4)
              val (tlOpt, a6) = takeBareParsed ("textLength", parseSvgLength, a5)
            in
              ParseLeaf (Text {
                x = Option.getOpt (Option.map parseLengthList xOpt, []),
                y = Option.getOpt (Option.map parseLengthList yOpt, []),
                dx = Option.getOpt (Option.map parseLengthList dxOpt, []),
                dy = Option.getOpt (Option.map parseLengthList dyOpt, []),
                rotate = Option.getOpt (rotOpt, []),
                textLength = tlOpt,
                common = parseCommon a6,
                children = parseTextChildren allowUnns ch
              })
            end
        | "image" =>
            let
              val (href, a1) = takeHref attrs0
              val (x, a2) = takeBareParsed ("x", parseSvgLength, a1)
              val (y, a3) = takeBareParsed ("y", parseSvgLength, a2)
              val (w, a4) = takeBareParsed ("width", parseSvgLength, a3)
              val (h, a5) = takeBareParsed ("height", parseSvgLength, a4)
              val (par, a6) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a5)
            in
              ParseLeaf (Image {
                href = href, x = x, y = y, width = w, height = h,
                preserveAspectRatio = par, common = parseCommon a6
              })
            end
        | "foreignObject" =>
            let
              val (x, a1) = takeBareParsed ("x", parseSvgLength, attrs0)
              val (y, a2) = takeBareParsed ("y", parseSvgLength, a1)
              val (w, a3) = takeBareParsed ("width", parseSvgLength, a2)
              val (h, a4) = takeBareParsed ("height", parseSvgLength, a3)
            in
              ParseLeaf (ForeignObject {
                x = x, y = y, width = w, height = h,
                common = parseCommon a4,
                xmlChildren = ch
              })
            end
        | "linearGradient" =>
            let
              val (x1, a1) = takeBareParsed ("x1", parseSvgLength, attrs0)
              val (y1, a2) = takeBareParsed ("y1", parseSvgLength, a1)
              val (x2, a3) = takeBareParsed ("x2", parseSvgLength, a2)
              val (y2, a4) = takeBareParsed ("y2", parseSvgLength, a3)
              val (gu, a5) = takeBareParsed ("gradientUnits", parseCoordUnits, a4)
              val (gtStr, a6) = takeBare ("gradientTransform", a5)
              val gt = Option.getOpt (Option.map parseTransformStrict gtStr, [])
              val (sm, a7) = takeBareParsed ("spreadMethod", parseSpreadMethod, a6)
              val (href, a8) = takeHref a7
            in
              ParseLeaf (LinearGradient {
                x1 = x1, y1 = y1, x2 = x2, y2 = y2,
                gradientUnits = gu, gradientTransform = gt,
                spreadMethod = sm, href = href,
                common = parseCommon a8,
                stops = parseStops allowUnns ch
              })
            end
        | "radialGradient" =>
            let
              val (cx, a1) = takeBareParsed ("cx", parseSvgLength, attrs0)
              val (cy, a2) = takeBareParsed ("cy", parseSvgLength, a1)
              val (r, a3) = takeBareParsed ("r", parseSvgLength, a2)
              val (fx, a4) = takeBareParsed ("fx", parseSvgLength, a3)
              val (fy, a5) = takeBareParsed ("fy", parseSvgLength, a4)
              val (fr, a6) = takeBareParsed ("fr", parseSvgLength, a5)
              val (gu, a7) = takeBareParsed ("gradientUnits", parseCoordUnits, a6)
              val (gtStr, a8) = takeBare ("gradientTransform", a7)
              val gt = Option.getOpt (Option.map parseTransformStrict gtStr, [])
              val (sm, a9) = takeBareParsed ("spreadMethod", parseSpreadMethod, a8)
              val (href, a10) = takeHref a9
            in
              ParseLeaf (RadialGradient {
                cx = cx, cy = cy, r = r, fx = fx, fy = fy, fr = fr,
                gradientUnits = gu, gradientTransform = gt,
                spreadMethod = sm, href = href,
                common = parseCommon a10,
                stops = parseStops allowUnns ch
              })
            end
        | "pattern" =>
            let
              val (x, a1) = takeBareParsed ("x", parseSvgLength, attrs0)
              val (y, a2) = takeBareParsed ("y", parseSvgLength, a1)
              val (w, a3) = takeBareParsed ("width", parseSvgLength, a2)
              val (h, a4) = takeBareParsed ("height", parseSvgLength, a3)
              val (vb, a5) = takeBareParsed ("viewBox", parseViewBox, a4)
              val (par, a6) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a5)
              val (pu, a7) = takeBareParsed ("patternUnits", parseCoordUnits, a6)
              val (pcu, a8) = takeBareParsed ("patternContentUnits", parseCoordUnits, a7)
              val (ptStr, a9) = takeBare ("patternTransform", a8)
              val pt = Option.getOpt (Option.map parseTransformStrict ptStr, [])
              val (href, a10) = takeHref a9
              val com = parseCommon a10
            in
              ParseContainer (fn kids =>
                Pattern {
                  x = x, y = y, width = w, height = h,
                  viewBox = vb, preserveAspectRatio = par,
                  patternUnits = pu, patternContentUnits = pcu,
                  patternTransform = pt, href = href,
                  common = com, children = kids
                }, ch)
            end
        | "clipPath" =>
            let
              val (cpu, a1) = takeBareParsed ("clipPathUnits", parseCoordUnits, attrs0)
              val com = parseCommon a1
            in
              ParseContainer (fn kids =>
                ClipPath {clipPathUnits = cpu, common = com, children = kids}, ch)
            end
        | "mask" =>
            let
              val (x, a1) = takeBareParsed ("x", parseSvgLength, attrs0)
              val (y, a2) = takeBareParsed ("y", parseSvgLength, a1)
              val (w, a3) = takeBareParsed ("width", parseSvgLength, a2)
              val (h, a4) = takeBareParsed ("height", parseSvgLength, a3)
              val (mu, a5) = takeBareParsed ("maskUnits", parseCoordUnits, a4)
              val (mcu, a6) = takeBareParsed ("maskContentUnits", parseCoordUnits, a5)
              val (mt, a7) = takeBareParsed ("mask-type", parseMaskType, a6)
              val com = parseCommon a7
            in
              ParseContainer (fn kids =>
                Mask {
                  x = x, y = y, width = w, height = h,
                  maskUnits = mu, maskContentUnits = mcu, maskType = mt,
                  common = com, children = kids
                }, ch)
            end
        | "marker" =>
            let
              val (vb, a1) = takeBareParsed ("viewBox", parseViewBox, attrs0)
              val (par, a2) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a1)
              val (rx, a3) = takeBareParsed ("refX", parseRefCoord, a2)
              val (ry, a4) = takeBareParsed ("refY", parseRefCoord, a3)
              val (mw, a5) = takeBareParsed ("markerWidth", parseSvgLength, a4)
              val (mh, a6) = takeBareParsed ("markerHeight", parseSvgLength, a5)
              val (mu, a7) = takeBare ("markerUnits", a6)
              val (ori, a8) = takeBareParsed ("orient", parseMarkerOrient, a7)
              val com = parseCommon a8
            in
              ParseContainer (fn kids =>
                Marker {
                  viewBox = vb, preserveAspectRatio = par,
                  refX = rx, refY = ry,
                  markerWidth = mw, markerHeight = mh,
                  markerUnits = mu, orient = ori,
                  common = com, children = kids
                }, ch)
            end
        | "filter" =>
            let
              val (x, a1) = takeBareParsed ("x", parseSvgLength, attrs0)
              val (y, a2) = takeBareParsed ("y", parseSvgLength, a1)
              val (w, a3) = takeBareParsed ("width", parseSvgLength, a2)
              val (h, a4) = takeBareParsed ("height", parseSvgLength, a3)
              val (fu, a5) = takeBareParsed ("filterUnits", parseCoordUnits, a4)
              val (pu, a6) = takeBareParsed ("primitiveUnits", parseCoordUnits, a5)
            in
              ParseLeaf (Filter {
                x = x, y = y, width = w, height = h,
                filterUnits = fu, primitiveUnits = pu,
                common = parseCommon a6,
                primitives = parseFilterPrimitives allowUnns ch
              })
            end
        | "style" =>
            let
              val (media, a1) = takeBare ("media", attrs0)
              val (cssType, a2) = takeBare ("type", a1)
              val rawText = collectElementText ch
            in
              ParseLeaf (StyleSheet {
                media = media,
                cssType = cssType,
                rawText = rawText,
                sheet = CssSheet.parse rawText,
                common = parseCommon a2
              })
            end
        | "title" =>
            ParseLeaf (Title {text = collectElementText ch, common = parseCommon attrs0})
        | "desc" =>
            ParseLeaf (Desc {text = collectElementText ch, common = parseCommon attrs0})
        | "metadata" =>
            ParseLeaf (Metadata {xmlChildren = ch, common = parseCommon attrs0})
        | "view" =>
            let
              val (vb, a1) = takeBareParsed ("viewBox", parseViewBox, attrs0)
              val (par, a2) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a1)
            in
              ParseLeaf (View {viewBox = vb, preserveAspectRatio = par, common = parseCommon a2})
            end
        | "animate" => ParseLeaf (Anim (parseAnimation (Animate, e)))
        | "set" => ParseLeaf (Anim (parseAnimation (SetAnim, e)))
        | "animateMotion" => ParseLeaf (Anim (parseAnimation (AnimateMotion, e)))
        | "animateTransform" => ParseLeaf (Anim (parseAnimation (AnimateTransform, e)))
        | "animateColor" => ParseLeaf (Anim (parseAnimation (AnimateColor, e)))
        | _ => ParseLeaf (RawElement e)
      end

  fun parseChildNodes (allowUnns : bool) (rootNodes : Xml.node list) : node list =
    let
      fun step (pending : Xml.node list, accRev : node list,
                stack : ((node list -> node) * Xml.node list * node list) list) : node list =
        case pending of
          [] =>
            let val built = List.rev accRev
            in
              case stack of
                [] => built
              | (finish, parentRest, parentAccRev) :: stackRest =>
                  step (parentRest, finish built :: parentAccRev, stackRest)
            end
        | Xml.Element e :: rest =>
            (case parseElementStep allowUnns e of
               ParseLeaf nd => step (rest, nd :: accRev, stack)
             | ParseContainer (finish, ch) =>
                 step (ch, [], (finish, rest, accRev) :: stack))
        | Xml.Comment s :: rest => step (rest, Comment s :: accRev, stack)
        | Xml.PI p :: rest => step (rest, PI p :: accRev, stack)
        | Xml.Text _ :: rest => step (rest, accRev, stack)
        | Xml.UnexpandedEntity _ :: rest => step (rest, accRev, stack)
    in
      step (rootNodes, [], [])
    end

  fun fromXml (pcfg : parse_config) (xmlDoc : Xml.document) : document =
    let
      val rootEl = #root xmlDoc
      val rootName = #name rootEl
      val allowUnns = (#profile pcfg = Auto)
      val rootUriOk =
        case #uri rootName of
          SOME u => u = svgNamespace
        | NONE => allowUnns
      val () =
        if #localName rootName <> "svg" orelse not rootUriOk then
          raise SvgError {
            code = "SVG-NOT-ROOT",
            message = "expected root <svg> element in SVG namespace, found <"
                      ^ XmlName.qualifiedName rootName ^ ">"
          }
        else ()
      val childAllowUnns =
        case #uri rootName of
          SOME _ => false
        | NONE => true
      val attrs0 = #attributes rootEl
      val (verOpt, a1) = takeBare ("version", attrs0)
      val (w, a2) = takeBareParsed ("width", parseSvgLength, a1)
      val (h, a3) = takeBareParsed ("height", parseSvgLength, a2)
      val (vb, a4) = takeBareParsed ("viewBox", parseViewBox, a3)
      val (par, a5) = takeBareParsed ("preserveAspectRatio", parsePreserveAspectRatio, a4)
      val detectedProfile =
        case #profile pcfg of
          Svg1_1 => Svg1_1
        | Svg2 => Svg2
        | Auto =>
            (case verOpt of
               SOME v =>
                 let val tv = trimAscii v
                 in
                   if tv = "1.1" orelse tv = "1.0" then Svg1_1
                   else Svg2
                 end
             | NONE => Svg2)
      val baseUriOpt =
        case #baseUri xmlDoc of
          NONE => NONE
        | SOME u => (SOME (Uri.parse (Uri.Rfc3987, u)) handle Uri.InvalidUri _ => NONE)
    in
      {
        profile = detectedProfile,
        baseUri = baseUriOpt,
        prolog = #prolog xmlDoc,
        root = {
          width = w,
          height = h,
          viewBox = vb,
          preserveAspectRatio = par,
          namespaces = #namespaces rootEl,
          common = parseCommon a5,
          children = parseChildNodes childAllowUnns (#children rootEl)
        },
        epilog = #epilog xmlDoc
      }
    end

  fun parseWith (pcfg : parse_config) (s : string) : document =
    let
      val xmlDoc =
        Xml.parseWith (#xmlConfig pcfg) s
        handle XmlPos.XmlError e =>
          raise SvgError {code = "SVG-XML", message = XmlPos.formatError e}
    in
      fromXml pcfg xmlDoc
    end

  fun parse (s : string) : document =
    parseWith defaultParseConfig s

  fun parseBytes (pcfg : parse_config) (bytes : Word8Vector.vector) : document =
    let
      val xmlBytes =
        if Gzip.isGzip bytes then
          if #allowSvgz pcfg then
            (Gzip.decompressWithLimit (#maxDecompressedBytes pcfg) bytes
             handle Deflate.CompressError {code, message, ...} =>
               raise SvgError {
                 code = "SVGZ-DECOMPRESS",
                 message = "failed to decompress SVGZ (" ^ code ^ "): " ^ message
               })
          else
            raise SvgError {
              code = "SVGZ-DISALLOWED",
              message = "GZIP-compressed SVGZ input is disallowed by parse_config"
            }
        else
          bytes
      val xmlDoc =
        Xml.parseBytes (#xmlConfig pcfg) xmlBytes
        handle XmlPos.XmlError e =>
          raise SvgError {code = "SVG-XML", message = XmlPos.formatError e}
    in
      fromXml pcfg xmlDoc
    end

  fun parseFile (pcfg : parse_config) (path : string) : document =
    let
      val xmlCfg' =
        case XmlConfig.sourceNameOf (#xmlConfig pcfg) of
          SOME _ => #xmlConfig pcfg
        | NONE => XmlConfig.withSourceName (SOME path) (#xmlConfig pcfg)
      val pcfg' : parse_config = {
        profile = #profile pcfg,
        xmlConfig = xmlCfg',
        allowSvgz = #allowSvgz pcfg,
        maxDecompressedBytes = #maxDecompressedBytes pcfg
      }
      val bytes =
        (case #maxDecompressedBytes pcfg' of
           NONE => FileIo.readBytes path
         | SOME lim =>
             let val cap = Int.max (0, lim)
             in
               FileIo.readBytesBounded (Int.toLarge cap, path)
               handle FileIo.FileTooLarge _ =>
                 raise SvgError {
                   code = "SVG-LIMIT",
                   message = "SVG file exceeds maxDecompressedBytes limit (" ^ Int.toString cap ^ "): " ^ path
                 }
             end)
    in
      parseBytes pcfg' bytes
    end

  (* ---- Svg DOM -> Xml.document serialization ---- *)

  fun mkBareAttr (name : string, value : string) : Xml.attribute = {
    name = {uri = NONE, localName = name, prefix = NONE},
    value = value,
    attrType = XmlDtd.CData,
    specified = true
  }

  fun mkXmlAttr (lname : string, value : string) : Xml.attribute = {
    name = {uri = SOME XmlName.xmlNamespace, localName = lname, prefix = SOME "xml"},
    value = value,
    attrType = XmlDtd.CData,
    specified = true
  }

  fun mkHrefAttr (isSvg1_1 : bool, href : string) : Xml.attribute =
    if isSvg1_1 then
      {
        name = {uri = SOME XLink.xlinkNamespace, localName = "href", prefix = SOME "xlink"},
        value = href,
        attrType = XmlDtd.CData,
        specified = true
      }
    else
      mkBareAttr ("href", href)

  fun mkSvgQName (tag : string) : XmlName.qname =
    {uri = SOME svgNamespace, localName = tag, prefix = NONE}

  fun normalizeXmlChildren (ns : Xml.node list) : Xml.node list =
    let
      fun go ([], accRev) = List.rev accRev
        | go (Xml.Text "" :: rest, accRev) = go (rest, accRev)
        | go (Xml.Text s :: rest, Xml.Text prev :: accRest) =
            go (rest, Xml.Text (prev ^ s) :: accRest)
        | go (n :: rest, accRev) = go (rest, n :: accRev)
    in
      go (ns, [])
    end

  fun mkSvgElem (tag : string, attrs : Xml.attribute list, children : Xml.node list) : Xml.element = {
    name = mkSvgQName tag,
    namespaces = [],
    attributes = attrs,
    children = normalizeXmlChildren children
  }

  fun lengthUnitName (u : CssValue.length_unit) : string =
    case u of
      CssValue.Px => "px"
    | CssValue.Pt => "pt"
    | CssValue.Pc => "pc"
    | CssValue.Mm => "mm"
    | CssValue.Cm => "cm"
    | CssValue.In => "in"
    | CssValue.Q => "q"
    | CssValue.Em => "em"
    | CssValue.Ex => "ex"
    | CssValue.Ch => "ch"
    | CssValue.Rem => "rem"
    | CssValue.Lh => "lh"
    | CssValue.Vw => "vw"
    | CssValue.Vh => "vh"
    | CssValue.Vmin => "vmin"
    | CssValue.Vmax => "vmax"
    | CssValue.Percent => "%"

  fun angleUnitName (u : CssValue.angle_unit) : string =
    case u of
      CssValue.Deg => "deg"
    | CssValue.Grad => "grad"
    | CssValue.Rad => "rad"
    | CssValue.Turn => "turn"

  fun formatCalcPrec (prec : int) (parentPrec : int) (expr : CssValue.calc_expr) : string =
    let
      val fmt = SvgNum.formatWith prec
      fun wrap (myPrec, s) = if myPrec < parentPrec then "(" ^ s ^ ")" else s
    in
      case expr of
        CssValue.CalcNum x => fmt x
      | CssValue.CalcLen (x, u) => fmt x ^ lengthUnitName u
      | CssValue.CalcAngle (x, u) => fmt x ^ angleUnitName u
      | CssValue.CalcAdd (a, b) =>
          wrap (1, formatCalcPrec prec 1 a ^ " + " ^ formatCalcPrec prec 1 b)
      | CssValue.CalcSub (a, b) =>
          wrap (1, formatCalcPrec prec 1 a ^ " - " ^ formatCalcPrec prec 2 b)
      | CssValue.CalcMul (a, b) =>
          wrap (2, formatCalcPrec prec 2 a ^ " * " ^ formatCalcPrec prec 2 b)
      | CssValue.CalcDiv (a, b) =>
          wrap (2, formatCalcPrec prec 2 a ^ " / " ^ formatCalcPrec prec 3 b)
      | CssValue.CalcMin es =>
          "min(" ^ String.concatWith ", " (List.map (formatCalcPrec prec 0) es) ^ ")"
      | CssValue.CalcMax es =>
          "max(" ^ String.concatWith ", " (List.map (formatCalcPrec prec 0) es) ^ ")"
      | CssValue.CalcClamp (lo, v, hi) =>
          "clamp(" ^ formatCalcPrec prec 0 lo ^ ", " ^ formatCalcPrec prec 0 v
          ^ ", " ^ formatCalcPrec prec 0 hi ^ ")"
    end

  fun formatSvgLength (prec : int) (len : CssValue.length) : string =
    case len of
      CssValue.ZeroLen => "0"
    | CssValue.DimLen (v, CssValue.Px) => SvgNum.formatWith prec v
    | CssValue.DimLen (v, u) => SvgNum.formatWith prec v ^ lengthUnitName u
    | CssValue.CalcLength (e as CssValue.CalcMin _) => formatCalcPrec prec 0 e
    | CssValue.CalcLength (e as CssValue.CalcMax _) => formatCalcPrec prec 0 e
    | CssValue.CalcLength (e as CssValue.CalcClamp _) => formatCalcPrec prec 0 e
    | CssValue.CalcLength expr => "calc(" ^ formatCalcPrec prec 0 expr ^ ")"

  fun formatViewBox (prec : int) ({minX, minY, width, height} : view_box) : string =
    let val f = SvgNum.formatWith prec
    in f minX ^ " " ^ f minY ^ " " ^ f width ^ " " ^ f height end

  fun alignToString (a : Geom2d.align) : string =
    case a of
      Geom2d.AlignNone => "none"
    | Geom2d.XMinYMin => "xMinYMin"
    | Geom2d.XMidYMin => "xMidYMin"
    | Geom2d.XMaxYMin => "xMaxYMin"
    | Geom2d.XMinYMid => "xMinYMid"
    | Geom2d.XMidYMid => "xMidYMid"
    | Geom2d.XMaxYMid => "xMaxYMid"
    | Geom2d.XMinYMax => "xMinYMax"
    | Geom2d.XMidYMax => "xMidYMax"
    | Geom2d.XMaxYMax => "xMaxYMax"

  fun formatPreserveAspectRatio ({align, meetOrSlice} : preserve_aspect_ratio) : string =
    case align of
      Geom2d.AlignNone => "none"
    | _ =>
        alignToString align ^ " "
        ^ (case meetOrSlice of Geom2d.Meet => "meet" | Geom2d.Slice => "slice")

  fun formatCoordUnits UserSpaceOnUse = "userSpaceOnUse"
    | formatCoordUnits ObjectBoundingBox = "objectBoundingBox"

  fun formatSpreadMethod Pad = "pad"
    | formatSpreadMethod Reflect = "reflect"
    | formatSpreadMethod Repeat = "repeat"

  fun formatMaskType MaskLuminance = "luminance"
    | formatMaskType MaskAlpha = "alpha"

  fun formatMarkerOrient (prec : int) (ori : marker_orient) : string =
    case ori of
      OrientAuto => "auto"
    | OrientAutoStartReverse => "auto-start-reverse"
    | OrientAngleDeg deg => SvgNum.formatWith prec deg

  fun formatRefCoord (prec : int) (rc : ref_coord) : string =
    case rc of
      RefLen l => formatSvgLength prec l
    | RefLeft => "left"
    | RefCenter => "center"
    | RefRight => "right"
    | RefTop => "top"
    | RefBottom => "bottom"

  fun formatNumOptNum (prec : int) ((a, bOpt) : real * real option) : string =
    case bOpt of
      NONE => SvgNum.formatWith prec a
    | SOME b => SvgNum.formatWith prec a ^ " " ^ SvgNum.formatWith prec b

  fun formatPathWithCfg (wcfg : write_config) (d : SvgPath.t) : string =
    if #compactPaths wcfg then
      SvgPath.toCompactString {precision = #precision wcfg} d
    else if #precision wcfg = SvgNum.defaultPrecision then
      SvgPath.toString d
    else
      let
        val f = SvgNum.formatWith (#precision wcfg)
        fun fp ({x, y} : Geom2d.point) = f x ^ " " ^ f y
        fun fc c =
          case c of
            SvgPath.MoveTo {rel, pt} => (if rel then "m " else "M ") ^ fp pt
          | SvgPath.LineTo {rel, pt} => (if rel then "l " else "L ") ^ fp pt
          | SvgPath.HorizTo {rel, x} => (if rel then "h " else "H ") ^ f x
          | SvgPath.VertTo {rel, y} => (if rel then "v " else "V ") ^ f y
          | SvgPath.CubicTo {rel, c1, c2, pt} =>
              (if rel then "c " else "C ") ^ fp c1 ^ " " ^ fp c2 ^ " " ^ fp pt
          | SvgPath.SmoothCubicTo {rel, c2, pt} =>
              (if rel then "s " else "S ") ^ fp c2 ^ " " ^ fp pt
          | SvgPath.QuadTo {rel, c, pt} =>
              (if rel then "q " else "Q ") ^ fp c ^ " " ^ fp pt
          | SvgPath.SmoothQuadTo {rel, pt} =>
              (if rel then "t " else "T ") ^ fp pt
          | SvgPath.ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
              (if rel then "a " else "A ") ^ f rx ^ " " ^ f ry ^ " " ^ f xAxisRotation
              ^ " " ^ (if largeArc then "1" else "0")
              ^ " " ^ (if sweep then "1" else "0")
              ^ " " ^ fp pt
          | SvgPath.ClosePath => "Z"
      in
        String.concatWith " " (List.map fc d)
      end

  fun combineOpacity (extra : real option, existing : real option) : real option =
    case (extra, existing) of
      (SOME a, SOME b) => SOME (a * b)
    | (SOME a, NONE) => SOME a
    | (NONE, opt) => opt

  fun colorAndOpacityAttrs
        (isSvg1_1 : bool, prec : int, colAttr : string, opAttr : string,
         colOpt : Color.t option, opOpt : real option)
      : Xml.attribute list =
    let
      val (colStrOpt, effOpOpt) =
        if isSvg1_1 then
          (case colOpt of
             NONE => (NONE, opOpt)
           | SOME c =>
               let val r = Color.toSvg1_1 c
               in (SOME (#color r), combineOpacity (#opacity r, opOpt)) end)
        else
          (Option.map Color.toCss4 colOpt, opOpt)
      val cList =
        case colStrOpt of
          SOME s => [mkBareAttr (colAttr, s)]
        | NONE => []
      val oList =
        case effOpOpt of
          SOME v => [mkBareAttr (opAttr, SvgNum.formatWith prec v)]
        | NONE => []
    in
      cList @ oList
    end

  fun optAttr (name : string, f : 'a -> string, opt : 'a option) : Xml.attribute list =
    case opt of
      NONE => []
    | SOME v => [mkBareAttr (name, f v)]

  fun listAttr (name : string, f : 'a list -> string, xs : 'a list) : Xml.attribute list =
    if List.null xs then [] else [mkBareAttr (name, f xs)]

  fun buildCommonAttrs (isSvg1_1 : bool, prec : int) (c : common) : Xml.attribute list =
    let
      val idA = optAttr ("id", fn s => s, #id c)
      val clsA = listAttr ("class", fn cs => String.concatWith " " cs, #classes c)
      val langA =
        case #lang c of
          NONE => []
        | SOME s =>
            if isSvg1_1 then [mkXmlAttr ("lang", s)]
            else [mkBareAttr ("lang", s)]
      val tabA = optAttr ("tabindex", SvgNum.formatInt, #tabindex c)
      val trA =
        listAttr ("transform", SvgTransform.toStringWith prec, #transform c)
      val presDecls = SvgStyle.toDeclarations {svg1_1 = isSvg1_1, precision = prec} (#style c)
      val presA =
        List.map (fn d => mkBareAttr (#name d, CssSyntax.formatValues (#value d))) presDecls
      val inlineA =
        listAttr ("style", CssSyntax.formatDeclarations, #inlineStyle c)
      val ariaA = optAttr ("aria-label", fn s => s, #ariaLabel c)
      val roleA = optAttr ("role", fn s => s, #role c)
      val dataA =
        List.map
          (fn (k, v) =>
            let val k' = if String.isPrefix "data-" k then k else "data-" ^ k
            in mkBareAttr (k', v) end)
          (#dataAttrs c)
    in
      idA @ clsA @ langA @ tabA @ trA @ presA @ inlineA @ ariaA @ roleA @ dataA @ #extraAttrs c
    end

  fun buildStop (isSvg1_1 : bool, prec : int) (s : gradient_stop) : Xml.node =
    let
      val attrs =
        [mkBareAttr ("offset", SvgNum.formatWith prec (#offset s))]
        @ colorAndOpacityAttrs (isSvg1_1, prec, "stop-color", "stop-opacity", #color s, #opacity s)
        @ buildCommonAttrs (isSvg1_1, prec) (#common s)
    in
      Xml.Element (mkSvgElem ("stop", attrs, []))
    end

  fun buildFilterPrimitive (isSvg1_1 : bool, prec : int) (fp : filter_primitive) : Xml.node =
    let
      val fmtNum = SvgNum.formatWith prec
      val fmtCommon = buildCommonAttrs (isSvg1_1, prec)
    in
      case fp of
        FeBlend {in1, in2, mode, result, common} =>
          Xml.Element (mkSvgElem ("feBlend",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("in2", fn s => s, in2)
            @ [mkBareAttr ("mode", mode)]
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeColorMatrix {in1, matrixType, values, result, common} =>
          Xml.Element (mkSvgElem ("feColorMatrix",
            optAttr ("in", fn s => s, in1)
            @ [mkBareAttr ("type", matrixType)]
            @ listAttr ("values", fn vs => String.concatWith " " (List.map fmtNum vs), values)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeComponentTransfer {in1, funcs, result, common} =>
          Xml.Element (mkSvgElem ("feComponentTransfer",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common,
            List.map Xml.Element funcs))
      | FeComposite {in1, in2, operator, k, result, common} =>
          let
            val kAttrs =
              case k of
                NONE => []
              | SOME (k1, k2, k3, k4) => [
                  mkBareAttr ("k1", fmtNum k1),
                  mkBareAttr ("k2", fmtNum k2),
                  mkBareAttr ("k3", fmtNum k3),
                  mkBareAttr ("k4", fmtNum k4)
                ]
          in
            Xml.Element (mkSvgElem ("feComposite",
              optAttr ("in", fn s => s, in1)
              @ optAttr ("in2", fn s => s, in2)
              @ [mkBareAttr ("operator", operator)]
              @ kAttrs
              @ optAttr ("result", fn s => s, result)
              @ fmtCommon common, []))
          end
      | FeConvolveMatrix {in1, order = (ox, oy), kernel, result, common} =>
          let
            val orderStr =
              if ox = oy then SvgNum.formatInt ox
              else SvgNum.formatInt ox ^ " " ^ SvgNum.formatInt oy
          in
            Xml.Element (mkSvgElem ("feConvolveMatrix",
              optAttr ("in", fn s => s, in1)
              @ [mkBareAttr ("order", orderStr)]
              @ listAttr ("kernelMatrix", fn ks => String.concatWith " " (List.map fmtNum ks), kernel)
              @ optAttr ("result", fn s => s, result)
              @ fmtCommon common, []))
          end
      | FeDiffuseLighting {in1, surfaceScale, diffuseConstant, light, result, common} =>
          Xml.Element (mkSvgElem ("feDiffuseLighting",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("surfaceScale", fmtNum, surfaceScale)
            @ optAttr ("diffuseConstant", fmtNum, diffuseConstant)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common,
            case light of SOME e => [Xml.Element e] | NONE => []))
      | FeDisplacementMap {in1, in2, scale, xChannel, yChannel, result, common} =>
          Xml.Element (mkSvgElem ("feDisplacementMap",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("in2", fn s => s, in2)
            @ optAttr ("scale", fmtNum, scale)
            @ optAttr ("xChannelSelector", fn s => s, xChannel)
            @ optAttr ("yChannelSelector", fn s => s, yChannel)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeDropShadow {in1, dx, dy, stdDeviation, floodColor, floodOpacity, result, common} =>
          Xml.Element (mkSvgElem ("feDropShadow",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("dx", fmtNum, dx)
            @ optAttr ("dy", fmtNum, dy)
            @ [mkBareAttr ("stdDeviation", formatNumOptNum prec stdDeviation)]
            @ colorAndOpacityAttrs (isSvg1_1, prec, "flood-color", "flood-opacity", floodColor, floodOpacity)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeFlood {floodColor, floodOpacity, result, common} =>
          Xml.Element (mkSvgElem ("feFlood",
            colorAndOpacityAttrs (isSvg1_1, prec, "flood-color", "flood-opacity", floodColor, floodOpacity)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeGaussianBlur {in1, stdDeviation, edgeMode, result, common} =>
          Xml.Element (mkSvgElem ("feGaussianBlur",
            optAttr ("in", fn s => s, in1)
            @ [mkBareAttr ("stdDeviation", formatNumOptNum prec stdDeviation)]
            @ optAttr ("edgeMode", fn s => s, edgeMode)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeImage {href, preserveAspectRatio, result, common} =>
          Xml.Element (mkSvgElem ("feImage",
            (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, preserveAspectRatio)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeMerge {nodes, result, common} =>
          Xml.Element (mkSvgElem ("feMerge",
            optAttr ("result", fn s => s, result) @ fmtCommon common,
            List.map (fn n => Xml.Element (mkSvgElem ("feMergeNode", [mkBareAttr ("in", n)], []))) nodes))
      | FeMorphology {in1, operator, radius, result, common} =>
          Xml.Element (mkSvgElem ("feMorphology",
            optAttr ("in", fn s => s, in1)
            @ [mkBareAttr ("operator", operator)]
            @ [mkBareAttr ("radius", formatNumOptNum prec radius)]
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeOffset {in1, dx, dy, result, common} =>
          Xml.Element (mkSvgElem ("feOffset",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("dx", fmtNum, dx)
            @ optAttr ("dy", fmtNum, dy)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeSpecularLighting {in1, surfaceScale, specularConstant, specularExponent, light, result, common} =>
          Xml.Element (mkSvgElem ("feSpecularLighting",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("surfaceScale", fmtNum, surfaceScale)
            @ optAttr ("specularConstant", fmtNum, specularConstant)
            @ optAttr ("specularExponent", fmtNum, specularExponent)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common,
            case light of SOME e => [Xml.Element e] | NONE => []))
      | FeTile {in1, result, common} =>
          Xml.Element (mkSvgElem ("feTile",
            optAttr ("in", fn s => s, in1)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeTurbulence {baseFrequency, numOctaves, seed, turbType, result, common} =>
          Xml.Element (mkSvgElem ("feTurbulence",
            [mkBareAttr ("baseFrequency", formatNumOptNum prec baseFrequency)]
            @ optAttr ("numOctaves", SvgNum.formatInt, numOctaves)
            @ optAttr ("seed", fmtNum, seed)
            @ optAttr ("type", fn s => s, turbType)
            @ optAttr ("result", fn s => s, result)
            @ fmtCommon common, []))
      | FeRaw e => Xml.Element e
    end

  fun buildAnimation (anim : animation) : Xml.node =
    let
      val tag =
        case #kind anim of
          Animate => "animate"
        | SetAnim => "set"
        | AnimateMotion => "animateMotion"
        | AnimateTransform => "animateTransform"
        | AnimateColor => "animateColor"
      fun isTypedAnimAttr (a : Xml.attribute) : bool =
        #uri (#name a) = NONE andalso
        (case #localName (#name a) of
           "attributeName" => true
         | "from" => true
         | "to" => true
         | "values" => true
         | "dur" => true
         | "begin" => true
         | "repeatCount" => true
         | "fill" => true
         | _ => false)
      val typedAttrs =
        optAttr ("attributeName", fn s => s, #attributeName anim)
        @ optAttr ("from", fn s => s, #fromVal anim)
        @ optAttr ("to", fn s => s, #toVal anim)
        @ optAttr ("values", fn s => s, #values anim)
        @ optAttr ("dur", fn s => s, #dur anim)
        @ optAttr ("begin", fn s => s, #beginSpec anim)
        @ optAttr ("repeatCount", fn s => s, #repeatCount anim)
        @ optAttr ("fill", fn s => s, #fillMode anim)
      val extra = #extraXml anim
      val keptExtraAttrs = List.filter (fn a => not (isTypedAnimAttr a)) (#attributes extra)
      val elem : Xml.element = {
        name = mkSvgQName tag,
        namespaces = #namespaces extra,
        attributes = typedAttrs @ keptExtraAttrs,
        children = normalizeXmlChildren (#children extra)
      }
    in
      Xml.Element elem
    end

  datatype text_build_step =
      TextBuildLeaf of Xml.node
    | TextBuildContainer of string * Xml.attribute list * text_child list

  fun buildTextChildStep (wcfg : write_config, isSvg1_1 : bool) (tc : text_child) : text_build_step =
    let
      val prec = #precision wcfg
      val fmtLen = formatSvgLength prec
      val fmtLenList = fn ls => String.concatWith " " (List.map fmtLen ls)
      val fmtNumList = fn rs => String.concatWith " " (List.map (SvgNum.formatWith prec) rs)
      val fmtCommon = buildCommonAttrs (isSvg1_1, prec)
    in
      case tc of
        TextChars s => TextBuildLeaf (Xml.Text s)
      | TSpan {x, y, dx, dy, rotate, common, children} =>
          TextBuildContainer ("tspan",
            listAttr ("x", fmtLenList, x)
            @ listAttr ("y", fmtLenList, y)
            @ listAttr ("dx", fmtLenList, dx)
            @ listAttr ("dy", fmtLenList, dy)
            @ listAttr ("rotate", fmtNumList, rotate)
            @ fmtCommon common,
            children)
      | TextPath {href, path, startOffset, side, common, children} =>
          TextBuildContainer ("textPath",
            (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ optAttr ("path", formatPathWithCfg wcfg, path)
            @ optAttr ("startOffset", fmtLen, startOffset)
            @ optAttr ("side", fn s => s, side)
            @ fmtCommon common,
            children)
      | TextAnchor {href, target, common, children} =>
          TextBuildContainer ("a",
            (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ optAttr ("target", fn s => s, target)
            @ fmtCommon common,
            children)
      | TextRaw n => TextBuildLeaf n
    end

  fun buildTextChildren (wcfg : write_config, isSvg1_1 : bool) (rootNodes : text_child list) : Xml.node list =
    let
      fun step (pending : text_child list, accRev : Xml.node list,
                stack : (string * Xml.attribute list * text_child list * Xml.node list) list)
          : Xml.node list =
        case pending of
          [] =>
            let val built = List.rev accRev
            in
              case stack of
                [] => built
              | (tag, attrs, parentRest, parentAccRev) :: stackRest =>
                  let val el = Xml.Element (mkSvgElem (tag, attrs, built))
                  in step (parentRest, el :: parentAccRev, stackRest) end
            end
        | tc :: rest =>
            (case buildTextChildStep (wcfg, isSvg1_1) tc of
               TextBuildLeaf xnd => step (rest, xnd :: accRev, stack)
             | TextBuildContainer (tag, attrs, kids) =>
                 step (kids, [], (tag, attrs, rest, accRev) :: stack))
    in
      step (rootNodes, [], [])
    end

  datatype build_step =
      BuildLeaf of Xml.node
    | BuildContainer of string * Xml.attribute list * node list

  fun buildNodeStep (wcfg : write_config, isSvg1_1 : bool) (n : node) : build_step =
    let
      val prec = #precision wcfg
      val fmtNum = SvgNum.formatWith prec
      val fmtLen = formatSvgLength prec
      val fmtLenList = fn ls => String.concatWith " " (List.map fmtLen ls)
      val fmtNumList = fn rs => String.concatWith " " (List.map fmtNum rs)
      val fmtCommon = buildCommonAttrs (isSvg1_1, prec)
    in
      case n of
        SvgEl {x, y, width, height, viewBox, preserveAspectRatio, common, children} =>
          BuildContainer ("svg",
            optAttr ("x", fmtLen, x)
            @ optAttr ("y", fmtLen, y)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ optAttr ("viewBox", formatViewBox prec, viewBox)
            @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, preserveAspectRatio)
            @ fmtCommon common,
            children)
      | Group {common, children} =>
          BuildContainer ("g", fmtCommon common, children)
      | Defs {common, children} =>
          BuildContainer ("defs", fmtCommon common, children)
      | Symbol {viewBox, preserveAspectRatio, refX, refY, width, height, common, children} =>
          BuildContainer ("symbol",
            optAttr ("viewBox", formatViewBox prec, viewBox)
            @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, preserveAspectRatio)
            @ optAttr ("refX", formatRefCoord prec, refX)
            @ optAttr ("refY", formatRefCoord prec, refY)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ fmtCommon common,
            children)
      | Use {href, x, y, width, height, common} =>
          BuildLeaf (Xml.Element (mkSvgElem ("use",
            (if href = "" then [] else [mkHrefAttr (isSvg1_1, href)])
            @ optAttr ("x", fmtLen, x)
            @ optAttr ("y", fmtLen, y)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ fmtCommon common, [])))
      | Switch {common, children} =>
          BuildContainer ("switch", fmtCommon common, children)
      | Anchor {href, target, download, rel, common, children} =>
          BuildContainer ("a",
            (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ optAttr ("target", fn s => s, target)
            @ optAttr ("download", fn s => s, download)
            @ optAttr ("rel", fn s => s, rel)
            @ fmtCommon common,
            children)
      | Shape {shape, common, children} =>
          let
            val (tag, shapeAttrs) =
              case shape of
                Rect {x, y, width, height, rx, ry} =>
                  ("rect",
                   optAttr ("x", fmtLen, x)
                   @ optAttr ("y", fmtLen, y)
                   @ [mkBareAttr ("width", fmtLen width), mkBareAttr ("height", fmtLen height)]
                   @ optAttr ("rx", fmtLen, rx)
                   @ optAttr ("ry", fmtLen, ry))
              | Circle {cx, cy, r} =>
                  ("circle",
                   optAttr ("cx", fmtLen, cx)
                   @ optAttr ("cy", fmtLen, cy)
                   @ [mkBareAttr ("r", fmtLen r)])
              | Ellipse {cx, cy, rx, ry} =>
                  ("ellipse",
                   optAttr ("cx", fmtLen, cx)
                   @ optAttr ("cy", fmtLen, cy)
                   @ [mkBareAttr ("rx", fmtLen rx), mkBareAttr ("ry", fmtLen ry)])
              | Line {x1, y1, x2, y2} =>
                  ("line",
                   optAttr ("x1", fmtLen, x1)
                   @ optAttr ("y1", fmtLen, y1)
                   @ optAttr ("x2", fmtLen, x2)
                   @ optAttr ("y2", fmtLen, y2))
              | Polyline pts =>
                  ("polyline", [mkBareAttr ("points", SvgNum.formatPointList prec pts)])
              | Polygon pts =>
                  ("polygon", [mkBareAttr ("points", SvgNum.formatPointList prec pts)])
              | Path {d, pathLength} =>
                  ("path",
                   [mkBareAttr ("d", formatPathWithCfg wcfg d)]
                   @ optAttr ("pathLength", fmtNum, pathLength))
          in
            BuildContainer (tag, shapeAttrs @ fmtCommon common, children)
          end
      | Text {x, y, dx, dy, rotate, textLength, common, children} =>
          BuildLeaf (Xml.Element (mkSvgElem ("text",
            listAttr ("x", fmtLenList, x)
            @ listAttr ("y", fmtLenList, y)
            @ listAttr ("dx", fmtLenList, dx)
            @ listAttr ("dy", fmtLenList, dy)
            @ listAttr ("rotate", fmtNumList, rotate)
            @ optAttr ("textLength", fmtLen, textLength)
            @ fmtCommon common,
            buildTextChildren (wcfg, isSvg1_1) children)))
      | Image {href, x, y, width, height, preserveAspectRatio, common} =>
          BuildLeaf (Xml.Element (mkSvgElem ("image",
            (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ optAttr ("x", fmtLen, x)
            @ optAttr ("y", fmtLen, y)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, preserveAspectRatio)
            @ fmtCommon common, [])))
      | ForeignObject {x, y, width, height, common, xmlChildren} =>
          BuildLeaf (Xml.Element (mkSvgElem ("foreignObject",
            optAttr ("x", fmtLen, x)
            @ optAttr ("y", fmtLen, y)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ fmtCommon common,
            xmlChildren)))
      | LinearGradient {x1, y1, x2, y2, gradientUnits, gradientTransform, spreadMethod, href, common, stops} =>
          BuildLeaf (Xml.Element (mkSvgElem ("linearGradient",
            optAttr ("x1", fmtLen, x1)
            @ optAttr ("y1", fmtLen, y1)
            @ optAttr ("x2", fmtLen, x2)
            @ optAttr ("y2", fmtLen, y2)
            @ optAttr ("gradientUnits", formatCoordUnits, gradientUnits)
            @ listAttr ("gradientTransform", SvgTransform.toStringWith prec, gradientTransform)
            @ optAttr ("spreadMethod", formatSpreadMethod, spreadMethod)
            @ (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ fmtCommon common,
            List.map (buildStop (isSvg1_1, prec)) stops)))
      | RadialGradient {cx, cy, r, fx, fy, fr, gradientUnits, gradientTransform, spreadMethod, href, common, stops} =>
          BuildLeaf (Xml.Element (mkSvgElem ("radialGradient",
            optAttr ("cx", fmtLen, cx)
            @ optAttr ("cy", fmtLen, cy)
            @ optAttr ("r", fmtLen, r)
            @ optAttr ("fx", fmtLen, fx)
            @ optAttr ("fy", fmtLen, fy)
            @ optAttr ("fr", fmtLen, fr)
            @ optAttr ("gradientUnits", formatCoordUnits, gradientUnits)
            @ listAttr ("gradientTransform", SvgTransform.toStringWith prec, gradientTransform)
            @ optAttr ("spreadMethod", formatSpreadMethod, spreadMethod)
            @ (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ fmtCommon common,
            List.map (buildStop (isSvg1_1, prec)) stops)))
      | Pattern {x, y, width, height, viewBox, preserveAspectRatio, patternUnits, patternContentUnits, patternTransform, href, common, children} =>
          BuildContainer ("pattern",
            optAttr ("x", fmtLen, x)
            @ optAttr ("y", fmtLen, y)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ optAttr ("viewBox", formatViewBox prec, viewBox)
            @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, preserveAspectRatio)
            @ optAttr ("patternUnits", formatCoordUnits, patternUnits)
            @ optAttr ("patternContentUnits", formatCoordUnits, patternContentUnits)
            @ listAttr ("patternTransform", SvgTransform.toStringWith prec, patternTransform)
            @ (case href of SOME h => [mkHrefAttr (isSvg1_1, h)] | NONE => [])
            @ fmtCommon common,
            children)
      | ClipPath {clipPathUnits, common, children} =>
          BuildContainer ("clipPath",
            optAttr ("clipPathUnits", formatCoordUnits, clipPathUnits)
            @ fmtCommon common,
            children)
      | Mask {x, y, width, height, maskUnits, maskContentUnits, maskType, common, children} =>
          BuildContainer ("mask",
            optAttr ("x", fmtLen, x)
            @ optAttr ("y", fmtLen, y)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ optAttr ("maskUnits", formatCoordUnits, maskUnits)
            @ optAttr ("maskContentUnits", formatCoordUnits, maskContentUnits)
            @ optAttr ("mask-type", formatMaskType, maskType)
            @ fmtCommon common,
            children)
      | Marker {viewBox, preserveAspectRatio, refX, refY, markerWidth, markerHeight, markerUnits, orient, common, children} =>
          BuildContainer ("marker",
            optAttr ("viewBox", formatViewBox prec, viewBox)
            @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, preserveAspectRatio)
            @ optAttr ("refX", formatRefCoord prec, refX)
            @ optAttr ("refY", formatRefCoord prec, refY)
            @ optAttr ("markerWidth", fmtLen, markerWidth)
            @ optAttr ("markerHeight", fmtLen, markerHeight)
            @ optAttr ("markerUnits", fn s => s, markerUnits)
            @ optAttr ("orient", formatMarkerOrient prec, orient)
            @ fmtCommon common,
            children)
      | Filter {x, y, width, height, filterUnits, primitiveUnits, common, primitives} =>
          BuildLeaf (Xml.Element (mkSvgElem ("filter",
            optAttr ("x", fmtLen, x)
            @ optAttr ("y", fmtLen, y)
            @ optAttr ("width", fmtLen, width)
            @ optAttr ("height", fmtLen, height)
            @ optAttr ("filterUnits", formatCoordUnits, filterUnits)
            @ optAttr ("primitiveUnits", formatCoordUnits, primitiveUnits)
            @ fmtCommon common,
            List.map (buildFilterPrimitive (isSvg1_1, prec)) primitives)))
      | StyleSheet {media, cssType, rawText, sheet, common} =>
          let
            val text =
              if rawText <> "" then rawText
              else if List.null sheet then ""
              else CssSheet.toString sheet
          in
            BuildLeaf (Xml.Element (mkSvgElem ("style",
              optAttr ("media", fn s => s, media)
              @ optAttr ("type", fn s => s, cssType)
              @ fmtCommon common,
              if text = "" then [] else [Xml.Text text])))
          end
      | Title {text, common} =>
          BuildLeaf (Xml.Element (mkSvgElem ("title", fmtCommon common, if text = "" then [] else [Xml.Text text])))
      | Desc {text, common} =>
          BuildLeaf (Xml.Element (mkSvgElem ("desc", fmtCommon common, if text = "" then [] else [Xml.Text text])))
      | Metadata {xmlChildren, common} =>
          BuildLeaf (Xml.Element (mkSvgElem ("metadata", fmtCommon common, xmlChildren)))
      | View {viewBox, preserveAspectRatio, common} =>
          BuildLeaf (Xml.Element (mkSvgElem ("view",
            optAttr ("viewBox", formatViewBox prec, viewBox)
            @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, preserveAspectRatio)
            @ fmtCommon common, [])))
      | Anim anim => BuildLeaf (buildAnimation anim)
      | RawElement e => BuildLeaf (Xml.Element e)
      | Comment s => BuildLeaf (Xml.Comment s)
      | PI p => BuildLeaf (Xml.PI p)
    end

  fun buildNodes (wcfg : write_config, isSvg1_1 : bool) (rootNodes : node list) : Xml.node list =
    let
      fun step (pending : node list, accRev : Xml.node list,
                stack : (string * Xml.attribute list * node list * Xml.node list) list) : Xml.node list =
        case pending of
          [] =>
            let val built = List.rev accRev
            in
              case stack of
                [] => built
              | (tag, attrs, parentRest, parentAccRev) :: stackRest =>
                  let val el = Xml.Element (mkSvgElem (tag, attrs, built))
                  in step (parentRest, el :: parentAccRev, stackRest) end
            end
        | nd :: rest =>
            (case buildNodeStep (wcfg, isSvg1_1) nd of
               BuildLeaf xnd => step (rest, xnd :: accRev, stack)
             | BuildContainer (tag, attrs, kids) =>
                 step (kids, [], (tag, attrs, rest, accRev) :: stack))
    in
      step (rootNodes, [], [])
    end

  (* Scan emitted XML tree to track XLink usage and any unbound prefixed namespaces. *)
  fun collectNsUsage (rootAttrs : Xml.attribute list, rootChildren : Xml.node list)
      : bool * (string * string) list =
    let
      val usesXlinkRef = ref false
      val neededRev = ref ([] : (string * string) list)

      fun hasNeeded p = List.exists (fn (k, _) => k = p) (!neededRev)
      fun inScope (p : string, bound : string list) : bool =
        p = "xml" orelse List.exists (fn b => b = p) bound

      fun noteQName (bound : string list) (q : XmlName.qname) : unit =
        let
          val () =
            if #uri q = SOME XLink.xlinkNamespace orelse #prefix q = SOME "xlink" then
              usesXlinkRef := true
            else ()
        in
          case (#prefix q, #uri q) of
            (SOME p, SOME u) =>
              if not (inScope (p, bound)) andalso not (hasNeeded p) then
                neededRev := (p, u) :: !neededRev
              else ()
          | _ => ()
        end

      fun walkStack [] = ()
        | walkStack ((_, []) :: rest) = walkStack rest
        | walkStack ((bound, n :: more) :: rest) =
            (case n of
               Xml.Element e =>
                 let
                   val bound' =
                     List.foldl
                       (fn ({prefix = SOME p, ...}, acc) => p :: acc | (_, acc) => acc)
                       bound (#namespaces e)
                   val () = noteQName bound' (#name e)
                   val () = List.app (fn a => noteQName bound' (#name a)) (#attributes e)
                 in
                   walkStack ((bound', #children e) :: (bound, more) :: rest)
                 end
             | _ => walkStack ((bound, more) :: rest))

      val () = List.app (fn a => noteQName [] (#name a)) rootAttrs
      val () = walkStack [([], rootChildren)]
    in
      (!usesXlinkRef, List.rev (!neededRev))
    end

  fun resolveRootNamespaces
        (origNs : XmlStream.ns_decl list, usesXlink : bool, neededPrefixes : (string * string) list)
      : XmlStream.ns_decl list =
    let
      (* Drop unused xmlns:xlink in SVG 2 mode; drop non-SVG default xmlns if any. *)
      val kept0 =
        List.filter
          (fn {prefix = SOME "xlink", uri} =>
                if uri = XLink.xlinkNamespace then usesXlink else true
            | {prefix = NONE, ...} => false
            | _ => true)
          origNs
      val hasPrefix = fn p => fn ns =>
        List.exists (fn {prefix = SOME k, ...} => k = p | _ => false) ns
      val base : XmlStream.ns_decl list = {prefix = NONE, uri = svgNamespace} :: kept0
      val withXlink =
        if usesXlink andalso not (hasPrefix "xlink" base) then
          base @ [{prefix = SOME "xlink", uri = XLink.xlinkNamespace}]
        else base
      val finalNs =
        List.foldl
          (fn ((p, u), acc) =>
            if hasPrefix p acc then acc else acc @ [{prefix = SOME p, uri = u}])
          withXlink neededPrefixes
    in
      finalNs
    end

  fun toXmlInner (wcfg : write_config) (doc : document) : Xml.document =
    let
      val isSvg1_1 =
        case #profile wcfg of
          Svg1_1 => true
        | Svg2 => false
        | Auto => (#profile doc = Svg1_1)
      val prec = #precision wcfg
      val fmtLen = formatSvgLength prec
      val r = #root doc
      val versionAttr =
        if isSvg1_1 then [mkBareAttr ("version", "1.1")] else []
      val rootAttrs =
        versionAttr
        @ optAttr ("width", fmtLen, #width r)
        @ optAttr ("height", fmtLen, #height r)
        @ optAttr ("viewBox", formatViewBox prec, #viewBox r)
        @ optAttr ("preserveAspectRatio", formatPreserveAspectRatio, #preserveAspectRatio r)
        @ buildCommonAttrs (isSvg1_1, prec) (#common r)
      val rootChildren = normalizeXmlChildren (buildNodes (wcfg, isSvg1_1) (#children r))
      val (usesXlink, neededPrefixes) = collectNsUsage (rootAttrs, rootChildren)
      val rootNs = resolveRootNamespaces (#namespaces r, usesXlink, neededPrefixes)
      val rootElem : Xml.element = {
        name = mkSvgQName "svg",
        namespaces = rootNs,
        attributes = rootAttrs,
        children = rootChildren
      }
    in
      {
        version = XmlName.V1_0,
        encoding = NONE,
        standalone = NONE,
        baseUri = Option.map Uri.toString (#baseUri doc),
        prolog = #prolog doc,
        doctype = NONE,
        root = rootElem,
        epilog = #epilog doc
      }
    end

  fun toXml (wcfg : write_config) (doc : document) : Xml.document =
    toXmlInner wcfg doc
    handle SvgNum.SvgNumberError msg =>
      raise SvgError {code = "NON-FINITE-NUMBER", message = msg}

  (* ---- Whitespace-safe SVG pretty printing over lib/pretty + lib/xml ---- *)

  fun escapeXmlAttr (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val c = String.sub (s, i)
            val piece =
              case c of
                #"&" => "&amp;"
              | #"<" => "&lt;"
              | #"\"" => "&quot;"
              | #"\t" => "&#9;"
              | #"\n" => "&#10;"
              | #"\r" => "&#13;"
              | _ => String.str c
          in
            loop (i + 1, piece :: acc)
          end
    in
      loop (0, [])
    end

  fun xmlSpaceAttr (attrs : Xml.attribute list) : bool option =
    case attrs of
      [] => NONE
    | {name = {uri, localName, prefix}, value, ...} :: rest =>
        if (uri = SOME XmlName.xmlNamespace andalso localName = "space")
           orelse (prefix = NONE andalso localName = "xml:space")
        then
          if value = "preserve" then SOME true
          else if value = "default" then SOME false
          else xmlSpaceAttr rest
        else xmlSpaceAttr rest

  fun isSvgTextPreserveElem (elem : Xml.element) : bool =
    let
      val inSvg =
        case #uri (#name elem) of
          SOME u => u = svgNamespace
        | NONE => true
    in
      inSvg andalso
      (case #localName (#name elem) of
         "text" => true
       | "tspan" => true
       | "textPath" => true
       | "title" => true
       | "desc" => true
       | "style" => true
       | _ => false)
    end

  fun prettySvgXml (writeXmlDecl : bool, width : int, doc : Xml.document) : string =
    let
      val indentN = 2
      val fragCfg : Xml.write_config = {
        writeXmlDecl = false,
        emptyElementSyntax = true,
        escapeNonAscii = false
      }

      fun renderAttrs (elem : Xml.element) : unit Pretty.doc list =
        let
          val nsDocs =
            List.map
              (fn {prefix, uri} =>
                let
                  val aname =
                    case prefix of
                      NONE => "xmlns"
                    | SOME p => "xmlns:" ^ p
                  val aval = escapeXmlAttr uri
                in
                  Pretty.concat [Pretty.line, Pretty.text (aname ^ "=\"" ^ aval ^ "\"")]
                end)
              (#namespaces elem)
          val attDocs =
            List.map
              (fn {name = aq, value, ...} =>
                let
                  val aname = XmlName.qualifiedName aq
                  val aval = escapeXmlAttr value
                in
                  Pretty.concat [Pretty.line, Pretty.text (aname ^ "=\"" ^ aval ^ "\"")]
                end)
              (#attributes elem)
        in
          nsDocs @ attDocs
        end

      fun elemDocRoot (rootElem : Xml.element) : unit Pretty.doc =
        let
          datatype elem_step =
              DocLeaf of unit Pretty.doc
            | DocExpand of unit Pretty.doc * string * Xml.node list

          fun inspectElem (elem : Xml.element) : elem_step =
            let
              val qstr = XmlName.qualifiedName (#name elem)
              val preserve =
                case xmlSpaceAttr (#attributes elem) of
                  SOME b => b
                | NONE => isSvgTextPreserveElem elem
              val attrs = renderAttrs elem
              val openTagHead =
                if List.null attrs then Pretty.text ("<" ^ qstr)
                else Pretty.group (Pretty.concat [Pretty.text ("<" ^ qstr), Pretty.nest indentN (Pretty.concat attrs)])
              val children = #children elem
              val hasNonWsText =
                List.exists
                  (fn Xml.Text s => not (isAllXmlSpace s)
                    | Xml.UnexpandedEntity _ => true
                    | _ => false)
                  children
              val hasElementsOrNonText =
                List.exists
                  (fn Xml.Element _ => true
                    | Xml.Comment _ => true
                    | Xml.PI _ => true
                    | _ => false)
                  children
            in
              if List.null children then
                DocLeaf (Pretty.concat [openTagHead, Pretty.text "/>"])
              else if preserve orelse hasNonWsText orelse not hasElementsOrNonText then
                let
                  val inner = Xml.writeFragment fragCfg (#version doc) children
                in
                  DocLeaf (Pretty.concat [openTagHead, Pretty.text (">" ^ inner ^ "</" ^ qstr ^ ">")])
                end
              else
                let
                  val kept = List.filter (fn Xml.Text _ => false | _ => true) children
                in
                  if List.null kept then
                    DocLeaf (Pretty.concat [openTagHead, Pretty.text "/>"])
                  else
                    DocExpand (openTagHead, qstr, kept)
                end
            end

          fun step (pending : Xml.node list, accRev : unit Pretty.doc list,
                    stack : (unit Pretty.doc * string * Xml.node list * unit Pretty.doc list) list)
              : unit Pretty.doc =
            case pending of
              [] =>
                let val bodyDocs = List.rev accRev
                in
                  case stack of
                    [] => Pretty.empty
                  | (openTagHead, qstr, parentRest, parentAccRev) :: stackRest =>
                      let
                        val elDoc = Pretty.concat [
                          openTagHead,
                          Pretty.text ">",
                          Pretty.nest indentN (Pretty.concat bodyDocs),
                          Pretty.hardline,
                          Pretty.text ("</" ^ qstr ^ ">")
                        ]
                      in
                        case stackRest of
                          [] => elDoc
                        | _ =>
                            step (parentRest, Pretty.concat [Pretty.hardline, elDoc] :: parentAccRev, stackRest)
                      end
                end
            | n :: rest =>
                (case n of
                   Xml.Element ce =>
                     (case inspectElem ce of
                        DocLeaf d =>
                          step (rest, Pretty.concat [Pretty.hardline, d] :: accRev, stack)
                      | DocExpand (openTagHead, qstr, kept) =>
                          step (kept, [], (openTagHead, qstr, rest, accRev) :: stack))
                 | _ =>
                     let val d = Pretty.text (Xml.writeFragment fragCfg (#version doc) [n])
                     in step (rest, Pretty.concat [Pretty.hardline, d] :: accRev, stack) end)
        in
          case inspectElem rootElem of
            DocLeaf d => d
          | DocExpand (openTagHead, qstr, kept) =>
              step (kept, [], [(openTagHead, qstr, [], [])])
        end

      fun prologDoc item =
        case item of
          Xml.PrologComment body => Pretty.text ("<!--" ^ body ^ "-->")
        | Xml.PrologPI {target, data} =>
            Pretty.text (if String.size data = 0 then "<?" ^ target ^ "?>"
                         else "<?" ^ target ^ " " ^ data ^ "?>")

      val partsRev = ref ([] : unit Pretty.doc list)
      fun push d = partsRev := d :: !partsRev
      val () =
        if writeXmlDecl then push (Pretty.text "<?xml version=\"1.0\"?>") else ()
      val () = List.app (fn item => push (prologDoc item)) (#prolog doc)
      val () = push (elemDocRoot (#root doc))
      val () = List.app (fn item => push (prologDoc item)) (#epilog doc)

      fun interleaveHardlines ([], accRev) = List.rev accRev
        | interleaveHardlines ([d], accRev) = List.rev (d :: accRev)
        | interleaveHardlines (d :: rest, accRev) =
            interleaveHardlines (rest, Pretty.hardline :: d :: accRev)
    in
      Pretty.render width (Pretty.concat (interleaveHardlines (List.rev (!partsRev), [])))
    end

  fun write (wcfg : write_config) (doc : document) : string =
    let
      val xmlDoc = toXml wcfg doc
    in
      if #pretty wcfg then
        prettySvgXml (#writeXmlDecl wcfg, #prettyWidth wcfg, xmlDoc)
      else
        Xml.write {
          writeXmlDecl = #writeXmlDecl wcfg,
          emptyElementSyntax = true,
          escapeNonAscii = false
        } xmlDoc
    end

  fun toString (doc : document) : string =
    write defaultWriteConfig doc

  fun pretty (width : int) (doc : document) : string =
    write {
      profile = #profile defaultWriteConfig,
      precision = #precision defaultWriteConfig,
      writeXmlDecl = false,
      pretty = true,
      prettyWidth = width,
      compactPaths = false,
      gzipLevel = #gzipLevel defaultWriteConfig
    } doc

  fun toSvgz (wcfg : write_config) (doc : document) : Word8Vector.vector =
    let
      val xmlStr = write wcfg doc
      val rawBytes = Byte.stringToBytes xmlStr
    in
      Gzip.compressWithHeader (#gzipLevel wcfg, Gzip.defaultHeader) rawBytes
    end

  fun writeFile (wcfg : write_config) (path : string, doc : document) : unit =
    let
      val xmlStr = write wcfg doc
      val bytes = Byte.stringToBytes xmlStr
    in
      FileIo.writeBytes (path, bytes)
    end

  fun writeSvgzFile (wcfg : write_config) (path : string, doc : document) : unit =
    let
      val gzBytes = toSvgz wcfg doc
    in
      FileIo.writeBytes (path, gzBytes)
    end
end
