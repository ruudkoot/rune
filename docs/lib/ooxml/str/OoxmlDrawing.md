# structure OoxmlDrawing

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlDrawing**

|  |  |
| --- | --- |
| Signature | [`OOXML_DRAWING`](../sig/OOXML_DRAWING.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_drawing.sml](../../../../lib/ooxml/ooxml_drawing.sml) |

## Synopsis

```sml
structure OoxmlDrawing :> OOXML_DRAWING
```

DrawingML (ISO/IEC 29500-1 sections 20.1, 20.4, 20.5, 21.4) and Part 4 VML
(docs/plans/lib/ooxml.md, M4).

## Members

What each means is on [`OOXML_DRAWING`](../sig/OOXML_DRAWING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cell_marker`](../sig/OOXML_DRAWING.md#type-cell_marker) | `{col : int, colOff : IntInf.int, row : int, rowOff : IntInf.int}` |
| datatype | [`fill`](../sig/OOXML_DRAWING.md#type-fill) | `NoFill` &#124; `SolidFill` &#124; `GradFill` &#124; `BlipFill` &#124; `PattFill` &#124; `GrpFill` |
| datatype | [`geometry`](../sig/OOXML_DRAWING.md#type-geometry) | `PresetGeom` &#124; `CustomGeom` |
| type | [`line_props`](../sig/OOXML_DRAWING.md#type-line_props) | `{cap : string option, dash : string option, fill : fill option, headEnd : string option, join : string option, tailEnd : string option, width : IntInf.int option}` |
| datatype | [`shape_node`](../sig/OOXML_DRAWING.md#type-shape_node) | `Shape` &#124; `Picture` &#124; `Connector` &#124; `Group` &#124; `TableGraphic` &#124; `ChartGraphic` &#124; `SmartArtGraphic` &#124; `OtherGraphic` |
| type | [`shape_props`](../sig/OOXML_DRAWING.md#type-shape_props) | `{fill : fill option, geometry : geometry option, has3d : bool, line : line_props option, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, xfrm : xfrm option}` |
| datatype | [`sheet_anchor`](../sig/OOXML_DRAWING.md#type-sheet_anchor) | `TwoCellAnchor` &#124; `OneCellAnchor` &#124; `AbsoluteAnchor` |
| type | [`text_body`](../sig/OOXML_DRAWING.md#type-text_body) | `{paragraphs : text_para list, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option}` |
| type | [`text_para`](../sig/OOXML_DRAWING.md#type-text_para) | `{align : string option, level : int, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, runs : text_run list}` |
| type | [`text_run`](../sig/OOXML_DRAWING.md#type-text_run) | `{bold : bool option, color : OoxmlColor.color_spec option, fontLatin : string option, fontSizePt : real option, hyperlinkRelId : string option, italic : bool option, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, text : string, underline : string option}` |
| type | [`vml_shape`](../sig/OOXML_DRAWING.md#type-vml_shape) | `{id : string option, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, shapeType : string option, style : string option, text : string option}` |
| datatype | [`word_drawing`](../sig/OOXML_DRAWING.md#type-word_drawing) | `WpInline` &#124; `WpAnchor` |
| type | [`xfrm`](../sig/OOXML_DRAWING.md#type-xfrm) | `{extCx : IntInf.int, extCy : IntInf.int, flipH : bool, flipV : bool, offX : IntInf.int, offY : IntInf.int, rotDeg : real}` |
| val | [`evalPresetGeometry`](../sig/OOXML_DRAWING.md#val-evalpresetgeometry) | `{guides : (string * IntInf.int) list, height : real, name : string, width : real} -> Geom2d.segment list list option` |
| val | [`extractText`](../sig/OOXML_DRAWING.md#val-extracttext) | `text_body -> string` |
| val | [`parseShapeNode`](../sig/OOXML_DRAWING.md#val-parseshapenode) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> shape_node option` |
| val | [`parseShapeProps`](../sig/OOXML_DRAWING.md#val-parseshapeprops) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> shape_props` |
| val | [`parseSheetDrawing`](../sig/OOXML_DRAWING.md#val-parsesheetdrawing) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> sheet_anchor list` |
| val | [`parseTextBody`](../sig/OOXML_DRAWING.md#val-parsetextbody) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> text_body` |
| val | [`parseVmlShapes`](../sig/OOXML_DRAWING.md#val-parsevmlshapes) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> vml_shape list` |
| val | [`parseWordDrawing`](../sig/OOXML_DRAWING.md#val-parseworddrawing) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> word_drawing option` |
| val | [`parseXfrm`](../sig/OOXML_DRAWING.md#val-parsexfrm) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> xfrm` |
| val | [`probeImageEmu`](../sig/OOXML_DRAWING.md#val-probeimageemu) | `Word8Vector.vector -> {contentType : string, cx : IntInf.int, cy : IntInf.int, extension : string} option` |
| val | [`writeSheetDrawing`](../sig/OOXML_DRAWING.md#val-writesheetdrawing) | `OoxmlNs.conformance -> sheet_anchor list -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`writeWordDrawing`](../sig/OOXML_DRAWING.md#val-writeworddrawing) | `OoxmlNs.conformance -> word_drawing -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_drawing.sml; do not edit.</sub>
