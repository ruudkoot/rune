# signature PDF_FONT

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; **PDF_FONT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/pdf/pdf\_font\_sig.sml](../../../../lib/pdf/pdf_font_sig.sml) |

## Synopsis

```sml
signature PDF_FONT
structure PdfFont : PDF_FONT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdfFont`](../str/PdfFont.md) |  | [lib/pdf/pdf\_font.sml](../../../../lib/pdf/pdf_font.sml) |

PDF Standard 14 and subsetted OpenType Unicode /Type0 CIDFont embedding with
/Identity-H and Adobe /ToUnicode CMap generation.

Supports the 14 standard PDF Type 1 fonts (with WinAnsi encoding and built-in
AFM advance widths) and full Unicode OpenType TrueType (`/CIDFontType2` \+
`/FontFile2`) and CFF/CFF2 (`/CIDFontType0` \+ `/FontFile3` `/OpenType`) font
embedding with automatic glyph subsetting, kerning, and Adobe Tech Note \#5411
`/ToUnicode` CMap generation (including UTF-16BE surrogate pairs for astral
code points).

## Contents

[Types](#types) &middot;
[Font constructors, encoding, and measurement](#font-constructors-encoding-and-measurement) &middot;
[Adobe /ToUnicode CMap codec and COS embedding](#adobe-tounicode-cmap-codec-and-cos-embedding)

## Interface

<pre>
signature PDF_FONT =
sig
  datatype <a href="#type-standard14">standard14</a> =
      <a href="#con-courier">Courier</a>
    | <a href="#con-courierbold">CourierBold</a>
    | <a href="#con-courieroblique">CourierOblique</a>
    | <a href="#con-courierboldoblique">CourierBoldOblique</a>
    | <a href="#con-helvetica">Helvetica</a>
    | <a href="#con-helveticabold">HelveticaBold</a>
    | <a href="#con-helveticaoblique">HelveticaOblique</a>
    | <a href="#con-helveticaboldoblique">HelveticaBoldOblique</a>
    | <a href="#con-timesroman">TimesRoman</a>
    | <a href="#con-timesbold">TimesBold</a>
    | <a href="#con-timesitalic">TimesItalic</a>
    | <a href="#con-timesbolditalic">TimesBoldItalic</a>
    | <a href="#con-symbol">Symbol</a>
    | <a href="#con-zapfdingbats">ZapfDingbats</a>
  type <a href="#type-font_handle">font_handle</a>
  val <a href="#val-standard14font">standard14Font</a> : standard14 -&gt; font_handle
  val <a href="#val-fromopentype">fromOpenType</a> : OpenType.font -&gt; font_handle
  val <a href="#val-encodeutf8">encodeUtf8</a> : font_handle * string -&gt; Word8Vector.vector
  val <a href="#val-encodekerningutf8">encodeKerningUtf8</a> : font_handle * string -&gt; PdfContent.tj_item list
  val <a href="#val-measureutf8">measureUtf8</a> : font_handle * real * string -&gt; real
  val <a href="#val-buildtounicodecmap">buildToUnicodeCMap</a> : (int * int) list -&gt; Word8Vector.vector
  val <a href="#val-parsetounicodecmap">parseToUnicodeCMap</a> : Word8Vector.vector -&gt; (int * int list) list
  val <a href="#val-embedintostore">embedIntoStore</a> : PdfCos.store * font_handle -&gt; PdfCos.store * PdfCos.obj_ref
end
</pre>

## Types

### <a name="type-standard14"></a>`standard14`

```sml
datatype standard14 =
    Courier
  | CourierBold
  | CourierOblique
  | CourierBoldOblique
  | Helvetica
  | HelveticaBold
  | HelveticaOblique
  | HelveticaBoldOblique
  | TimesRoman
  | TimesBold
  | TimesItalic
  | TimesBoldItalic
  | Symbol
  | ZapfDingbats
```

The 14 standard PDF built-in Type 1 font faces (ISO 32000-2 section 9.6.2.2).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-courier"></a>`Courier` |  | Courier regular monospace. |
| <a name="con-courierbold"></a>`CourierBold` |  | Courier bold monospace. |
| <a name="con-courieroblique"></a>`CourierOblique` |  | Courier oblique monospace. |
| <a name="con-courierboldoblique"></a>`CourierBoldOblique` |  | Courier bold oblique monospace. |
| <a name="con-helvetica"></a>`Helvetica` |  | Helvetica regular sans-serif. |
| <a name="con-helveticabold"></a>`HelveticaBold` |  | Helvetica bold sans-serif. |
| <a name="con-helveticaoblique"></a>`HelveticaOblique` |  | Helvetica oblique sans-serif. |
| <a name="con-helveticaboldoblique"></a>`HelveticaBoldOblique` |  | Helvetica bold oblique sans-serif. |
| <a name="con-timesroman"></a>`TimesRoman` |  | Times Roman regular serif. |
| <a name="con-timesbold"></a>`TimesBold` |  | Times bold serif. |
| <a name="con-timesitalic"></a>`TimesItalic` |  | Times italic serif. |
| <a name="con-timesbolditalic"></a>`TimesBoldItalic` |  | Times bold italic serif. |
| <a name="con-symbol"></a>`Symbol` |  | Adobe Symbol Greek and mathematical font. |
| <a name="con-zapfdingbats"></a>`ZapfDingbats` |  | ITC Zapf Dingbats ornamental symbol font. |

### <a name="type-font_handle"></a>`font_handle`

```sml
type font_handle
```

An opaque handle to a PDF font (Standard 14 or OpenType face) that tracks used glyphs for subsetting.

## Font constructors, encoding, and measurement

### <a name="val-standard14font"></a>`standard14Font`

```sml
val standard14Font : standard14 -> font_handle
```

`standard14Font f` creates a font handle for Standard 14 font `f`.

**Example** `Word8Vector.length (encodeUtf8 (standard14Font Helvetica, "PDF")) = 3`

### <a name="val-fromopentype"></a>`fromOpenType`

```sml
val fromOpenType : OpenType.font -> font_handle
```

`fromOpenType ot` creates a Unicode `/Type0` font handle backed by OpenType face `ot`.

Glyphs encoded through [`encodeUtf8`](#val-encodeutf8) and [`encodeKerningUtf8`](#val-encodekerningutf8) are recorded on the
handle so [`embedIntoStore`](#val-embedintostore) emits a minimal subsetted font stream.

### <a name="val-encodeutf8"></a>`encodeUtf8`

```sml
val encodeUtf8 : font_handle * string -> Word8Vector.vector
```

`encodeUtf8 (fh, text)` encodes UTF-8 `text` as raw PDF string bytes for `fh`.

Emits WinAnsi / font-specific single-byte codes for Standard 14 fonts and
big-endian 2-byte glyph IDs (`/Identity-H`) for OpenType fonts while recording
used `(gid, codepoint)` mappings on `fh`.

### <a name="val-encodekerningutf8"></a>`encodeKerningUtf8`

```sml
val encodeKerningUtf8 : font_handle * string -> PdfContent.tj_item list
```

`encodeKerningUtf8 (fh, text)` encodes UTF-8 `text` into `TJ` items with OpenType kerning adjustments.

Applies [`OpenTypeLayout.kerningPair`](../../opentype/sig/OPENTYPE_LAYOUT.md#val-kerningpair) between adjacent glyphs and negates
kerning values into thousandths of a text-space unit per ISO 32000-2 section 9.4.3.

### <a name="val-measureutf8"></a>`measureUtf8`

```sml
val measureUtf8 : font_handle * real * string -> real
```

`measureUtf8 (fh, fontSizePt, text)` computes the horizontal advance width of `text` in points at `fontSizePt`.

Uses built-in AFM widths for Standard 14 fonts and `hmtx` advances plus
[`OpenTypeLayout.kerningPair`](../../opentype/sig/OPENTYPE_LAYOUT.md#val-kerningpair) adjustments for OpenType fonts.

**Example** `Real.abs (measureUtf8 (standard14Font Courier, 10.0, "ABCD") - 24.0) < 1.0e~6`

## Adobe /ToUnicode CMap codec and COS embedding

### <a name="val-buildtounicodecmap"></a>`buildToUnicodeCMap`

```sml
val buildToUnicodeCMap : (int * int) list -> Word8Vector.vector
```

`buildToUnicodeCMap pairs` generates an Adobe Tech Note \#5411 `/ToUnicode` CMap from `(gid, codepoint)` pairs.

Emits chunks of at most 100 `beginbfchar` entries and encodes non-BMP code
points above `0xFFFF` as 8-hex-digit UTF-16BE surrogate pairs.

**Example** `parseToUnicodeCMap (buildToUnicodeCMap [(1, 65), (2, 0x1F600)]) = [(1, [65]), (2, [0x1F600])]`

### <a name="val-parsetounicodecmap"></a>`parseToUnicodeCMap`

```sml
val parseToUnicodeCMap : Word8Vector.vector -> (int * int list) list
```

`parseToUnicodeCMap bytes` parses `beginbfchar` and `beginbfrange` mappings from a `/ToUnicode` CMap stream.

Supports single-character, multi-character ligature, array-target `beginbfrange`,
and UTF-16BE surrogate-pair Unicode destinations, returning pairs sorted by source code.

### <a name="val-embedintostore"></a>`embedIntoStore`

```sml
val embedIntoStore : PdfCos.store * font_handle -> PdfCos.store * PdfCos.obj_ref
```

`embedIntoStore (st, fh)` embeds font `fh` and any required descriptor, subset font file, and `/ToUnicode` CMap into `st`.

Standard 14 fonts emit a `/Type1` dictionary; OpenType fonts emit a `/Type0`
`/Identity-H` font backed by a deterministically tagged subsetted `/CIDFontType2`
(`/FontFile2`) or `/CIDFontType0` (`/FontFile3` `/OpenType`) stream.

---

<sub>Generated by runedoc from lib/pdf/pdf\_font\_sig.sml; do not edit.</sub>
