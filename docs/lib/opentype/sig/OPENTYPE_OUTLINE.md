# signature OPENTYPE_OUTLINE

[OpenType and TrueType Fonts](../README.md) &rsaquo; Graphics &rsaquo; **OPENTYPE_OUTLINE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/opentype/opentype\_outline\_sig.sml](../../../../lib/opentype/opentype_outline_sig.sml) |

## Synopsis

```sml
signature OPENTYPE_OUTLINE
structure OpenTypeOutline :> OPENTYPE_OUTLINE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpenTypeOutline`](../str/OpenTypeOutline.md) |  | [lib/opentype/opentype\_outline.sml](../../../../lib/opentype/opentype_outline.sml) |

Vector glyph outline extraction for TrueType and OpenType CFF/CFF2 fonts,
plus from-scratch TrueType and CFF font authoring.

## Contents

[Types](#types) &middot;
[Outline extraction and authoring](#outline-extraction-and-authoring)

## Interface

<pre>
signature OPENTYPE_OUTLINE =
sig
  type <a href="#type-glyph_outline">glyph_outline</a> = {
    <a href="#fld-glyph_outline.glyphid">glyphId</a> : int,
    <a href="#fld-glyph_outline.advancewidth">advanceWidth</a> : int,
    <a href="#fld-glyph_outline.lsb">lsb</a> : int,
    <a href="#fld-glyph_outline.bbox">bbox</a> : Geom2d.bbox,
    <a href="#fld-glyph_outline.contours">contours</a> : Geom2d.segment list list
  }
  type <a href="#type-glyph_spec">glyph_spec</a> = {
    <a href="#fld-glyph_spec.name">name</a> : string,
    <a href="#fld-glyph_spec.codepoints">codepoints</a> : int list,
    <a href="#fld-glyph_spec.advancewidth">advanceWidth</a> : int,
    <a href="#fld-glyph_spec.lsb">lsb</a> : int,
    <a href="#fld-glyph_spec.contours">contours</a> : Geom2d.segment list list
  }
  type <a href="#type-font_spec">font_spec</a> = {
    <a href="#fld-font_spec.familyname">familyName</a> : string,
    <a href="#fld-font_spec.stylename">styleName</a> : string,
    <a href="#fld-font_spec.postscriptname">postScriptName</a> : string,
    <a href="#fld-font_spec.unitsperem">unitsPerEm</a> : int,
    <a href="#fld-font_spec.ascender">ascender</a> : int,
    <a href="#fld-font_spec.descender">descender</a> : int,
    <a href="#fld-font_spec.linegap">lineGap</a> : int,
    <a href="#fld-font_spec.glyphs">glyphs</a> : glyph_spec list
  }
  val <a href="#val-glyphoutline">glyphOutline</a> : OpenType.font * int -&gt; glyph_outline
  val <a href="#val-createtruetype">createTrueType</a> : font_spec -&gt; OpenType.font
  val <a href="#val-createcff">createCff</a> : font_spec -&gt; OpenType.font
  val <a href="#val-replaceglyph">replaceGlyph</a> : OpenType.font * int * {
    <a href="#fld-replaceglyph.advancewidth">advanceWidth</a> : int,
    <a href="#fld-replaceglyph.lsb">lsb</a> : int,
    <a href="#fld-replaceglyph.contours">contours</a> : Geom2d.segment list list
  } -&gt; OpenType.font
end
</pre>

## Types

### <a name="type-glyph_outline"></a>`glyph_outline`

```sml
type glyph_outline = {
  glyphId : int,
  advanceWidth : int,
  lsb : int,
  bbox : Geom2d.bbox,
  contours : Geom2d.segment list list
}
```

Extracted outline, tight bounding box, and horizontal metrics for a single glyph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyph_outline.glyphid"></a>`glyphId` | `int` |  |
| <a name="fld-glyph_outline.advancewidth"></a>`advanceWidth` | `int` |  |
| <a name="fld-glyph_outline.lsb"></a>`lsb` | `int` |  |
| <a name="fld-glyph_outline.bbox"></a>`bbox` | `Geom2d.bbox` |  |
| <a name="fld-glyph_outline.contours"></a>`contours` | `Geom2d.segment list list` |  |

### <a name="type-glyph_spec"></a>`glyph_spec`

```sml
type glyph_spec = {
  name : string,
  codepoints : int list,
  advanceWidth : int,
  lsb : int,
  contours : Geom2d.segment list list
}
```

Authoring specification for a single glyph in [`createTrueType`](#val-createtruetype) and [`createCff`](#val-createcff).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyph_spec.name"></a>`name` | `string` |  |
| <a name="fld-glyph_spec.codepoints"></a>`codepoints` | `int list` |  |
| <a name="fld-glyph_spec.advancewidth"></a>`advanceWidth` | `int` |  |
| <a name="fld-glyph_spec.lsb"></a>`lsb` | `int` |  |
| <a name="fld-glyph_spec.contours"></a>`contours` | `Geom2d.segment list list` |  |

### <a name="type-font_spec"></a>`font_spec`

```sml
type font_spec = {
  familyName : string,
  styleName : string,
  postScriptName : string,
  unitsPerEm : int,
  ascender : int,
  descender : int,
  lineGap : int,
  glyphs : glyph_spec list
}
```

Font-wide authoring specification for [`createTrueType`](#val-createtruetype) and [`createCff`](#val-createcff).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-font_spec.familyname"></a>`familyName` | `string` |  |
| <a name="fld-font_spec.stylename"></a>`styleName` | `string` |  |
| <a name="fld-font_spec.postscriptname"></a>`postScriptName` | `string` |  |
| <a name="fld-font_spec.unitsperem"></a>`unitsPerEm` | `int` |  |
| <a name="fld-font_spec.ascender"></a>`ascender` | `int` |  |
| <a name="fld-font_spec.descender"></a>`descender` | `int` |  |
| <a name="fld-font_spec.linegap"></a>`lineGap` | `int` |  |
| <a name="fld-font_spec.glyphs"></a>`glyphs` | `glyph_spec list` |  |

## Outline extraction and authoring

### <a name="val-glyphoutline"></a>`glyphOutline`

```sml
val glyphOutline : OpenType.font * int -> glyph_outline
```

`glyphOutline (font, gid)` extracts the closed vector contours and tight bounding box of glyph `gid`.

Supports TrueType `glyf`/`loca` (simple and recursive `F2Dot14` composites up to depth 32)
and OpenType `CFF`/`CFF2` Type 2 charstrings (subroutine depth up to 64).

A font with bitmaps alone, such as a colour font with `CBDT`/`CBLC` and neither `glyf` nor `CFF`/`CFF2`,
has no vector outline (OpenType's bitmaps come "in addition to outlines"; fontTools likewise refuses its glyph set).

**Raises** [`OpenType.OpenTypeError`](../sig/OPENTYPE.md#exn-opentypeerror) if `gid` is out of range, the font has no outline table of its flavour
(`MissingRequiredTable`), outline tables are corrupt, or a recursion limit is exceeded.

### <a name="val-createtruetype"></a>`createTrueType`

```sml
val createTrueType : font_spec -> OpenType.font
```

`createTrueType spec` authors a valid TrueType sfnt font (`0x00010000`) from `spec`.

Automatically prepends a `.notdef` glyph at GID 0 if the first glyph is not named `".notdef"`.
Cubic Beziers and elliptical arcs are adaptively converted to quadratic curves.

**Example** `let val f = createTrueType {familyName = "Demo", styleName = "Regular", postScriptName = "Demo-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = [{name = "A", codepoints = [65], advanceWidth = 600, lsb = 0, contours = []}]} in OpenType.glyphCount f = 2 andalso OpenType.glyphId (f, 65) = SOME 1 andalso OpenType.verifyChecksums (OpenType.toBytes f) end`

### <a name="val-createcff"></a>`createCff`

```sml
val createCff : font_spec -> OpenType.font
```

`createCff spec` authors a valid OpenType CFF 1.0 sfnt font (`OTTO`) from `spec`.

Automatically prepends a `.notdef` glyph at GID 0 if absent and elevates quadratic Beziers
and elliptical arcs to cubic Type 2 charstrings.

**Example** `let val f = createCff {familyName = "Demo", styleName = "Regular", postScriptName = "Demo-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = [{name = "A", codepoints = [65], advanceWidth = 500, lsb = 0, contours = []}]} val out = glyphOutline (f, 0) in OpenType.glyphCount f = 2 andalso List.length (#contours out) = 1 end`

### <a name="val-replaceglyph"></a>`replaceGlyph`

```sml
val replaceGlyph : OpenType.font * int * {
  advanceWidth : int,
  lsb : int,
  contours : Geom2d.segment list list
} -> OpenType.font
```

`replaceGlyph (font, gid, {advanceWidth, lsb, contours})` replaces the outline and horizontal metrics of glyph `gid`.

Preserves all other glyphs, tables, and the font's TrueType or CFF flavor.

**Raises** [`OpenType.OpenTypeError`](../sig/OPENTYPE.md#exn-opentypeerror) if `gid` is outside `0 .. OpenType.glyphCount font - 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-replaceglyph.advancewidth"></a>`advanceWidth` | `int` |  |
| <a name="fld-replaceglyph.lsb"></a>`lsb` | `int` |  |
| <a name="fld-replaceglyph.contours"></a>`contours` | `Geom2d.segment list list` |  |

---

<sub>Generated by runedoc from lib/opentype/opentype\_outline\_sig.sml; do not edit.</sub>
