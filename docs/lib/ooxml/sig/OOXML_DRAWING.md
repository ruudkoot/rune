# signature OOXML_DRAWING

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_DRAWING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_drawing\_sig.sml](../../../../lib/ooxml/ooxml_drawing_sig.sml) |

## Synopsis

```sml
signature OOXML_DRAWING
structure OoxmlDrawing :> OOXML_DRAWING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlDrawing`](../str/OoxmlDrawing.md) | DrawingML (ISO/IEC 29500-1 sections 20.1, 20.4, 20.5, 21.4) and Part 4 VML (docs/plans/lib/ooxml.md, M4). | [lib/ooxml/ooxml\_drawing.sml](../../../../lib/ooxml/ooxml_drawing.sml) |

DrawingML (ISO/IEC 29500-1 sections 20.1, 20.4, 20.5, 21.4) and Part 4 VML:
fills, lines, effects, transforms, preset &amp; custom geometry (`lib/geom2d`),
3D scene flags, text bodies, shapes, pictures (`lib/png`/`jpeg`/`tiff` EMU
probing), groups, connectors, DrawingML tables, SmartArt, Word/Excel
anchors, and legacy VML.

## Interface

<pre>
signature OOXML_DRAWING =
sig
  type <a href="#type-xfrm">xfrm</a> = {
    <a href="#fld-xfrm.offx">offX</a> : OoxmlUnit.emu,
    <a href="#fld-xfrm.offy">offY</a> : OoxmlUnit.emu,
    <a href="#fld-xfrm.extcx">extCx</a> : OoxmlUnit.emu,
    <a href="#fld-xfrm.extcy">extCy</a> : OoxmlUnit.emu,
    <a href="#fld-xfrm.rotdeg">rotDeg</a> : real,
    <a href="#fld-xfrm.fliph">flipH</a> : bool,
    <a href="#fld-xfrm.flipv">flipV</a> : bool
  }
  datatype <a href="#type-fill">fill</a> =
      <a href="#con-nofill">NoFill</a>
    | <a href="#con-solidfill">SolidFill</a> of OoxmlColor.color_spec
    | <a href="#con-gradfill">GradFill</a> of {
        <a href="#fld-gradfill.stops">stops</a> : (real * OoxmlColor.color_spec) list,
        <a href="#fld-gradfill.angledeg">angleDeg</a> : real option,
        <a href="#fld-gradfill.pathkind">pathKind</a> : string option
      }
    | <a href="#con-blipfill">BlipFill</a> of {
        <a href="#fld-blipfill.embedrelid">embedRelId</a> : string option,
        <a href="#fld-blipfill.linkrelid">linkRelId</a> : string option,
        <a href="#fld-blipfill.svgrelid">svgRelId</a> : string option,
        <a href="#fld-blipfill.stretch">stretch</a> : bool
      }
    | <a href="#con-pattfill">PattFill</a> of {<a href="#fld-pattfill.preset">preset</a> : string, <a href="#fld-pattfill.fg">fg</a> : OoxmlColor.color_spec option, <a href="#fld-pattfill.bg">bg</a> : OoxmlColor.color_spec option}
    | <a href="#con-grpfill">GrpFill</a>
  type <a href="#type-line_props">line_props</a> = {
    <a href="#fld-line_props.width">width</a> : OoxmlUnit.emu option,
    <a href="#fld-line_props.fill">fill</a> : fill option,
    <a href="#fld-line_props.dash">dash</a> : string option,
    <a href="#fld-line_props.cap">cap</a> : string option,
    <a href="#fld-line_props.join">join</a> : string option,
    <a href="#fld-line_props.headend">headEnd</a> : string option,
    <a href="#fld-line_props.tailend">tailEnd</a> : string option
  }
  datatype <a href="#type-geometry">geometry</a> =
      <a href="#con-presetgeom">PresetGeom</a> of {<a href="#fld-presetgeom.name">name</a> : string, <a href="#fld-presetgeom.guides">guides</a> : (string * IntInf.int) list}
    | <a href="#con-customgeom">CustomGeom</a> of {<a href="#fld-customgeom.paths">paths</a> : Geom2d.segment list list, <a href="#fld-customgeom.raw">raw</a> : Xml.element}
  type <a href="#type-shape_props">shape_props</a> = {
    <a href="#fld-shape_props.xfrm">xfrm</a> : xfrm option,
    <a href="#fld-shape_props.geometry">geometry</a> : geometry option,
    <a href="#fld-shape_props.fill">fill</a> : fill option,
    <a href="#fld-shape_props.line">line</a> : line_props option,
    <a href="#fld-shape_props.has3d">has3d</a> : bool,
    <a href="#fld-shape_props.raw">raw</a> : Xml.element option
  }
  type <a href="#type-text_run">text_run</a> = {
    <a href="#fld-text_run.text">text</a> : string,
    <a href="#fld-text_run.bold">bold</a> : bool option,
    <a href="#fld-text_run.italic">italic</a> : bool option,
    <a href="#fld-text_run.underline">underline</a> : string option,
    <a href="#fld-text_run.fontsizept">fontSizePt</a> : real option,
    <a href="#fld-text_run.fontlatin">fontLatin</a> : string option,
    <a href="#fld-text_run.color">color</a> : OoxmlColor.color_spec option,
    <a href="#fld-text_run.hyperlinkrelid">hyperlinkRelId</a> : string option,
    <a href="#fld-text_run.raw">raw</a> : Xml.element option
  }
  type <a href="#type-text_para">text_para</a> = {
    <a href="#fld-text_para.align">align</a> : string option,
    <a href="#fld-text_para.level">level</a> : int,
    <a href="#fld-text_para.runs">runs</a> : text_run list,
    <a href="#fld-text_para.raw">raw</a> : Xml.element option
  }
  type <a href="#type-text_body">text_body</a> = {
    <a href="#fld-text_body.paragraphs">paragraphs</a> : text_para list,
    <a href="#fld-text_body.raw">raw</a> : Xml.element option
  }
  datatype <a href="#type-shape_node">shape_node</a> =
      <a href="#con-shape">Shape</a> of {<a href="#fld-shape.id">id</a> : int, <a href="#fld-shape.name">name</a> : string, <a href="#fld-shape.descr">descr</a> : string, <a href="#fld-shape.sppr">spPr</a> : shape_props, <a href="#fld-shape.txbody">txBody</a> : text_body option, <a href="#fld-shape.raw">raw</a> : Xml.element option}
    | <a href="#con-picture">Picture</a> of {<a href="#fld-picture.id">id</a> : int, <a href="#fld-picture.name">name</a> : string, <a href="#fld-picture.descr">descr</a> : string, <a href="#fld-picture.blip">blip</a> : fill, <a href="#fld-picture.sppr">spPr</a> : shape_props, <a href="#fld-picture.raw">raw</a> : Xml.element option}
    | <a href="#con-connector">Connector</a> of {<a href="#fld-connector.id">id</a> : int, <a href="#fld-connector.name">name</a> : string, <a href="#fld-connector.sppr">spPr</a> : shape_props, <a href="#fld-connector.raw">raw</a> : Xml.element option}
    | <a href="#con-group">Group</a> of {<a href="#fld-group.id">id</a> : int, <a href="#fld-group.name">name</a> : string, <a href="#fld-group.xfrm">xfrm</a> : xfrm option, <a href="#fld-group.children">children</a> : shape_node list, <a href="#fld-group.raw">raw</a> : Xml.element option}
    | <a href="#con-tablegraphic">TableGraphic</a> of {<a href="#fld-tablegraphic.id">id</a> : int, <a href="#fld-tablegraphic.name">name</a> : string, <a href="#fld-tablegraphic.xfrm">xfrm</a> : xfrm option, <a href="#fld-tablegraphic.rows">rows</a> : text_body list list, <a href="#fld-tablegraphic.raw">raw</a> : Xml.element option}
    | <a href="#con-chartgraphic">ChartGraphic</a> of {<a href="#fld-chartgraphic.id">id</a> : int, <a href="#fld-chartgraphic.name">name</a> : string, <a href="#fld-chartgraphic.xfrm">xfrm</a> : xfrm option, <a href="#fld-chartgraphic.chartrelid">chartRelId</a> : string, <a href="#fld-chartgraphic.raw">raw</a> : Xml.element option}
    | <a href="#con-smartartgraphic">SmartArtGraphic</a> of {<a href="#fld-smartartgraphic.id">id</a> : int, <a href="#fld-smartartgraphic.name">name</a> : string, <a href="#fld-smartartgraphic.xfrm">xfrm</a> : xfrm option, <a href="#fld-smartartgraphic.datarelid">dataRelId</a> : string option, <a href="#fld-smartartgraphic.layoutrelid">layoutRelId</a> : string option, <a href="#fld-smartartgraphic.raw">raw</a> : Xml.element option}
    | <a href="#con-othergraphic">OtherGraphic</a> of {<a href="#fld-othergraphic.id">id</a> : int, <a href="#fld-othergraphic.name">name</a> : string, <a href="#fld-othergraphic.xfrm">xfrm</a> : xfrm option, <a href="#fld-othergraphic.raw">raw</a> : Xml.element}
  datatype <a href="#type-word_drawing">word_drawing</a> =
      <a href="#con-wpinline">WpInline</a> of {<a href="#fld-wpinline.cx">cx</a> : OoxmlUnit.emu, <a href="#fld-wpinline.cy">cy</a> : OoxmlUnit.emu, <a href="#fld-wpinline.id">id</a> : int, <a href="#fld-wpinline.name">name</a> : string, <a href="#fld-wpinline.descr">descr</a> : string, <a href="#fld-wpinline.content">content</a> : shape_node, <a href="#fld-wpinline.raw">raw</a> : Xml.element option}
    | <a href="#con-wpanchor">WpAnchor</a> of {<a href="#fld-wpanchor.cx">cx</a> : OoxmlUnit.emu, <a href="#fld-wpanchor.cy">cy</a> : OoxmlUnit.emu, <a href="#fld-wpanchor.behinddoc">behindDoc</a> : bool, <a href="#fld-wpanchor.wrapkind">wrapKind</a> : string, <a href="#fld-wpanchor.id">id</a> : int, <a href="#fld-wpanchor.name">name</a> : string, <a href="#fld-wpanchor.descr">descr</a> : string, <a href="#fld-wpanchor.content">content</a> : shape_node, <a href="#fld-wpanchor.raw">raw</a> : Xml.element option}
  type <a href="#type-cell_marker">cell_marker</a> = {<a href="#fld-cell_marker.col">col</a> : int, <a href="#fld-cell_marker.coloff">colOff</a> : OoxmlUnit.emu, <a href="#fld-cell_marker.row">row</a> : int, <a href="#fld-cell_marker.rowoff">rowOff</a> : OoxmlUnit.emu}
  datatype <a href="#type-sheet_anchor">sheet_anchor</a> =
      <a href="#con-twocellanchor">TwoCellAnchor</a> of {<a href="#fld-twocellanchor.from">from</a> : cell_marker, <a href="#fld-twocellanchor.to">to</a> : cell_marker, <a href="#fld-twocellanchor.content">content</a> : shape_node, <a href="#fld-twocellanchor.raw">raw</a> : Xml.element option}
    | <a href="#con-onecellanchor">OneCellAnchor</a> of {<a href="#fld-onecellanchor.from">from</a> : cell_marker, <a href="#fld-onecellanchor.cx">cx</a> : OoxmlUnit.emu, <a href="#fld-onecellanchor.cy">cy</a> : OoxmlUnit.emu, <a href="#fld-onecellanchor.content">content</a> : shape_node, <a href="#fld-onecellanchor.raw">raw</a> : Xml.element option}
    | <a href="#con-absoluteanchor">AbsoluteAnchor</a> of {<a href="#fld-absoluteanchor.x">x</a> : OoxmlUnit.emu, <a href="#fld-absoluteanchor.y">y</a> : OoxmlUnit.emu, <a href="#fld-absoluteanchor.cx">cx</a> : OoxmlUnit.emu, <a href="#fld-absoluteanchor.cy">cy</a> : OoxmlUnit.emu, <a href="#fld-absoluteanchor.content">content</a> : shape_node, <a href="#fld-absoluteanchor.raw">raw</a> : Xml.element option}
  type <a href="#type-vml_shape">vml_shape</a> = {
    <a href="#fld-vml_shape.id">id</a> : string option,
    <a href="#fld-vml_shape.shapetype">shapeType</a> : string option,
    <a href="#fld-vml_shape.style">style</a> : string option,
    <a href="#fld-vml_shape.text">text</a> : string option,
    <a href="#fld-vml_shape.raw">raw</a> : Xml.element
  }
  val <a href="#val-evalpresetgeometry">evalPresetGeometry</a> : {<a href="#fld-evalpresetgeometry.name">name</a> : string, <a href="#fld-evalpresetgeometry.guides">guides</a> : (string * IntInf.int) list, <a href="#fld-evalpresetgeometry.width">width</a> : real, <a href="#fld-evalpresetgeometry.height">height</a> : real} -&gt; Geom2d.segment list list option
  val <a href="#val-probeimageemu">probeImageEmu</a> : Word8Vector.vector -&gt; {<a href="#fld-probeimageemu.contenttype">contentType</a> : string, <a href="#fld-probeimageemu.extension">extension</a> : string, <a href="#fld-probeimageemu.cx">cx</a> : OoxmlUnit.emu, <a href="#fld-probeimageemu.cy">cy</a> : OoxmlUnit.emu} option
  val <a href="#val-parsexfrm">parseXfrm</a> : Xml.element -&gt; xfrm
  val <a href="#val-parseshapeprops">parseShapeProps</a> : Xml.element -&gt; shape_props
  val <a href="#val-parsetextbody">parseTextBody</a> : Xml.element -&gt; text_body
  val <a href="#val-parseshapenode">parseShapeNode</a> : Xml.element -&gt; shape_node option
  val <a href="#val-parseworddrawing">parseWordDrawing</a> : Xml.element -&gt; word_drawing option
  val <a href="#val-writeworddrawing">writeWordDrawing</a> : OoxmlNs.conformance -&gt; word_drawing -&gt; Xml.element
  val <a href="#val-parsesheetdrawing">parseSheetDrawing</a> : Xml.document -&gt; sheet_anchor list
  val <a href="#val-writesheetdrawing">writeSheetDrawing</a> : OoxmlNs.conformance -&gt; sheet_anchor list -&gt; Xml.document
  val <a href="#val-parsevmlshapes">parseVmlShapes</a> : Xml.document -&gt; vml_shape list
  val <a href="#val-extracttext">extractText</a> : text_body -&gt; string
end
</pre>

### <a name="type-xfrm"></a>`xfrm`

```sml
type xfrm = {
  offX : OoxmlUnit.emu,
  offY : OoxmlUnit.emu,
  extCx : OoxmlUnit.emu,
  extCy : OoxmlUnit.emu,
  rotDeg : real,
  flipH : bool,
  flipV : bool
}
```

2D shape transform (`a:xfrm` / `p:xfrm`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xfrm.offx"></a>`offX` | `OoxmlUnit.emu` |  |
| <a name="fld-xfrm.offy"></a>`offY` | `OoxmlUnit.emu` |  |
| <a name="fld-xfrm.extcx"></a>`extCx` | `OoxmlUnit.emu` |  |
| <a name="fld-xfrm.extcy"></a>`extCy` | `OoxmlUnit.emu` |  |
| <a name="fld-xfrm.rotdeg"></a>`rotDeg` | `real` |  |
| <a name="fld-xfrm.fliph"></a>`flipH` | `bool` |  |
| <a name="fld-xfrm.flipv"></a>`flipV` | `bool` |  |

### <a name="type-fill"></a>`fill`

```sml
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
```

DrawingML fill properties (`noFill`, `solidFill`, `gradFill`, `blipFill`, `pattFill`, `grpFill`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nofill"></a>`NoFill` |  |  |
| <a name="con-solidfill"></a>`SolidFill` | `OoxmlColor.color_spec` |  |
| <a name="con-gradfill"></a>`GradFill` | `{ stops : (real * OoxmlColor.color_spec) list, angleDeg : real option, pathKind : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gradfill.stops"></a>`stops` | `(real * OoxmlColor.color_spec) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gradfill.angledeg"></a>`angleDeg` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gradfill.pathkind"></a>`pathKind` | `string option` |  |
| <a name="con-blipfill"></a>`BlipFill` | `{ embedRelId : string option, linkRelId : string option, svgRelId : string option, stretch : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-blipfill.embedrelid"></a>`embedRelId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-blipfill.linkrelid"></a>`linkRelId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-blipfill.svgrelid"></a>`svgRelId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-blipfill.stretch"></a>`stretch` | `bool` |  |
| <a name="con-pattfill"></a>`PattFill` | `{preset : string, fg : OoxmlColor.color_spec option, bg : OoxmlColor.color_spec option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattfill.preset"></a>`preset` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattfill.fg"></a>`fg` | `OoxmlColor.color_spec option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattfill.bg"></a>`bg` | `OoxmlColor.color_spec option` |  |
| <a name="con-grpfill"></a>`GrpFill` |  |  |

### <a name="type-line_props"></a>`line_props`

```sml
type line_props = {
  width : OoxmlUnit.emu option,
  fill : fill option,
  dash : string option,
  cap : string option,
  join : string option,
  headEnd : string option,
  tailEnd : string option
}
```

DrawingML stroke/line properties (`a:ln`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line_props.width"></a>`width` | `OoxmlUnit.emu option` |  |
| <a name="fld-line_props.fill"></a>`fill` | `fill option` |  |
| <a name="fld-line_props.dash"></a>`dash` | `string option` |  |
| <a name="fld-line_props.cap"></a>`cap` | `string option` |  |
| <a name="fld-line_props.join"></a>`join` | `string option` |  |
| <a name="fld-line_props.headend"></a>`headEnd` | `string option` |  |
| <a name="fld-line_props.tailend"></a>`tailEnd` | `string option` |  |

### <a name="type-geometry"></a>`geometry`

```sml
datatype geometry =
    PresetGeom of {name : string, guides : (string * IntInf.int) list}
  | CustomGeom of {paths : Geom2d.segment list list, raw : Xml.element}
```

Shape geometry (`a:prstGeom` or `a:custGeom` bridged to `lib/geom2d`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-presetgeom"></a>`PresetGeom` | `{name : string, guides : (string * IntInf.int) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-presetgeom.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-presetgeom.guides"></a>`guides` | `(string * IntInf.int) list` |  |
| <a name="con-customgeom"></a>`CustomGeom` | `{paths : Geom2d.segment list list, raw : Xml.element}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customgeom.paths"></a>`paths` | `Geom2d.segment list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customgeom.raw"></a>`raw` | `Xml.element` |  |

### <a name="type-shape_props"></a>`shape_props`

```sml
type shape_props = {
  xfrm : xfrm option,
  geometry : geometry option,
  fill : fill option,
  line : line_props option,
  has3d : bool,
  raw : Xml.element option
}
```

Shape visual properties (`spPr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shape_props.xfrm"></a>`xfrm` | `xfrm option` |  |
| <a name="fld-shape_props.geometry"></a>`geometry` | `geometry option` |  |
| <a name="fld-shape_props.fill"></a>`fill` | `fill option` |  |
| <a name="fld-shape_props.line"></a>`line` | `line_props option` |  |
| <a name="fld-shape_props.has3d"></a>`has3d` | `bool` |  |
| <a name="fld-shape_props.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-text_run"></a>`text_run`

```sml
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
```

One text run inside a DrawingML text body (`a:r` / `a:fld`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text_run.text"></a>`text` | `string` |  |
| <a name="fld-text_run.bold"></a>`bold` | `bool option` |  |
| <a name="fld-text_run.italic"></a>`italic` | `bool option` |  |
| <a name="fld-text_run.underline"></a>`underline` | `string option` |  |
| <a name="fld-text_run.fontsizept"></a>`fontSizePt` | `real option` |  |
| <a name="fld-text_run.fontlatin"></a>`fontLatin` | `string option` |  |
| <a name="fld-text_run.color"></a>`color` | `OoxmlColor.color_spec option` |  |
| <a name="fld-text_run.hyperlinkrelid"></a>`hyperlinkRelId` | `string option` |  |
| <a name="fld-text_run.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-text_para"></a>`text_para`

```sml
type text_para = {
  align : string option,
  level : int,
  runs : text_run list,
  raw : Xml.element option
}
```

One paragraph inside a DrawingML text body (`a:p`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text_para.align"></a>`align` | `string option` |  |
| <a name="fld-text_para.level"></a>`level` | `int` |  |
| <a name="fld-text_para.runs"></a>`runs` | `text_run list` |  |
| <a name="fld-text_para.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-text_body"></a>`text_body`

```sml
type text_body = {
  paragraphs : text_para list,
  raw : Xml.element option
}
```

DrawingML text body (`a:txBody` / `p:txBody`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text_body.paragraphs"></a>`paragraphs` | `text_para list` |  |
| <a name="fld-text_body.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-shape_node"></a>`shape_node`

```sml
datatype shape_node =
    Shape of {id : int, name : string, descr : string, spPr : shape_props, txBody : text_body option, raw : Xml.element option}
  | Picture of {id : int, name : string, descr : string, blip : fill, spPr : shape_props, raw : Xml.element option}
  | Connector of {id : int, name : string, spPr : shape_props, raw : Xml.element option}
  | Group of {id : int, name : string, xfrm : xfrm option, children : shape_node list, raw : Xml.element option}
  | TableGraphic of {id : int, name : string, xfrm : xfrm option, rows : text_body list list, raw : Xml.element option}
  | ChartGraphic of {id : int, name : string, xfrm : xfrm option, chartRelId : string, raw : Xml.element option}
  | SmartArtGraphic of {id : int, name : string, xfrm : xfrm option, dataRelId : string option, layoutRelId : string option, raw : Xml.element option}
  | OtherGraphic of {id : int, name : string, xfrm : xfrm option, raw : Xml.element}
```

A node in a DrawingML / PresentationML / SpreadsheetDrawing shape tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shape"></a>`Shape` | `{id : int, name : string, descr : string, spPr : shape_props, txBody : text_body option, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.descr"></a>`descr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.sppr"></a>`spPr` | `shape_props` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.txbody"></a>`txBody` | `text_body option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-picture"></a>`Picture` | `{id : int, name : string, descr : string, blip : fill, spPr : shape_props, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-picture.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-picture.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-picture.descr"></a>`descr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-picture.blip"></a>`blip` | `fill` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-picture.sppr"></a>`spPr` | `shape_props` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-picture.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-connector"></a>`Connector` | `{id : int, name : string, spPr : shape_props, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connector.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connector.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connector.sppr"></a>`spPr` | `shape_props` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-connector.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-group"></a>`Group` | `{id : int, name : string, xfrm : xfrm option, children : shape_node list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.xfrm"></a>`xfrm` | `xfrm option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.children"></a>`children` | `shape_node list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-tablegraphic"></a>`TableGraphic` | `{id : int, name : string, xfrm : xfrm option, rows : text_body list list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablegraphic.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablegraphic.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablegraphic.xfrm"></a>`xfrm` | `xfrm option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablegraphic.rows"></a>`rows` | `text_body list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablegraphic.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-chartgraphic"></a>`ChartGraphic` | `{id : int, name : string, xfrm : xfrm option, chartRelId : string, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chartgraphic.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chartgraphic.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chartgraphic.xfrm"></a>`xfrm` | `xfrm option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chartgraphic.chartrelid"></a>`chartRelId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chartgraphic.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-smartartgraphic"></a>`SmartArtGraphic` | `{id : int, name : string, xfrm : xfrm option, dataRelId : string option, layoutRelId : string option, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smartartgraphic.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smartartgraphic.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smartartgraphic.xfrm"></a>`xfrm` | `xfrm option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smartartgraphic.datarelid"></a>`dataRelId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smartartgraphic.layoutrelid"></a>`layoutRelId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smartartgraphic.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-othergraphic"></a>`OtherGraphic` | `{id : int, name : string, xfrm : xfrm option, raw : Xml.element}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-othergraphic.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-othergraphic.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-othergraphic.xfrm"></a>`xfrm` | `xfrm option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-othergraphic.raw"></a>`raw` | `Xml.element` |  |

### <a name="type-word_drawing"></a>`word_drawing`

```sml
datatype word_drawing =
    WpInline of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}
  | WpAnchor of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, behindDoc : bool, wrapKind : string, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}
```

WordprocessingDrawing inline or anchored drawing (`wp:inline` / `wp:anchor`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wpinline"></a>`WpInline` | `{cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpinline.cx"></a>`cx` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpinline.cy"></a>`cy` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpinline.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpinline.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpinline.descr"></a>`descr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpinline.content"></a>`content` | `shape_node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpinline.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-wpanchor"></a>`WpAnchor` | `{cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, behindDoc : bool, wrapKind : string, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.cx"></a>`cx` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.cy"></a>`cy` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.behinddoc"></a>`behindDoc` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.wrapkind"></a>`wrapKind` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.descr"></a>`descr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.content"></a>`content` | `shape_node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-wpanchor.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-cell_marker"></a>`cell_marker`

```sml
type cell_marker = {col : int, colOff : OoxmlUnit.emu, row : int, rowOff : OoxmlUnit.emu}
```

SpreadsheetDrawing cell anchor coordinate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_marker.col"></a>`col` | `int` |  |
| <a name="fld-cell_marker.coloff"></a>`colOff` | `OoxmlUnit.emu` |  |
| <a name="fld-cell_marker.row"></a>`row` | `int` |  |
| <a name="fld-cell_marker.rowoff"></a>`rowOff` | `OoxmlUnit.emu` |  |

### <a name="type-sheet_anchor"></a>`sheet_anchor`

```sml
datatype sheet_anchor =
    TwoCellAnchor of {from : cell_marker, to : cell_marker, content : shape_node, raw : Xml.element option}
  | OneCellAnchor of {from : cell_marker, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}
  | AbsoluteAnchor of {x : OoxmlUnit.emu, y : OoxmlUnit.emu, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}
```

SpreadsheetDrawing anchor (`xdr:twoCellAnchor`, `oneCellAnchor`, `absoluteAnchor`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-twocellanchor"></a>`TwoCellAnchor` | `{from : cell_marker, to : cell_marker, content : shape_node, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-twocellanchor.from"></a>`from` | `cell_marker` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-twocellanchor.to"></a>`to` | `cell_marker` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-twocellanchor.content"></a>`content` | `shape_node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-twocellanchor.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-onecellanchor"></a>`OneCellAnchor` | `{from : cell_marker, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-onecellanchor.from"></a>`from` | `cell_marker` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-onecellanchor.cx"></a>`cx` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-onecellanchor.cy"></a>`cy` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-onecellanchor.content"></a>`content` | `shape_node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-onecellanchor.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-absoluteanchor"></a>`AbsoluteAnchor` | `{x : OoxmlUnit.emu, y : OoxmlUnit.emu, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-absoluteanchor.x"></a>`x` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-absoluteanchor.y"></a>`y` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-absoluteanchor.cx"></a>`cx` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-absoluteanchor.cy"></a>`cy` | `OoxmlUnit.emu` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-absoluteanchor.content"></a>`content` | `shape_node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-absoluteanchor.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-vml_shape"></a>`vml_shape`

```sml
type vml_shape = {
  id : string option,
  shapeType : string option,
  style : string option,
  text : string option,
  raw : Xml.element
}
```

Part 4 Legacy VML shape representation (e.g. Excel legacy comments and Word `w:pict`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vml_shape.id"></a>`id` | `string option` |  |
| <a name="fld-vml_shape.shapetype"></a>`shapeType` | `string option` |  |
| <a name="fld-vml_shape.style"></a>`style` | `string option` |  |
| <a name="fld-vml_shape.text"></a>`text` | `string option` |  |
| <a name="fld-vml_shape.raw"></a>`raw` | `Xml.element` |  |

### <a name="val-evalpresetgeometry"></a>`evalPresetGeometry`

```sml
val evalPresetGeometry : {name : string, guides : (string * IntInf.int) list, width : real, height : real} -> Geom2d.segment list list option
```

`evalPresetGeometry spec` evaluates DrawingML preset geometry into `Geom2d.segment list list`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evalpresetgeometry.name"></a>`name` | `string` |  |
| <a name="fld-evalpresetgeometry.guides"></a>`guides` | `(string * IntInf.int) list` |  |
| <a name="fld-evalpresetgeometry.width"></a>`width` | `real` |  |
| <a name="fld-evalpresetgeometry.height"></a>`height` | `real` |  |

### <a name="val-probeimageemu"></a>`probeImageEmu`

```sml
val probeImageEmu : Word8Vector.vector -> {contentType : string, extension : string, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu} option
```

`probeImageEmu bytes` inspects PNG, JPEG, or TIFF bytes via `lib/png`/`lib/jpeg`/`lib/tiff` to compute EMU extents.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-probeimageemu.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-probeimageemu.extension"></a>`extension` | `string` |  |
| <a name="fld-probeimageemu.cx"></a>`cx` | `OoxmlUnit.emu` |  |
| <a name="fld-probeimageemu.cy"></a>`cy` | `OoxmlUnit.emu` |  |

### <a name="val-parsexfrm"></a>`parseXfrm`

```sml
val parseXfrm : Xml.element -> xfrm
```

`parseXfrm el` parses `a:xfrm` / `p:xfrm`.

### <a name="val-parseshapeprops"></a>`parseShapeProps`

```sml
val parseShapeProps : Xml.element -> shape_props
```

`parseShapeProps el` parses `spPr`.

### <a name="val-parsetextbody"></a>`parseTextBody`

```sml
val parseTextBody : Xml.element -> text_body
```

`parseTextBody el` parses `a:txBody` / `p:txBody`.

### <a name="val-parseshapenode"></a>`parseShapeNode`

```sml
val parseShapeNode : Xml.element -> shape_node option
```

`parseShapeNode el` parses one `sp`/`pic`/`cxnSp`/`grpSp`/`graphicFrame` element.

### <a name="val-parseworddrawing"></a>`parseWordDrawing`

```sml
val parseWordDrawing : Xml.element -> word_drawing option
```

`parseWordDrawing el` parses `w:drawing` / `wp:inline` / `wp:anchor`.

### <a name="val-writeworddrawing"></a>`writeWordDrawing`

```sml
val writeWordDrawing : OoxmlNs.conformance -> word_drawing -> Xml.element
```

`writeWordDrawing conf wd` serializes `wd` into a schema-valid `<w:drawing>` element.

### <a name="val-parsesheetdrawing"></a>`parseSheetDrawing`

```sml
val parseSheetDrawing : Xml.document -> sheet_anchor list
```

`parseSheetDrawing doc` parses `xl/drawings/drawingN.xml`.

### <a name="val-writesheetdrawing"></a>`writeSheetDrawing`

```sml
val writeSheetDrawing : OoxmlNs.conformance -> sheet_anchor list -> Xml.document
```

`writeSheetDrawing conf anchors` serializes `anchors` into `xdr:wsDr`.

### <a name="val-parsevmlshapes"></a>`parseVmlShapes`

```sml
val parseVmlShapes : Xml.document -> vml_shape list
```

`parseVmlShapes doc` extracts legacy Part 4 VML shapes from `.vml` or `<w:pict>`.

### <a name="val-extracttext"></a>`extractText`

```sml
val extractText : text_body -> string
```

`extractText body` extracts plain text paragraphs joined by newlines from `body`.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_drawing\_sig.sml; do not edit.</sub>
