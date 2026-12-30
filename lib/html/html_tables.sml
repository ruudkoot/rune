(* HTML helper tables for void, rawtext, rcdata elements, boolean attributes,
   and Windows-1252 numeric character reference substitutions. *)

structure HtmlTables =
struct
  val lowerStr = Ascii.toLower

  fun escapeTextWith {escapeNbsp : bool, escapeNonAscii : bool} (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 16)
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i) in
            if c = #"&" then (CharBuf.pushString (buf, "&amp;"); loop (i + 1))
            else if c = #"<" then (CharBuf.pushString (buf, "&lt;"); loop (i + 1))
            else if c = #">" then (CharBuf.pushString (buf, "&gt;"); loop (i + 1))
            else if escapeNbsp andalso i + 1 < n andalso
                    String.sub (s, i) = #"\194" andalso String.sub (s, i + 1) = #"\160" then
              (CharBuf.pushString (buf, "&nbsp;"); loop (i + 2))
            else if escapeNonAscii andalso Char.ord c >= 128 then
              let
                val (cp, width) = case Utf8.decode (s, i) of SOME v => v | NONE => (Char.ord c, 1)
              in
                CharBuf.pushString (buf, "&#x" ^ Int.fmt StringCvt.HEX cp ^ ";");
                loop (i + width)
              end
            else
              (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun escapeAttrWith {escapeNbsp : bool, escapeNonAscii : bool} (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 16)
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i) in
            if c = #"&" then (CharBuf.pushString (buf, "&amp;"); loop (i + 1))
            else if c = #"\"" then (CharBuf.pushString (buf, "&quot;"); loop (i + 1))
            else if escapeNbsp andalso i + 1 < n andalso
                    String.sub (s, i) = #"\194" andalso String.sub (s, i + 1) = #"\160" then
              (CharBuf.pushString (buf, "&nbsp;"); loop (i + 2))
            else if escapeNonAscii andalso Char.ord c >= 128 then
              let
                val (cp, width) = case Utf8.decode (s, i) of SOME v => v | NONE => (Char.ord c, 1)
              in
                CharBuf.pushString (buf, "&#x" ^ Int.fmt StringCvt.HEX cp ^ ";");
                loop (i + width)
              end
            else
              (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun isVoidElement name =
    case lowerStr name of
        "area" => true
      | "base" => true
      | "br" => true
      | "col" => true
      | "embed" => true
      | "hr" => true
      | "img" => true
      | "input" => true
      | "link" => true
      | "meta" => true
      | "param" => true
      | "source" => true
      | "track" => true
      | "wbr" => true
      | _ => false

  (* WHATWG section 13.3 elements serialized without a closing tag (the 14 modern
     void elements plus legacy basefont, bgsound, frame, and keygen). *)
  fun isSerialVoidElement name =
    isVoidElement name orelse
    (case lowerStr name of
         "basefont" => true
       | "bgsound" => true
       | "frame" => true
       | "keygen" => true
       | _ => false)

  (* WHATWG section 13.1.6 / 13.2.5.42 comment breakout safety check. *)
  fun isSafeCommentText (s : string) : bool =
    not (String.isPrefix ">" s
         orelse String.isPrefix "->" s
         orelse String.isSubstring "<!--" s
         orelse String.isSubstring "-->" s
         orelse String.isSubstring "--!>" s
         orelse String.isSuffix "<!-" s)

  (* WHATWG section 13.2.5.72-73 valid HTML processing instruction target. *)
  fun isValidHtmlPiTarget (target : string) : bool =
    let
      fun isStart c = Ascii.isAlpha c orelse c = #"_"
      fun isRest c = Ascii.isAlphaNum c orelse c = #"-" orelse c = #"_"
      val lowered = lowerStr target
    in
      String.size target > 0
      andalso isStart (String.sub (target, 0))
      andalso CharVector.all isRest target
      andalso lowered <> "xml"
      andalso lowered <> "xml-stylesheet"
    end

  fun isRawTextElement name =
    case lowerStr name of
        "style" => true
      | "xmp" => true
      | "iframe" => true
      | "noembed" => true
      | "noframes" => true
      | _ => false

  fun isRcdataElement name =
    case lowerStr name of
        "title" => true
      | "textarea" => true
      | _ => false

  fun isScriptElement name =
    lowerStr name = "script"

  fun isPlaintextElement name =
    lowerStr name = "plaintext"

  fun isBooleanAttr name =
    case lowerStr name of
        "allowfullscreen" => true
      | "async" => true
      | "autofocus" => true
      | "autoplay" => true
      | "checked" => true
      | "controls" => true
      | "default" => true
      | "defer" => true
      | "disabled" => true
      | "formnovalidate" => true
      | "hidden" => true
      | "inert" => true
      | "ismap" => true
      | "itemscope" => true
      | "loop" => true
      | "multiple" => true
      | "muted" => true
      | "nomodule" => true
      | "novalidate" => true
      | "open" => true
      | "playsinline" => true
      | "readonly" => true
      | "required" => true
      | "reversed" => true
      | "selected" => true
      | _ => false

  fun lookupWindows1252 cp =
    case cp of
        0x80 => SOME 0x20AC
      | 0x82 => SOME 0x201A
      | 0x83 => SOME 0x0192
      | 0x84 => SOME 0x201E
      | 0x85 => SOME 0x2026
      | 0x86 => SOME 0x2020
      | 0x87 => SOME 0x2021
      | 0x88 => SOME 0x02C6
      | 0x89 => SOME 0x2030
      | 0x8A => SOME 0x0160
      | 0x8B => SOME 0x2039
      | 0x8C => SOME 0x0152
      | 0x8E => SOME 0x017D
      | 0x91 => SOME 0x2018
      | 0x92 => SOME 0x2019
      | 0x93 => SOME 0x201C
      | 0x94 => SOME 0x201D
      | 0x95 => SOME 0x2022
      | 0x96 => SOME 0x2013
      | 0x97 => SOME 0x2014
      | 0x98 => SOME 0x02DC
      | 0x99 => SOME 0x2122
      | 0x9A => SOME 0x0161
      | 0x9B => SOME 0x203A
      | 0x9C => SOME 0x0153
      | 0x9E => SOME 0x017E
      | 0x9F => SOME 0x0178
      | _ => NONE
  (* WHATWG section 13.2.6.5: the 37 SVG element names whose case the parser restores. *)
  fun adjustSvgTagName (n : string) : string =
    case n of
        "altglyph" => "altGlyph"
      | "altglyphdef" => "altGlyphDef"
      | "altglyphitem" => "altGlyphItem"
      | "animatecolor" => "animateColor"
      | "animatemotion" => "animateMotion"
      | "animatetransform" => "animateTransform"
      | "clippath" => "clipPath"
      | "feblend" => "feBlend"
      | "fecolormatrix" => "feColorMatrix"
      | "fecomponenttransfer" => "feComponentTransfer"
      | "fecomposite" => "feComposite"
      | "feconvolvematrix" => "feConvolveMatrix"
      | "fediffuselighting" => "feDiffuseLighting"
      | "fedisplacementmap" => "feDisplacementMap"
      | "fedistantlight" => "feDistantLight"
      | "fedropshadow" => "feDropShadow"
      | "feflood" => "feFlood"
      | "fefunca" => "feFuncA"
      | "fefuncb" => "feFuncB"
      | "fefuncg" => "feFuncG"
      | "fefuncr" => "feFuncR"
      | "fegaussianblur" => "feGaussianBlur"
      | "feimage" => "feImage"
      | "femerge" => "feMerge"
      | "femergenode" => "feMergeNode"
      | "femorphology" => "feMorphology"
      | "feoffset" => "feOffset"
      | "fepointlight" => "fePointLight"
      | "fespecularlighting" => "feSpecularLighting"
      | "fespotlight" => "feSpotLight"
      | "fetile" => "feTile"
      | "feturbulence" => "feTurbulence"
      | "foreignobject" => "foreignObject"
      | "glyphref" => "glyphRef"
      | "lineargradient" => "linearGradient"
      | "radialgradient" => "radialGradient"
      | "textpath" => "textPath"
      | _ => n

  (* WHATWG section 13.2.6.5 "adjust SVG attributes": the 58 SVG attribute names whose case the parser restores. *)
  fun adjustSvgAttrName (n : string) : string =
    case n of
        "attributename" => "attributeName"
      | "attributetype" => "attributeType"
      | "basefrequency" => "baseFrequency"
      | "baseprofile" => "baseProfile"
      | "calcmode" => "calcMode"
      | "clippathunits" => "clipPathUnits"
      | "diffuseconstant" => "diffuseConstant"
      | "edgemode" => "edgeMode"
      | "filterunits" => "filterUnits"
      | "glyphref" => "glyphRef"
      | "gradienttransform" => "gradientTransform"
      | "gradientunits" => "gradientUnits"
      | "kernelmatrix" => "kernelMatrix"
      | "kernelunitlength" => "kernelUnitLength"
      | "keypoints" => "keyPoints"
      | "keysplines" => "keySplines"
      | "keytimes" => "keyTimes"
      | "lengthadjust" => "lengthAdjust"
      | "limitingconeangle" => "limitingConeAngle"
      | "markerheight" => "markerHeight"
      | "markerunits" => "markerUnits"
      | "markerwidth" => "markerWidth"
      | "maskcontentunits" => "maskContentUnits"
      | "maskunits" => "maskUnits"
      | "numoctaves" => "numOctaves"
      | "pathlength" => "pathLength"
      | "patterncontentunits" => "patternContentUnits"
      | "patterntransform" => "patternTransform"
      | "patternunits" => "patternUnits"
      | "pointsatx" => "pointsAtX"
      | "pointsaty" => "pointsAtY"
      | "pointsatz" => "pointsAtZ"
      | "preservealpha" => "preserveAlpha"
      | "preserveaspectratio" => "preserveAspectRatio"
      | "primitiveunits" => "primitiveUnits"
      | "refx" => "refX"
      | "refy" => "refY"
      | "repeatcount" => "repeatCount"
      | "repeatdur" => "repeatDur"
      | "requiredextensions" => "requiredExtensions"
      | "requiredfeatures" => "requiredFeatures"
      | "specularconstant" => "specularConstant"
      | "specularexponent" => "specularExponent"
      | "spreadmethod" => "spreadMethod"
      | "startoffset" => "startOffset"
      | "stddeviation" => "stdDeviation"
      | "stitchtiles" => "stitchTiles"
      | "surfacescale" => "surfaceScale"
      | "systemlanguage" => "systemLanguage"
      | "tablevalues" => "tableValues"
      | "targetx" => "targetX"
      | "targety" => "targetY"
      | "textlength" => "textLength"
      | "viewbox" => "viewBox"
      | "viewtarget" => "viewTarget"
      | "xchannelselector" => "xChannelSelector"
      | "ychannelselector" => "yChannelSelector"
      | "zoomandpan" => "zoomAndPan"
      | _ => n

end
