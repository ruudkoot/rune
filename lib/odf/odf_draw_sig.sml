(* OASIS ODF Part 3 section 10 Drawing Shapes and 3D Scenes (`draw:*`, `dr3d:*`),
   bridging `svg:d` to `lib/svg` `SvgPath` / `lib/geom2d`, `dr3d:scene` to
   `lib/geom3d`, and raster images to `lib/png`/`lib/jpeg`/`lib/tiff`.

   Area: Data formats *)
signature ODF_DRAW =
sig
  (* Axis-aligned shape bounding box in millimeters. *)
  type box_mm = {x : real, y : real, width : real, height : real}

  (* Typed ODF drawing / presentation shape. *)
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

  (* `parseShapes container` parses all `draw:*` and `dr3d:*` child shapes of `container`. *)
  val parseShapes : Xml.element -> shape list

  (* `extractShapeText sh` extracts all plain text contained in `sh` (recursing into groups). *)
  val extractShapeText : shape -> string

  (* `probeImageMm bytes` inspects PNG, JPEG, or TIFF bytes and returns media type,
     file extension, and natural size in millimeters (assuming 96 DPI). *)
  val probeImageMm : Word8Vector.vector -> {
    mediaType : string,
    extension : string,
    widthMm : real,
    heightMm : real
  } option
end
