(* Typed W3C SVG 1.1 (Second Edition) and SVG 2 (Candidate Recommendation) DOM,
   dual-profile XML and `Pretty` codec, and native `.svgz` compression I/O.

   Covers all SVG structural, basic shape, text, gradient, pattern, clipping,
   masking, marker, Filter Effects Level 1 (`<fe*>`), SMIL animation,
   `<foreignObject>`, `<style>`, and metadata elements, while preserving
   unrecognized attributes (`extraAttrs`) and foreign or legacy elements
   (`RawElement`) losslessly across parse and write round-trips.

   Area: Graphics *)
signature SVG =
sig
  (* ---- Profiles and shared enumerations ---- *)

  (* SVG serialization and parsing profile (`Svg1_1`, `Svg2`, or `Auto`). *)
  datatype profile = Svg1_1 | Svg2 | Auto

  (* Coordinate system mode (`userSpaceOnUse` or `objectBoundingBox`). *)
  datatype coord_units = UserSpaceOnUse | ObjectBoundingBox

  (* Gradient fill repetition mode beyond stop bounds (`pad`, `reflect`, or `repeat`). *)
  datatype spread_method = Pad | Reflect | Repeat

  (* CSS Masking Level 1 mask source interpretation (`luminance` or `alpha`). *)
  datatype mask_type = MaskLuminance | MaskAlpha

  (* Orientation mode for `<marker>` elements (`auto`, `auto-start-reverse`, or angle in degrees). *)
  datatype marker_orient =
      (* Align marker with the local path tangent direction (`auto`). *)
      OrientAuto
      (* SVG 2 `auto-start-reverse`: reverse by 180 degrees at the start vertex. *)
    | OrientAutoStartReverse
      (* Fixed rotation angle in degrees. *)
    | OrientAngleDeg of real

  (* Reference coordinate for `<marker>` and `<symbol>` (`refX` / `refY`), supporting SVG 2 keywords. *)
  datatype ref_coord =
      RefLen of CssValue.length
    | RefLeft | RefCenter | RefRight | RefTop | RefBottom

  (* Viewport coordinate box (`viewBox="minX minY width height"`). *)
  type view_box = {minX : real, minY : real, width : real, height : real}

  (* Aspect-ratio alignment and fitting mode (`preserveAspectRatio`). *)
  type preserve_aspect_ratio = {
    align : Geom2d.align,
    meetOrSlice : Geom2d.meet_or_slice
  }

  (* ---- Shared element attributes ---- *)

  (* Shared core, styling, transform, ARIA, `data-*`, and lossless extra XML attributes. *)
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

  (* Empty `common` attribute record with all optional fields unset and empty lists.

     Example: `not (isSome (#id emptyCommon)) andalso List.null (#classes emptyCommon)` *)
  val emptyCommon : common

  (* ---- Basic shapes, gradients, filters, animations, and text ---- *)

  (* The seven standard SVG geometric basic shape and path primitives. *)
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

  (* A `<stop>` color transition entry inside `<linearGradient>` or `<radialGradient>`. *)
  type gradient_stop = {
    offset : real,
    color : Color.t option,
    opacity : real option,
    common : common
  }

  (* Filter Effects Level 1 primitives (all 17 standard `<fe*>` elements plus `FeRaw`). *)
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

  (* Declarative SMIL / SVG Animations element tag kind. *)
  datatype animation_kind =
      Animate | SetAnim | AnimateMotion | AnimateTransform | AnimateColor

  (* Declarative SMIL animation element retaining extra XML attributes and child nodes in `extraXml`. *)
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

  (* Mixed-content child node inside `<text>`, `<tspan>`, `<textPath>`, or text `<a>`. *)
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

  (* ---- Core SVG tree and document types ---- *)

  (* A typed SVG DOM element, comment, processing instruction, or preserved `RawElement`. *)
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

  (* A complete in-memory SVG document including prolog, root `<svg>`, and epilog. *)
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

  (* ---- Constants, exceptions, and configuration ---- *)

  (* The W3C SVG namespace URI (`"http://www.w3.org/2000/svg"`).

     Example: `svgNamespace = "http://www.w3.org/2000/svg"` *)
  val svgNamespace : string

  (* Raised on invalid SVG root elements, malformed SVG microsyntax, `.svgz` errors, or non-finite output numbers. *)
  exception SvgError of {code : string, message : string}

  (* Configuration for reading `.svg` and `.svgz` inputs. *)
  type parse_config = {
    profile : profile,
    xmlConfig : XmlConfig.config,
    allowSvgz : bool,
    maxDecompressedBytes : int option
  }

  (* Configuration for serializing `.svg` XML, pretty XML, and `.svgz` streams. *)
  type write_config = {
    profile : profile,
    precision : int,
    writeXmlDecl : bool,
    pretty : bool,
    prettyWidth : int,
    compactPaths : bool,
    gzipLevel : Deflate.level
  }

  (* Default parse configuration: `Auto` profile, `XmlConfig.default`, `.svgz` enabled, 64 MiB cap.

     Example: `#allowSvgz defaultParseConfig andalso #maxDecompressedBytes defaultParseConfig = SOME (64 * 1024 * 1024)` *)
  val defaultParseConfig : parse_config

  (* Default write configuration: `Svg2` profile, 6-digit precision, compact XML, default DEFLATE level.

     Example: `#profile defaultWriteConfig = Svg2 andalso #precision defaultWriteConfig = 6` *)
  val defaultWriteConfig : write_config

  (* ---- Reading (.svg and transparent .svgz) ---- *)

  (* `fromXml cfg xmlDoc` lifts a parsed `Xml.document` into a typed SVG `document` under `cfg`.

     Accepts both `href` and `xlink:href`, giving bare `href` precedence per
     SVG 2 section 5.12.

     Raises: `SvgError` with code `"SVG-NOT-ROOT"` if the root element is not
     `<svg>`, or on malformed path or transform attributes.

     Example: `List.length (#children (#root (fromXml defaultParseConfig (Xml.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"10\" height=\"5\"/></svg>")))) = 1` *)
  val fromXml : parse_config -> Xml.document -> document

  (* `parse s` parses a UTF-8 SVG document string `s` using `defaultParseConfig`.

     Raises: `SvgError` on malformed XML, non-`<svg>` root, or invalid path/transform syntax.

     Example: `List.length (#children (#root (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><circle r=\"4\"/></svg>"))) = 1` *)
  val parse : string -> document

  (* `parseWith cfg s` parses a UTF-8 SVG document string `s` using `cfg`.

     Raises: `SvgError` on malformed XML, non-`<svg>` root, or invalid path/transform syntax.

     Example: `#profile (parseWith defaultParseConfig "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\"/>") = Svg1_1` *)
  val parseWith : parse_config -> string -> document

  (* `parseBytes cfg bytes` parses raw `.svg` or GZIP-compressed `.svgz` bytes under `cfg`.

     Transparently detects RFC 1952 GZIP magic bytes via `Gzip.isGzip` and
     inflates under `#maxDecompressedBytes cfg` when `#allowSvgz cfg` is `true`.

     Raises: `SvgError` with `"SVGZ-DISALLOWED"` if GZIP input is disabled,
     `"SVGZ-DECOMPRESS"` on decompression or output-limit failure, or on
     invalid XML/SVG content.

     Example: `let val d = parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"8\" height=\"4\"/></svg>" in List.length (#children (#root (parseBytes defaultParseConfig (toSvgz defaultWriteConfig d)))) = 1 end` *)
  val parseBytes : parse_config -> Word8Vector.vector -> document

  (* `parseFile cfg path` reads and parses an `.svg` or `.svgz` file at `path` under `cfg`.

     Raises: `IO.Io` if the file cannot be read, or `SvgError` on `.svgz`,
     XML, or SVG syntax errors. *)
  val parseFile : parse_config -> string -> document

  (* ---- Writing (.svg XML, pretty XML, and deterministic .svgz) ---- *)

  (* `toXml cfg doc` converts `doc` into an `Xml.document` honoring `#profile cfg` and `#precision cfg`.

     In `Svg1_1` mode, emits `version="1.1"`, writes `xlink:href`, automatically
     declares `xmlns:xlink` whenever any `xlink:*` attribute appears, and
     downgrades translucent colors into `#rrggbb` plus `*-opacity`.

     Raises: `SvgError` with code `"NON-FINITE-NUMBER"` if any coordinate or
     numeric attribute in `doc` is `NaN` or infinite.

     Example: `#localName (#name (#root (toXml defaultWriteConfig (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"/>")))) = "svg"` *)
  val toXml : write_config -> document -> Xml.document

  (* `toString doc` serializes `doc` as compact SVG 2 XML using `defaultWriteConfig`.

     Raises: `SvgError` if any numeric value in `doc` is non-finite.

     Example: `List.length (#children (#root (parse (toString (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><line x1=\"0\" y1=\"0\" x2=\"10\" y2=\"10\"/></svg>"))))) = 1` *)
  val toString : document -> string

  (* `write cfg doc` serializes `doc` as compact or pretty-printed XML according to `cfg`.

     Raises: `SvgError` if any numeric value in `doc` is non-finite.

     Example: `String.isPrefix "<?xml " (write {profile = Svg2, precision = 6, writeXmlDecl = true, pretty = false, prettyWidth = 80, compactPaths = false, gzipLevel = Deflate.Default} (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"/>"))` *)
  val write : write_config -> document -> string

  (* `pretty width doc` pretty-prints `doc` to target column `width`, preserving `<text>` and `xml:space="preserve"` whitespace.

     Raises: `SvgError` if any numeric value in `doc` is non-finite.

     Example: `List.length (#children (#root (parse (pretty 80 (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><g><rect width=\"5\" height=\"5\"/></g></svg>"))))) = 1` *)
  val pretty : int -> document -> string

  (* `toSvgz cfg doc` encodes `doc` to UTF-8 XML and compresses it into a deterministic RFC 1952 `.svgz` stream.

     Uses `Gzip.defaultHeader` (`mtime = 0`, `os = 255`) so repeated calls on
     equal documents yield byte-for-byte identical output.

     Raises: `SvgError` if any numeric value in `doc` is non-finite.

     Example: `Gzip.isGzip (toSvgz defaultWriteConfig (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"/>"))` *)
  val toSvgz : write_config -> document -> Word8Vector.vector

  (* `writeFile cfg (path, doc)` writes serialized XML of `doc` to `path` under `cfg`.

     Raises: `IO.Io` if the file cannot be written, or `SvgError` if any
     numeric value in `doc` is non-finite. *)
  val writeFile : write_config -> string * document -> unit

  (* `writeSvgzFile cfg (path, doc)` writes deterministic `.svgz` bytes of `doc` to `path` under `cfg`.

     Raises: `IO.Io` if the file cannot be written, or `SvgError` if any
     numeric value in `doc` is non-finite. *)
  val writeSvgzFile : write_config -> string * document -> unit
end
