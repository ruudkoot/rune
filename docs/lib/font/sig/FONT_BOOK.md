# signature FONT_BOOK

[Font shaping, LaTeX math, and rasterization](../README.md) &rsaquo; Graphics &rsaquo; **FONT_BOOK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/font/font\_book\_sig.sml](../../../../lib/font/font_book_sig.sml) |

## Synopsis

```sml
signature FONT_BOOK
structure FontBook :> FONT_BOOK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FontBook`](../str/FontBook.md) |  | [lib/font/font\_book.sml](../../../../lib/font/font_book.sml) |

CSS Fonts Level 4 font discovery, pure-SML embedded OpenType fallback
fonts, and per-codepoint fallback cascade.

Includes a geometric sans-serif and math fallback font, optical-size
matching, and host font directory scanning.

## Contents

[Types](#types) &middot;
[Standard queries and typeface pairs](#standard-queries-and-typeface-pairs) &middot;
[Constructing and populating font books](#constructing-and-populating-font-books) &middot;
[Querying and resolving faces](#querying-and-resolving-faces)

## Interface

<pre>
signature FONT_BOOK =
sig
  datatype <a href="#type-slant">slant</a> =
      <a href="#con-upright">Upright</a>
    | <a href="#con-italic">Italic</a>
    | <a href="#con-oblique">Oblique</a>
  datatype <a href="#type-stretch">stretch</a> =
      <a href="#con-ultracondensed">UltraCondensed</a>
    | <a href="#con-extracondensed">ExtraCondensed</a>
    | <a href="#con-condensed">Condensed</a>
    | <a href="#con-semicondensed">SemiCondensed</a>
    | <a href="#con-normalstretch">NormalStretch</a>
    | <a href="#con-semiexpanded">SemiExpanded</a>
    | <a href="#con-expanded">Expanded</a>
    | <a href="#con-extraexpanded">ExtraExpanded</a>
    | <a href="#con-ultraexpanded">UltraExpanded</a>
  type <a href="#type-query">query</a> = {
    <a href="#fld-query.families">families</a> : string list,
    <a href="#fld-query.weight">weight</a> : int,
    <a href="#fld-query.slant">slant</a> : slant,
    <a href="#fld-query.stretch">stretch</a> : stretch,
    <a href="#fld-query.monospace">monospace</a> : bool
  }
  type <a href="#type-face_info">face_info</a> = {
    <a href="#fld-face_info.family">family</a> : string,
    <a href="#fld-face_info.style">style</a> : string,
    <a href="#fld-face_info.weight">weight</a> : int,
    <a href="#fld-face_info.slant">slant</a> : slant,
    <a href="#fld-face_info.monospace">monospace</a> : bool,
    <a href="#fld-face_info.opticalsizept">opticalSizePt</a> : real option,
    <a href="#fld-face_info.hasmathtable">hasMathTable</a> : bool
  }
  type <a href="#type-typeface_pair">typeface_pair</a> = {
    <a href="#fld-typeface_pair.prose">prose</a> : query,
    <a href="#fld-typeface_pair.mathfamily">mathFamily</a> : string,
    <a href="#fld-typeface_pair.scalemathtoexheight">scaleMathToExHeight</a> : bool
  }
  type <a href="#type-t">t</a>
  val <a href="#val-defaultquery">defaultQuery</a> : query
  val <a href="#val-mathquery">mathQuery</a> : query
  val <a href="#val-latinmodernpair">latinModernPair</a> : typeface_pair
  val <a href="#val-dejavupair">dejaVuPair</a> : typeface_pair
  val <a href="#val-default">default</a> : unit -&gt; t
  val <a href="#val-withsystemfonts">withSystemFonts</a> : unit -&gt; t
  val <a href="#val-addfont">addFont</a> : t * OpenType.font -&gt; t
  val <a href="#val-addfontbytes">addFontBytes</a> : t * Word8Vector.vector -&gt; t
  val <a href="#val-adddirectory">addDirectory</a> : t * string -&gt; t
  val <a href="#val-faces">faces</a> : t -&gt; face_info list
  val <a href="#val-resolve">resolve</a> : t * query -&gt; OpenType.font
  val <a href="#val-resolveoptical">resolveOptical</a> : t * query * real -&gt; OpenType.font
  val <a href="#val-resolveforcodepoint">resolveForCodepoint</a> : t * query * int -&gt; OpenType.font
  val <a href="#val-resolvemath">resolveMath</a> : t * typeface_pair * real -&gt; {<a href="#fld-resolvemath.font">font</a> : OpenType.font, <a href="#fld-resolvemath.effectivesizept">effectiveSizePt</a> : real}
  val <a href="#val-mathfont">mathFont</a> : t -&gt; OpenType.font
end
</pre>

## Types

### <a name="type-slant"></a>`slant`

```sml
datatype slant =
    Upright
  | Italic
  | Oblique
```

Font posture style matching CSS `font-style`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upright"></a>`Upright` |  | Upright roman posture. |
| <a name="con-italic"></a>`Italic` |  | True italic posture. |
| <a name="con-oblique"></a>`Oblique` |  | Slanted oblique posture. |

### <a name="type-stretch"></a>`stretch`

```sml
datatype stretch =
    UltraCondensed
  | ExtraCondensed
  | Condensed
  | SemiCondensed
  | NormalStretch
  | SemiExpanded
  | Expanded
  | ExtraExpanded
  | UltraExpanded
```

Font width classification matching CSS `font-stretch`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ultracondensed"></a>`UltraCondensed` |  | 50% width class. |
| <a name="con-extracondensed"></a>`ExtraCondensed` |  | 62\.5% width class. |
| <a name="con-condensed"></a>`Condensed` |  | 75% width class. |
| <a name="con-semicondensed"></a>`SemiCondensed` |  | 87\.5% width class. |
| <a name="con-normalstretch"></a>`NormalStretch` |  | 100% normal width class. |
| <a name="con-semiexpanded"></a>`SemiExpanded` |  | 112\.5% width class. |
| <a name="con-expanded"></a>`Expanded` |  | 125% width class. |
| <a name="con-extraexpanded"></a>`ExtraExpanded` |  | 150% width class. |
| <a name="con-ultraexpanded"></a>`UltraExpanded` |  | 200% width class. |

### <a name="type-query"></a>`query`

```sml
type query = {
  families : string list,
  weight : int,
  slant : slant,
  stretch : stretch,
  monospace : bool
}
```

CSS Fonts Level 4 font selection query with ordered family cascade.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-query.families"></a>`families` | `string list` |  |
| <a name="fld-query.weight"></a>`weight` | `int` |  |
| <a name="fld-query.slant"></a>`slant` | `slant` |  |
| <a name="fld-query.stretch"></a>`stretch` | `stretch` |  |
| <a name="fld-query.monospace"></a>`monospace` | `bool` |  |

### <a name="type-face_info"></a>`face_info`

```sml
type face_info = {
  family : string,
  style : string,
  weight : int,
  slant : slant,
  monospace : bool,
  opticalSizePt : real option,
  hasMathTable : bool
}
```

Summary metadata for one loaded OpenType font face.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-face_info.family"></a>`family` | `string` |  |
| <a name="fld-face_info.style"></a>`style` | `string` |  |
| <a name="fld-face_info.weight"></a>`weight` | `int` |  |
| <a name="fld-face_info.slant"></a>`slant` | `slant` |  |
| <a name="fld-face_info.monospace"></a>`monospace` | `bool` |  |
| <a name="fld-face_info.opticalsizept"></a>`opticalSizePt` | `real option` |  |
| <a name="fld-face_info.hasmathtable"></a>`hasMathTable` | `bool` |  |

### <a name="type-typeface_pair"></a>`typeface_pair`

```sml
type typeface_pair = {
  prose : query,
  mathFamily : string,
  scaleMathToExHeight : bool
}
```

Coordinated prose-and-math superfamily pair for seamless LaTeX typography.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-typeface_pair.prose"></a>`prose` | `query` |  |
| <a name="fld-typeface_pair.mathfamily"></a>`mathFamily` | `string` |  |
| <a name="fld-typeface_pair.scalemathtoexheight"></a>`scaleMathToExHeight` | `bool` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable collection of loaded OpenType faces with an embedded fallback font.

## Standard queries and typeface pairs

### <a name="val-defaultquery"></a>`defaultQuery`

```sml
val defaultQuery : query
```

Default upright sans-serif prose query targeting the embedded fallback font.

**Example** `#weight defaultQuery = 400 andalso #slant defaultQuery = Upright`

### <a name="val-mathquery"></a>`mathQuery`

```sml
val mathQuery : query
```

Default math font query preferring Latin Modern Math and DejaVu Math TeX Gyre.

**Example** `not (List.null (#families mathQuery))`

### <a name="val-latinmodernpair"></a>`latinModernPair`

```sml
val latinModernPair : typeface_pair
```

Coordinated Latin Modern Roman and Latin Modern Math typeface pair with optical-size selection.

**Example** `#mathFamily latinModernPair = "Latin Modern Math"`

### <a name="val-dejavupair"></a>`dejaVuPair`

```sml
val dejaVuPair : typeface_pair
```

Coordinated DejaVu Serif and DejaVu Math TeX Gyre typeface pair with x-height matching.

**Example** `#scaleMathToExHeight dejaVuPair`

## Constructing and populating font books

### <a name="val-default"></a>`default`

```sml
val default : unit -> t
```

`default ()` returns a font book containing only the pure-SML embedded text and math fallback font.

**Example** `List.length (faces (default ())) = 1`

### <a name="val-withsystemfonts"></a>`withSystemFonts`

```sml
val withSystemFonts : unit -> t
```

`withSystemFonts ()` returns a font book populated with embedded and discovered host system fonts.

Scans Latin Modern, DejaVu, and standard `/usr/share/fonts` directories when present on the host.

### <a name="val-addfont"></a>`addFont`

```sml
val addFont : t * OpenType.font -> t
```

`addFont (book, font)` returns `book` extended with parsed OpenType face `font`.

### <a name="val-addfontbytes"></a>`addFontBytes`

```sml
val addFontBytes : t * Word8Vector.vector -> t
```

`addFontBytes (book, bytes)` parses a single sfnt or TTC/OTC collection from `bytes` and adds all faces to `book`.

**Raises** [`OpenType.OpenTypeError`](../../opentype/sig/OPENTYPE.md#exn-opentypeerror) if `bytes` is not a valid OpenType or TrueType font container.

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : t * string -> t
```

`addDirectory (book, dir)` recursively scans `dir` for TTF, OTF, TTC, and OTC files and adds valid faces to `book`.

## Querying and resolving faces

### <a name="val-faces"></a>`faces`

```sml
val faces : t -> face_info list
```

`faces book` returns metadata records for all faces currently loaded in `book`.

**Example** `List.all (fn f => #hasMathTable f) (faces (default ()))`

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : t * query -> OpenType.font
```

`resolve (book, q)` selects the best-matching face in `book` for query `q` using CSS Fonts Level 4 matching.

**Example** `let val b = default () val f = resolve (b, defaultQuery) in Option.isSome (OpenType.glyphId (f, 65)) end`

### <a name="val-resolveoptical"></a>`resolveOptical`

```sml
val resolveOptical : t * query * real -> OpenType.font
```

`resolveOptical (book, q, sizePt)` selects the best-matching face for `q` whose optical design size is closest to `sizePt`.

**Example** `let val b = default () val f = resolveOptical (b, defaultQuery, 10.0) in #unitsPerEm (OpenType.metrics f) > 0 end`

### <a name="val-resolveforcodepoint"></a>`resolveForCodepoint`

```sml
val resolveForCodepoint : t * query * int -> OpenType.font
```

`resolveForCodepoint (book, q, cp)` selects the best-matching face for `q` that provides a glyph for Unicode code point `cp`.

**Example** `let val b = default () val f = resolveForCodepoint (b, defaultQuery, 0x03B1) in Option.isSome (OpenType.glyphId (f, 0x03B1)) end`

### <a name="val-resolvemath"></a>`resolveMath`

```sml
val resolveMath : t * typeface_pair * real -> {font : OpenType.font, effectiveSizePt : real}
```

`resolveMath (book, pair, sizePt)` resolves the math font for `pair` and computes its x-height-matched effective point size.

**Example** `let val b = default () val r = resolveMath (b, latinModernPair, 12.0) in #effectiveSizePt r > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolvemath.font"></a>`font` | `OpenType.font` |  |
| <a name="fld-resolvemath.effectivesizept"></a>`effectiveSizePt` | `real` |  |

### <a name="val-mathfont"></a>`mathFont`

```sml
val mathFont : t -> OpenType.font
```

`mathFont book` returns the preferred math-capable OpenType font in `book`.

**Example** `Option.isSome (OpenType.rawTable (mathFont (default ()), "MATH"))`

---

<sub>Generated by runedoc from lib/font/font\_book\_sig.sml; do not edit.</sub>
