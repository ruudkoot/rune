# signature DRAW_TEXT_PATH

[2D and 3D vector graphics](../README.md) &rsaquo; Graphics &rsaquo; **DRAW_TEXT_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 2 of 2 entries documented |
| Tests | not listed |
| Source | [lib/draw/draw\_text\_path\_sig.sml](../../../../lib/draw/draw_text_path_sig.sml) |

## Synopsis

```sml
signature DRAW_TEXT_PATH
structure DrawTextPath :> DRAW_TEXT_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DrawTextPath`](../str/DrawTextPath.md) |  | [lib/draw/draw\_text\_path.sml](../../../../lib/draw/draw_text_path.sml) |

Curved text placement along arbitrary Geom2d paths and splines, supporting
single-line shaped glyph runs, multi-line/mixed-math paragraphs, normal
offsets, alignment, and automatic upright readability flipping.

## Contents

[Path text placement](#path-text-placement)

## Interface

<pre>
signature DRAW_TEXT_PATH =
sig
  val <a href="#val-placeglyphsalongpath">placeGlyphsAlongPath</a> : {
    <a href="#fld-placeglyphsalongpath.path">path</a> : Geom2d.segment list,
    <a href="#fld-placeglyphsalongpath.glyphs">glyphs</a> : FontShape.shaped_glyph list,
    <a href="#fld-placeglyphsalongpath.paint">paint</a> : Draw.paint,
    <a href="#fld-placeglyphsalongpath.startoffsetpt">startOffsetPt</a> : real,
    <a href="#fld-placeglyphsalongpath.normaloffsetpt">normalOffsetPt</a> : real,
    <a href="#fld-placeglyphsalongpath.upright">upright</a> : bool
  } -&gt; Draw.node
  val <a href="#val-placeparagraphalongpath">placeParagraphAlongPath</a> : {
    <a href="#fld-placeparagraphalongpath.path">path</a> : Geom2d.segment list,
    <a href="#fld-placeparagraphalongpath.paragraph">paragraph</a> : FontLayout.paragraph,
    <a href="#fld-placeparagraphalongpath.paint">paint</a> : Draw.paint,
    <a href="#fld-placeparagraphalongpath.align">align</a> : FontLayout.align,
    <a href="#fld-placeparagraphalongpath.normaloffsetpt">normalOffsetPt</a> : real,
    <a href="#fld-placeparagraphalongpath.upright">upright</a> : bool
  } -&gt; Draw.node
end
</pre>

## Path text placement

### <a name="val-placeglyphsalongpath"></a>`placeGlyphsAlongPath`

```sml
val placeGlyphsAlongPath : {
  path : Geom2d.segment list,
  glyphs : FontShape.shaped_glyph list,
  paint : Draw.paint,
  startOffsetPt : real,
  normalOffsetPt : real,
  upright : bool
} -> Draw.node
```

`placeGlyphsAlongPath cfg` places `glyphs` sequentially along `path` starting at `startOffsetPt`.

Shifts baselines along the path's left-up normal by `normalOffsetPt` and reverses right-to-left paths when `upright` is `true`.

**Example** `let val b = FontBook.default () val gs = FontShape.shapeRun (b, FontBook.defaultQuery, FontShape.defaultOptions 10.0, "Hi") val n = placeGlyphsAlongPath {path = [Geom2d.SegLine (Geom2d.pt (0.0, 20.0), Geom2d.pt (80.0, 20.0))], glyphs = gs, paint = Draw.Solid Color.black, startOffsetPt = 4.0, normalOffsetPt = 2.0, upright = true} in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placeglyphsalongpath.path"></a>`path` | `Geom2d.segment list` |  |
| <a name="fld-placeglyphsalongpath.glyphs"></a>`glyphs` | `FontShape.shaped_glyph list` |  |
| <a name="fld-placeglyphsalongpath.paint"></a>`paint` | `Draw.paint` |  |
| <a name="fld-placeglyphsalongpath.startoffsetpt"></a>`startOffsetPt` | `real` |  |
| <a name="fld-placeglyphsalongpath.normaloffsetpt"></a>`normalOffsetPt` | `real` |  |
| <a name="fld-placeglyphsalongpath.upright"></a>`upright` | `bool` |  |

### <a name="val-placeparagraphalongpath"></a>`placeParagraphAlongPath`

```sml
val placeParagraphAlongPath : {
  path : Geom2d.segment list,
  paragraph : FontLayout.paragraph,
  paint : Draw.paint,
  align : FontLayout.align,
  normalOffsetPt : real,
  upright : bool
} -> Draw.node
```

`placeParagraphAlongPath cfg` places laid-out prose and inline math `paragraph` along `path`.

Aligns each line along `path` according to `align`, offsets by `normalOffsetPt`, and reverses right-to-left paths when `upright` is `true`.

**Example** `let val b = FontBook.default () val p = FontLayout.layoutParagraph {book = b, typeface = FontBook.latinModernPair, sizePt = 10.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true} "Edge" val n = placeParagraphAlongPath {path = [Geom2d.SegLine (Geom2d.pt (0.0, 30.0), Geom2d.pt (100.0, 30.0))], paragraph = p, paint = Draw.Solid Color.black, align = FontLayout.AlignCenter, normalOffsetPt = 0.0, upright = true} in case Draw.bounds n of Geom2d.Box _ => true | Geom2d.EmptyBox => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placeparagraphalongpath.path"></a>`path` | `Geom2d.segment list` |  |
| <a name="fld-placeparagraphalongpath.paragraph"></a>`paragraph` | `FontLayout.paragraph` |  |
| <a name="fld-placeparagraphalongpath.paint"></a>`paint` | `Draw.paint` |  |
| <a name="fld-placeparagraphalongpath.align"></a>`align` | `FontLayout.align` |  |
| <a name="fld-placeparagraphalongpath.normaloffsetpt"></a>`normalOffsetPt` | `real` |  |
| <a name="fld-placeparagraphalongpath.upright"></a>`upright` | `bool` |  |

---

<sub>Generated by runedoc from lib/draw/draw\_text\_path\_sig.sml; do not edit.</sub>
