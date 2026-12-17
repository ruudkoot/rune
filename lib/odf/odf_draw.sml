(* OASIS ODF Part 3 section 10 Drawing Shapes & 3D Scenes bridging lib/svg,
   lib/geom2d, lib/geom3d, and lib/png/jpeg/tiff (docs/plans/lib/odf.md, M9).

   Implements: ODF_DRAW *)
structure OdfDraw :> ODF_DRAW =
struct
  type box_mm = {x : real, y : real, width : real, height : real}

  datatype shape =
      Rect of {name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}
    | Ellipse of {name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}
    | Line of {name : string option, x1 : real, y1 : real, x2 : real, y2 : real, raw : Xml.element option}
    | Path of {name : string option, box : box_mm, viewBox : string option, svgD : string, segs : Geom2d.segment list, raw : Xml.element option}
    | CustomShape of {name : string option, box : box_mm, shapeType : string option, text : string option, raw : Xml.element option}
    | Frame of {
        name : string option,
        styleName : string option,
        presentationClass : string option,
        box : box_mm,
        text : string option,
        imageHref : string option,
        objectHref : string option,
        tableXml : Xml.element option,
        raw : Xml.element option
      }
    | Group of {name : string option, children : shape list, raw : Xml.element option}
    | Scene3d of {name : string option, box : box_mm, cameraPos : Geom3d.vec3 option, raw : Xml.element}
    | OtherShape of Xml.element

  fun attrQ (el, ns, loc) = Xml.attrValQ (el, {uri = SOME ns, localName = loc})
  fun lenMm (el, ns, loc) =
    case Option.mapPartial OdfUnit.parseLength (attrQ (el, ns, loc)) of
      SOME l => OdfUnit.toMm l
    | NONE => 0.0

  fun parseBox (el : Xml.element) : box_mm = {
    x = lenMm (el, OdfNs.nsSvg, "x"),
    y = lenMm (el, OdfNs.nsSvg, "y"),
    width = lenMm (el, OdfNs.nsSvg, "width"),
    height = lenMm (el, OdfNs.nsSvg, "height")
  }

  fun collectTextParas (el : Xml.element) : string option =
    let
      val ps =
        List.mapPartial (fn ch =>
          if #uri (#name ch) = SOME OdfNs.nsText andalso (#localName (#name ch) = "p" orelse #localName (#name ch) = "h") then
            SOME (Xml.textContent ch)
          else NONE) (Xml.childElements el)
    in
      if null ps then NONE else SOME (String.concatWith "\n" ps)
    end

  fun parseVec3 (raw : string) : Geom3d.vec3 option =
    let
      val cleaned = String.translate (fn #"(" => " " | #")" => " " | c => String.str c) raw
      val toks = String.tokens Char.isSpace cleaned
      fun toR s = Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) s)
    in
      case toks of
        [a, b, c] =>
          (case (toR a, toR b, toR c) of
             (SOME x, SOME y, SOME z) => SOME {dx = x, dy = y, dz = z}
           | _ => NONE)
      | _ => NONE
    end

  fun parseShapeElem (el : Xml.element) : shape option =
    let
      val uri = Option.getOpt (#uri (#name el), "")
      val loc = #localName (#name el)
      val nm = attrQ (el, OdfNs.nsDraw, "name")
      val st = attrQ (el, OdfNs.nsDraw, "style-name")
    in
      if uri = OdfNs.nsDraw then
        case loc of
          "rect" => SOME (Rect {name = nm, styleName = st, box = parseBox el, text = collectTextParas el, raw = SOME el})
        | "ellipse" => SOME (Ellipse {name = nm, styleName = st, box = parseBox el, text = collectTextParas el, raw = SOME el})
        | "circle" => SOME (Ellipse {name = nm, styleName = st, box = parseBox el, text = collectTextParas el, raw = SOME el})
        | "line" =>
            SOME (Line {
              name = nm,
              x1 = lenMm (el, OdfNs.nsSvg, "x1"), y1 = lenMm (el, OdfNs.nsSvg, "y1"),
              x2 = lenMm (el, OdfNs.nsSvg, "x2"), y2 = lenMm (el, OdfNs.nsSvg, "y2"),
              raw = SOME el
            })
        | "path" =>
            let
              val dStr = Option.getOpt (attrQ (el, OdfNs.nsSvg, "d"), "")
              val segs =
                (List.concat (SvgPath.toSubpaths (SvgPath.parse dStr)))
                handle _ => []
            in
              SOME (Path {name = nm, box = parseBox el, viewBox = attrQ (el, OdfNs.nsSvg, "viewBox"),
                          svgD = dStr, segs = segs, raw = SOME el})
            end
        | "custom-shape" =>
            let
              val stype =
                Option.mapPartial (fn eg => attrQ (eg, OdfNs.nsDraw, "type"))
                  (Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "enhanced-geometry"}))
            in
              SOME (CustomShape {name = nm, box = parseBox el, shapeType = stype, text = collectTextParas el, raw = SOME el})
            end
        | "frame" =>
            let
              val txt =
                case Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "text-box"}) of
                  SOME tb => collectTextParas tb
                | NONE => NONE
              val imgHref =
                Option.mapPartial (fn im => attrQ (im, OdfNs.nsXlink, "href"))
                  (Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "image"}))
              val objHref =
                Option.mapPartial (fn ob => attrQ (ob, OdfNs.nsXlink, "href"))
                  (Xml.findChild (el, {uri = SOME OdfNs.nsDraw, localName = "object"}))
              val tblXml = Xml.findChild (el, {uri = SOME OdfNs.nsTable, localName = "table"})
            in
              SOME (Frame {
                name = nm, styleName = st,
                presentationClass = attrQ (el, OdfNs.nsPresentation, "class"),
                box = parseBox el, text = txt, imageHref = imgHref, objectHref = objHref,
                tableXml = tblXml, raw = SOME el
              })
            end
        | "g" => SOME (Group {name = nm, children = parseShapes el, raw = SOME el})
        | _ => SOME (OtherShape el)
      else if uri = OdfNs.nsDr3d andalso loc = "scene" then
        SOME (Scene3d {
          name = nm, box = parseBox el,
          cameraPos = Option.mapPartial parseVec3 (attrQ (el, OdfNs.nsDr3d, "vrp")),
          raw = el
        })
      else NONE
    end

  and parseShapes (container : Xml.element) : shape list =
    List.mapPartial parseShapeElem (Xml.childElements container)

  fun extractShapeText (sh : shape) : string =
    case sh of
      Rect {text, ...} => Option.getOpt (text, "")
    | Ellipse {text, ...} => Option.getOpt (text, "")
    | CustomShape {text, ...} => Option.getOpt (text, "")
    | Frame {text, ...} => Option.getOpt (text, "")
    | Group {children, ...} =>
        String.concatWith "\n" (List.filter (fn s => s <> "") (List.map extractShapeText children))
    | _ => ""

  fun probeImageMm (bv : Word8Vector.vector) : {mediaType : string, extension : string, widthMm : real, heightMm : real} option =
    let
      fun pxToMm px = Real.fromInt px * (25.4 / 96.0)
      val n = Word8Vector.length bv
    in
      if n >= 8 andalso Word8Vector.sub (bv, 0) = 0wx89 andalso Word8Vector.sub (bv, 1) = 0wx50 then
        (let val h = Png.inspectHeader bv
         in SOME {mediaType = "image/png", extension = "png", widthMm = pxToMm (#width h), heightMm = pxToMm (#height h)} end
         handle _ => NONE)
      else if n >= 2 andalso Word8Vector.sub (bv, 0) = 0wxFF andalso Word8Vector.sub (bv, 1) = 0wxD8 then
        (let val h = Jpeg.inspectHeader bv
         in SOME {mediaType = "image/jpeg", extension = "jpg", widthMm = pxToMm (#width h), heightMm = pxToMm (#height h)} end
         handle _ => NONE)
      else if n >= 4 andalso ((Word8Vector.sub (bv, 0) = 0wx49 andalso Word8Vector.sub (bv, 1) = 0wx49)
                              orelse (Word8Vector.sub (bv, 0) = 0wx4D andalso Word8Vector.sub (bv, 1) = 0wx4D)) then
        (let val hs = Tiff.inspectHeaders bv
         in
           if Vector.length hs > 0 then
             let val h = Vector.sub (hs, 0)
             in SOME {mediaType = "image/tiff", extension = "tif", widthMm = pxToMm (#width h), heightMm = pxToMm (#height h)} end
           else NONE
         end
         handle _ => NONE)
      else NONE
    end
end
