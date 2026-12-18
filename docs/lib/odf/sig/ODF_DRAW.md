# signature ODF_DRAW

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_DRAW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_draw\_sig.sml](../../../../lib/odf/odf_draw_sig.sml) |

## Synopsis

```sml
signature ODF_DRAW
structure OdfDraw :> ODF_DRAW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfDraw`](../str/OdfDraw.md) | OASIS ODF Part 3 section 10 Drawing Shapes &amp; 3D Scenes bridging lib/svg, lib/geom2d, lib/geom3d, and lib/png/jpeg/tiff (docs/plans/lib/odf.md, M9). | [lib/odf/odf\_draw.sml](../../../../lib/odf/odf_draw.sml) |

OASIS ODF Part 3 section 10 Drawing Shapes and 3D Scenes (`draw:*`, `dr3d:*`),
bridging `svg:d` to `lib/svg` [`SvgPath`](../../svg/str/SvgPath.md) / `lib/geom2d`, `dr3d:scene` to
`lib/geom3d`, and raster images to `lib/png`/`lib/jpeg`/`lib/tiff`.

## Interface

<pre>
signature ODF_DRAW =
sig
  type <a href="#type-box_mm">box_mm</a> = {<a href="#fld-box_mm.x">x</a> : real, <a href="#fld-box_mm.y">y</a> : real, <a href="#fld-box_mm.width">width</a> : real, <a href="#fld-box_mm.height">height</a> : real}
  datatype <a href="#type-shape">shape</a> =
      <a href="#con-rect">Rect</a> of {<a href="#fld-rect.name">name</a> : string option, <a href="#fld-rect.stylename">styleName</a> : string option, <a href="#fld-rect.box">box</a> : box_mm, <a href="#fld-rect.text">text</a> : string option, <a href="#fld-rect.raw">raw</a> : Xml.element option}
    | <a href="#con-ellipse">Ellipse</a> of {<a href="#fld-ellipse.name">name</a> : string option, <a href="#fld-ellipse.stylename">styleName</a> : string option, <a href="#fld-ellipse.box">box</a> : box_mm, <a href="#fld-ellipse.text">text</a> : string option, <a href="#fld-ellipse.raw">raw</a> : Xml.element option}
    | <a href="#con-line">Line</a> of {<a href="#fld-line.name">name</a> : string option, <a href="#fld-line.x1">x1</a> : real, <a href="#fld-line.y1">y1</a> : real, <a href="#fld-line.x2">x2</a> : real, <a href="#fld-line.y2">y2</a> : real, <a href="#fld-line.raw">raw</a> : Xml.element option}
    | <a href="#con-path">Path</a> of {<a href="#fld-path.name">name</a> : string option, <a href="#fld-path.box">box</a> : box_mm, <a href="#fld-path.viewbox">viewBox</a> : string option, <a href="#fld-path.svgd">svgD</a> : string, <a href="#fld-path.segs">segs</a> : Geom2d.segment list, <a href="#fld-path.raw">raw</a> : Xml.element option}
    | <a href="#con-customshape">CustomShape</a> of {<a href="#fld-customshape.name">name</a> : string option, <a href="#fld-customshape.box">box</a> : box_mm, <a href="#fld-customshape.shapetype">shapeType</a> : string option, <a href="#fld-customshape.text">text</a> : string option, <a href="#fld-customshape.raw">raw</a> : Xml.element option}
    | <a href="#con-frame">Frame</a> of {
        <a href="#fld-frame.name">name</a> : string option,
        <a href="#fld-frame.stylename">styleName</a> : string option,
        <a href="#fld-frame.presentationclass">presentationClass</a> : string option,
        <a href="#fld-frame.box">box</a> : box_mm,
        <a href="#fld-frame.text">text</a> : string option,
        <a href="#fld-frame.imagehref">imageHref</a> : string option,
        <a href="#fld-frame.objecthref">objectHref</a> : string option,
        <a href="#fld-frame.tablexml">tableXml</a> : Xml.element option,
        <a href="#fld-frame.raw">raw</a> : Xml.element option
      }
    | <a href="#con-group">Group</a> of {<a href="#fld-group.name">name</a> : string option, <a href="#fld-group.children">children</a> : shape list, <a href="#fld-group.raw">raw</a> : Xml.element option}
    | <a href="#con-scene3d">Scene3d</a> of {<a href="#fld-scene3d.name">name</a> : string option, <a href="#fld-scene3d.box">box</a> : box_mm, <a href="#fld-scene3d.camerapos">cameraPos</a> : Geom3d.vec3 option, <a href="#fld-scene3d.raw">raw</a> : Xml.element}
    | <a href="#con-othershape">OtherShape</a> of Xml.element
  val <a href="#val-parseshapes">parseShapes</a> : Xml.element -&gt; shape list
  val <a href="#val-extractshapetext">extractShapeText</a> : shape -&gt; string
  val <a href="#val-probeimagemm">probeImageMm</a> : Word8Vector.vector -&gt; {
    <a href="#fld-probeimagemm.mediatype">mediaType</a> : string,
    <a href="#fld-probeimagemm.extension">extension</a> : string,
    <a href="#fld-probeimagemm.widthmm">widthMm</a> : real,
    <a href="#fld-probeimagemm.heightmm">heightMm</a> : real
  } option
end
</pre>

### <a name="type-box_mm"></a>`box_mm`

```sml
type box_mm = {x : real, y : real, width : real, height : real}
```

Axis-aligned shape bounding box in millimeters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box_mm.x"></a>`x` | `real` |  |
| <a name="fld-box_mm.y"></a>`y` | `real` |  |
| <a name="fld-box_mm.width"></a>`width` | `real` |  |
| <a name="fld-box_mm.height"></a>`height` | `real` |  |

### <a name="type-shape"></a>`shape`

```sml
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
```

Typed ODF drawing / presentation shape.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rect"></a>`Rect` | `{name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.stylename"></a>`styleName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.box"></a>`box` | `box_mm` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.text"></a>`text` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-ellipse"></a>`Ellipse` | `{name : string option, styleName : string option, box : box_mm, text : string option, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.stylename"></a>`styleName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.box"></a>`box` | `box_mm` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.text"></a>`text` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-line"></a>`Line` | `{name : string option, x1 : real, y1 : real, x2 : real, y2 : real, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.x1"></a>`x1` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.y1"></a>`y1` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.x2"></a>`x2` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.y2"></a>`y2` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-path"></a>`Path` | `{name : string option, box : box_mm, viewBox : string option, svgD : string, segs : Geom2d.segment list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.box"></a>`box` | `box_mm` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.viewbox"></a>`viewBox` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.svgd"></a>`svgD` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.segs"></a>`segs` | `Geom2d.segment list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-customshape"></a>`CustomShape` | `{name : string option, box : box_mm, shapeType : string option, text : string option, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customshape.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customshape.box"></a>`box` | `box_mm` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customshape.shapetype"></a>`shapeType` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customshape.text"></a>`text` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customshape.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-frame"></a>`Frame` | `{ name : string option, styleName : string option, presentationClass : string option, box : box_mm, text : string option, imageHref : string option, objectHref : string option, tableXml : Xml.element option, raw : Xml.element option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.stylename"></a>`styleName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.presentationclass"></a>`presentationClass` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.box"></a>`box` | `box_mm` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.text"></a>`text` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.imagehref"></a>`imageHref` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.objecthref"></a>`objectHref` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.tablexml"></a>`tableXml` | `Xml.element option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frame.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-group"></a>`Group` | `{name : string option, children : shape list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.children"></a>`children` | `shape list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-scene3d"></a>`Scene3d` | `{name : string option, box : box_mm, cameraPos : Geom3d.vec3 option, raw : Xml.element}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scene3d.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scene3d.box"></a>`box` | `box_mm` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scene3d.camerapos"></a>`cameraPos` | `Geom3d.vec3 option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scene3d.raw"></a>`raw` | `Xml.element` |  |
| <a name="con-othershape"></a>`OtherShape` | `Xml.element` |  |

### <a name="val-parseshapes"></a>`parseShapes`

```sml
val parseShapes : Xml.element -> shape list
```

`parseShapes container` parses all `draw:*` and `dr3d:*` child shapes of `container`.

### <a name="val-extractshapetext"></a>`extractShapeText`

```sml
val extractShapeText : shape -> string
```

`extractShapeText sh` extracts all plain text contained in `sh` (recursing into groups).

### <a name="val-probeimagemm"></a>`probeImageMm`

```sml
val probeImageMm : Word8Vector.vector -> {
  mediaType : string,
  extension : string,
  widthMm : real,
  heightMm : real
} option
```

`probeImageMm bytes` inspects PNG, JPEG, or TIFF bytes and returns media type,
file extension, and natural size in millimeters (assuming 96 DPI).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-probeimagemm.mediatype"></a>`mediaType` | `string` |  |
| <a name="fld-probeimagemm.extension"></a>`extension` | `string` |  |
| <a name="fld-probeimagemm.widthmm"></a>`widthMm` | `real` |  |
| <a name="fld-probeimagemm.heightmm"></a>`heightMm` | `real` |  |

---

<sub>Generated by runedoc from lib/odf/odf\_draw\_sig.sml; do not edit.</sub>
