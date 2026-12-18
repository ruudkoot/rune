(* DrawingML (ISO/IEC 29500-1 sections 20.1, 20.4, 20.5, 21.4) and Part 4 VML:
   fills, lines, effects, transforms, preset & custom geometry (`lib/geom2d`),
   3D scene flags, text bodies, shapes, pictures (`lib/png`/`jpeg`/`tiff` EMU
   probing), groups, connectors, DrawingML tables, SmartArt, Word/Excel
   anchors, and legacy VML.

   Area: Data formats *)
signature OOXML_DRAWING =
sig
  (* 2D shape transform (`a:xfrm` / `p:xfrm`). *)
  type xfrm = {
    offX : OoxmlUnit.emu,
    offY : OoxmlUnit.emu,
    extCx : OoxmlUnit.emu,
    extCy : OoxmlUnit.emu,
    rotDeg : real,
    flipH : bool,
    flipV : bool
  }

  (* DrawingML fill properties (`noFill`, `solidFill`, `gradFill`, `blipFill`, `pattFill`, `grpFill`). *)
  datatype fill =
      NoFill
    | SolidFill of OoxmlColor.color_spec
    | GradFill of {
        stops : (real * OoxmlColor.color_spec) list,
        angleDeg : real option,
        pathKind : string option
      }
    | BlipFill of {
        embedRelId : string option,
        linkRelId : string option,
        svgRelId : string option,
        stretch : bool
      }
    | PattFill of {preset : string, fg : OoxmlColor.color_spec option, bg : OoxmlColor.color_spec option}
    | GrpFill

  (* DrawingML stroke/line properties (`a:ln`). *)
  type line_props = {
    width : OoxmlUnit.emu option,
    fill : fill option,
    dash : string option,
    cap : string option,
    join : string option,
    headEnd : string option,
    tailEnd : string option
  }

  (* Shape geometry (`a:prstGeom` or `a:custGeom` bridged to `lib/geom2d`). *)
  datatype geometry =
      PresetGeom of {name : string, guides : (string * IntInf.int) list}
    | CustomGeom of {paths : Geom2d.segment list list, raw : Xml.element}

  (* Shape visual properties (`spPr`). *)
  type shape_props = {
    xfrm : xfrm option,
    geometry : geometry option,
    fill : fill option,
    line : line_props option,
    has3d : bool,
    raw : Xml.element option
  }

  (* One text run inside a DrawingML text body (`a:r` / `a:fld`). *)
  type text_run = {
    text : string,
    bold : bool option,
    italic : bool option,
    underline : string option,
    fontSizePt : real option,
    fontLatin : string option,
    color : OoxmlColor.color_spec option,
    hyperlinkRelId : string option,
    raw : Xml.element option
  }

  (* One paragraph inside a DrawingML text body (`a:p`). *)
  type text_para = {
    align : string option,
    level : int,
    runs : text_run list,
    raw : Xml.element option
  }

  (* DrawingML text body (`a:txBody` / `p:txBody`). *)
  type text_body = {
    paragraphs : text_para list,
    raw : Xml.element option
  }

  (* A node in a DrawingML / PresentationML / SpreadsheetDrawing shape tree. *)
  datatype shape_node =
      Shape of {id : int, name : string, descr : string, spPr : shape_props, txBody : text_body option, raw : Xml.element option}
    | Picture of {id : int, name : string, descr : string, blip : fill, spPr : shape_props, raw : Xml.element option}
    | Connector of {id : int, name : string, spPr : shape_props, raw : Xml.element option}
    | Group of {id : int, name : string, xfrm : xfrm option, children : shape_node list, raw : Xml.element option}
    | TableGraphic of {id : int, name : string, xfrm : xfrm option, rows : text_body list list, raw : Xml.element option}
    | ChartGraphic of {id : int, name : string, xfrm : xfrm option, chartRelId : string, raw : Xml.element option}
    | SmartArtGraphic of {id : int, name : string, xfrm : xfrm option, dataRelId : string option, layoutRelId : string option, raw : Xml.element option}
    | OtherGraphic of {id : int, name : string, xfrm : xfrm option, raw : Xml.element}

  (* WordprocessingDrawing inline or anchored drawing (`wp:inline` / `wp:anchor`). *)
  datatype word_drawing =
      WpInline of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}
    | WpAnchor of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, behindDoc : bool, wrapKind : string, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}

  (* SpreadsheetDrawing cell anchor coordinate. *)
  type cell_marker = {col : int, colOff : OoxmlUnit.emu, row : int, rowOff : OoxmlUnit.emu}

  (* SpreadsheetDrawing anchor (`xdr:twoCellAnchor`, `oneCellAnchor`, `absoluteAnchor`). *)
  datatype sheet_anchor =
      TwoCellAnchor of {from : cell_marker, to : cell_marker, content : shape_node, raw : Xml.element option}
    | OneCellAnchor of {from : cell_marker, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}
    | AbsoluteAnchor of {x : OoxmlUnit.emu, y : OoxmlUnit.emu, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}

  (* Part 4 Legacy VML shape representation (e.g. Excel legacy comments and Word `w:pict`). *)
  type vml_shape = {
    id : string option,
    shapeType : string option,
    style : string option,
    text : string option,
    raw : Xml.element
  }

  (* `evalPresetGeometry spec` evaluates DrawingML preset geometry into `Geom2d.segment list list`. *)
  val evalPresetGeometry : {name : string, guides : (string * IntInf.int) list, width : real, height : real} -> Geom2d.segment list list option

  (* `probeImageEmu bytes` inspects PNG, JPEG, or TIFF bytes via `lib/png`/`lib/jpeg`/`lib/tiff` to compute EMU extents. *)
  val probeImageEmu : Word8Vector.vector -> {contentType : string, extension : string, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu} option

  (* `parseXfrm el` parses `a:xfrm` / `p:xfrm`. *)
  val parseXfrm : Xml.element -> xfrm

  (* `parseShapeProps el` parses `spPr`. *)
  val parseShapeProps : Xml.element -> shape_props

  (* `parseTextBody el` parses `a:txBody` / `p:txBody`. *)
  val parseTextBody : Xml.element -> text_body

  (* `parseShapeNode el` parses one `sp`/`pic`/`cxnSp`/`grpSp`/`graphicFrame` element. *)
  val parseShapeNode : Xml.element -> shape_node option

  (* `parseWordDrawing el` parses `w:drawing` / `wp:inline` / `wp:anchor`. *)
  val parseWordDrawing : Xml.element -> word_drawing option

  (* `writeWordDrawing conf wd` serializes `wd` into a schema-valid `<w:drawing>` element. *)
  val writeWordDrawing : OoxmlNs.conformance -> word_drawing -> Xml.element

  (* `parseSheetDrawing doc` parses `xl/drawings/drawingN.xml`. *)
  val parseSheetDrawing : Xml.document -> sheet_anchor list

  (* `writeSheetDrawing conf anchors` serializes `anchors` into `xdr:wsDr`. *)
  val writeSheetDrawing : OoxmlNs.conformance -> sheet_anchor list -> Xml.document

  (* `parseVmlShapes doc` extracts legacy Part 4 VML shapes from `.vml` or `<w:pict>`. *)
  val parseVmlShapes : Xml.document -> vml_shape list

  (* `extractText body` extracts plain text paragraphs joined by newlines from `body`. *)
  val extractText : text_body -> string
end
