# signature OPENTYPE

[OpenType and TrueType Fonts](../README.md) &rsaquo; Graphics &rsaquo; **OPENTYPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/opentype/opentype\_sig.sml](../../../../lib/opentype/opentype_sig.sml) |

## Synopsis

```sml
signature OPENTYPE
structure OpenType :> OPENTYPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpenType`](../str/OpenType.md) |  | [lib/opentype/opentype.sml](../../../../lib/opentype/opentype.sml) |

OpenType 1.9.1 and Apple TrueType sfnt / TTC container reader, inspector,
table-preserving modifier, and writer.

## Contents

[Types](#types) &middot;
[Parsing and serialization](#parsing-and-serialization) &middot;
[Font metadata, metrics, and cmap queries](#font-metadata-metrics-and-cmap-queries) &middot;
[Table access and table-preserving modification](#table-access-and-table-preserving-modification)

## Interface

<pre>
signature OPENTYPE =
sig
  type <a href="#type-font">font</a>
  datatype <a href="#type-flavor">flavor</a> =
      <a href="#con-truetype">TrueType</a>
    | <a href="#con-cff">Cff</a>
    | <a href="#con-cff2">Cff2</a>
  type <a href="#type-metrics">metrics</a> = {
    <a href="#fld-metrics.unitsperem">unitsPerEm</a> : int,
    <a href="#fld-metrics.ascender">ascender</a> : int,
    <a href="#fld-metrics.descender">descender</a> : int,
    <a href="#fld-metrics.linegap">lineGap</a> : int,
    <a href="#fld-metrics.xmin">xMin</a> : int,
    <a href="#fld-metrics.ymin">yMin</a> : int,
    <a href="#fld-metrics.xmax">xMax</a> : int,
    <a href="#fld-metrics.ymax">yMax</a> : int,
    <a href="#fld-metrics.numglyphs">numGlyphs</a> : int,
    <a href="#fld-metrics.macstyle">macStyle</a> : int,
    <a href="#fld-metrics.italicangle">italicAngle</a> : real,
    <a href="#fld-metrics.capheight">capHeight</a> : int option,
    <a href="#fld-metrics.xheight">xHeight</a> : int option,
    <a href="#fld-metrics.weightclass">weightClass</a> : int option
  }
  type <a href="#type-hmetric">hmetric</a> = {<a href="#fld-hmetric.advancewidth">advanceWidth</a> : int, <a href="#fld-hmetric.lsb">lsb</a> : int}
  type <a href="#type-vmetric">vmetric</a> = {<a href="#fld-vmetric.advanceheight">advanceHeight</a> : int, <a href="#fld-vmetric.tsb">tsb</a> : int}
  type <a href="#type-name_record">name_record</a> = {
    <a href="#fld-name_record.platformid">platformId</a> : int,
    <a href="#fld-name_record.encodingid">encodingId</a> : int,
    <a href="#fld-name_record.languageid">languageId</a> : int,
    <a href="#fld-name_record.nameid">nameId</a> : int,
    <a href="#fld-name_record.text">text</a> : string
  }
  type <a href="#type-permissions">permissions</a> = {
    <a href="#fld-permissions.fstype">fsType</a> : int,
    <a href="#fld-permissions.embeddable">embeddable</a> : bool,
    <a href="#fld-permissions.subsettable">subsettable</a> : bool,
    <a href="#fld-permissions.bitmaponly">bitmapOnly</a> : bool
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-invalidtabledirectory">InvalidTableDirectory</a>
    | <a href="#con-invalidchecksum">InvalidChecksum</a>
    | <a href="#con-missingrequiredtable">MissingRequiredTable</a>
    | <a href="#con-corrupttable">CorruptTable</a>
    | <a href="#con-unsupportedformat">UnsupportedFormat</a>
    | <a href="#con-recursionlimitexceeded">RecursionLimitExceeded</a>
    | <a href="#con-truncateddata">TruncatedData</a>
  exception <a href="#exn-opentypeerror">OpenTypeError</a> of {<a href="#fld-opentypeerror.code">code</a> : error_code, <a href="#fld-opentypeerror.offset">offset</a> : int option, <a href="#fld-opentypeerror.message">message</a> : string}
  val <a href="#val-parse">parse</a> : Word8Vector.vector -&gt; font
  val <a href="#val-parsecollection">parseCollection</a> : Word8Vector.vector -&gt; font vector
  val <a href="#val-tobytes">toBytes</a> : font -&gt; Word8Vector.vector
  val <a href="#val-tocollectionbytes">toCollectionBytes</a> : font vector -&gt; Word8Vector.vector
  val <a href="#val-flavor">flavor</a> : font -&gt; flavor
  val <a href="#val-metrics">metrics</a> : font -&gt; metrics
  val <a href="#val-glyphcount">glyphCount</a> : font -&gt; int
  val <a href="#val-glyphid">glyphId</a> : font * int -&gt; int option
  val <a href="#val-glyphidvariation">glyphIdVariation</a> : font * int * int -&gt; int option
  val <a href="#val-cmapentries">cmapEntries</a> : font -&gt; (int * int) list
  val <a href="#val-horizontalmetric">horizontalMetric</a> : font * int -&gt; hmetric
  val <a href="#val-verticalmetric">verticalMetric</a> : font * int -&gt; vmetric option
  val <a href="#val-glyphname">glyphName</a> : font * int -&gt; string option
  val <a href="#val-names">names</a> : font -&gt; name_record list
  val <a href="#val-familyname">familyName</a> : font -&gt; string option
  val <a href="#val-stylename">styleName</a> : font -&gt; string option
  val <a href="#val-postscriptname">postScriptName</a> : font -&gt; string option
  val <a href="#val-embeddingpermissions">embeddingPermissions</a> : font -&gt; permissions
  val <a href="#val-tabletags">tableTags</a> : font -&gt; string list
  val <a href="#val-rawtable">rawTable</a> : font * string -&gt; Word8Vector.vector option
  val <a href="#val-withrawtable">withRawTable</a> : font * string * Word8Vector.vector -&gt; font
  val <a href="#val-removetable">removeTable</a> : font * string -&gt; font
  val <a href="#val-withnames">withNames</a> : font * name_record list -&gt; font
  val <a href="#val-withcmapentries">withCmapEntries</a> : font * (int * int) list -&gt; font
  val <a href="#val-verifychecksums">verifyChecksums</a> : Word8Vector.vector -&gt; bool
end
</pre>

## Types

### <a name="type-font"></a>`font`

```sml
type font
```

A parsed OpenType or TrueType font face with cached tables, metrics, names, and cmap.

### <a name="type-flavor"></a>`flavor`

```sml
datatype flavor =
    TrueType
  | Cff
  | Cff2
```

Outline table flavor identified from the sfnt version and outline tables.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-truetype"></a>`TrueType` |  | TrueType quadratic outlines (`glyf`/`loca`, sfnt `0x00010000` or `true`). |
| <a name="con-cff"></a>`Cff` |  | OpenType CFF 1.0 cubic outlines (`CFF`, sfnt `OTTO`). |
| <a name="con-cff2"></a>`Cff2` |  | OpenType CFF2 variable cubic outlines (`CFF2`, sfnt `OTTO`). |

### <a name="type-metrics"></a>`metrics`

```sml
type metrics = {
  unitsPerEm : int,
  ascender : int,
  descender : int,
  lineGap : int,
  xMin : int,
  yMin : int,
  xMax : int,
  yMax : int,
  numGlyphs : int,
  macStyle : int,
  italicAngle : real,
  capHeight : int option,
  xHeight : int option,
  weightClass : int option
}
```

Font-wide vertical, horizontal, and typographic metrics from `head`, `hhea`, `maxp`, `post`, and `OS/2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metrics.unitsperem"></a>`unitsPerEm` | `int` |  |
| <a name="fld-metrics.ascender"></a>`ascender` | `int` |  |
| <a name="fld-metrics.descender"></a>`descender` | `int` |  |
| <a name="fld-metrics.linegap"></a>`lineGap` | `int` |  |
| <a name="fld-metrics.xmin"></a>`xMin` | `int` |  |
| <a name="fld-metrics.ymin"></a>`yMin` | `int` |  |
| <a name="fld-metrics.xmax"></a>`xMax` | `int` |  |
| <a name="fld-metrics.ymax"></a>`yMax` | `int` |  |
| <a name="fld-metrics.numglyphs"></a>`numGlyphs` | `int` |  |
| <a name="fld-metrics.macstyle"></a>`macStyle` | `int` |  |
| <a name="fld-metrics.italicangle"></a>`italicAngle` | `real` |  |
| <a name="fld-metrics.capheight"></a>`capHeight` | `int option` |  |
| <a name="fld-metrics.xheight"></a>`xHeight` | `int option` |  |
| <a name="fld-metrics.weightclass"></a>`weightClass` | `int option` |  |

### <a name="type-hmetric"></a>`hmetric`

```sml
type hmetric = {advanceWidth : int, lsb : int}
```

Horizontal advance width and left side bearing of a glyph from `hmtx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmetric.advancewidth"></a>`advanceWidth` | `int` |  |
| <a name="fld-hmetric.lsb"></a>`lsb` | `int` |  |

### <a name="type-vmetric"></a>`vmetric`

```sml
type vmetric = {advanceHeight : int, tsb : int}
```

Vertical advance height and top side bearing of a glyph from `vmtx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vmetric.advanceheight"></a>`advanceHeight` | `int` |  |
| <a name="fld-vmetric.tsb"></a>`tsb` | `int` |  |

### <a name="type-name_record"></a>`name_record`

```sml
type name_record = {
  platformId : int,
  encodingId : int,
  languageId : int,
  nameId : int,
  text : string
}
```

A single decoded record from the `name` table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-name_record.platformid"></a>`platformId` | `int` |  |
| <a name="fld-name_record.encodingid"></a>`encodingId` | `int` |  |
| <a name="fld-name_record.languageid"></a>`languageId` | `int` |  |
| <a name="fld-name_record.nameid"></a>`nameId` | `int` |  |
| <a name="fld-name_record.text"></a>`text` | `string` |  |

### <a name="type-permissions"></a>`permissions`

```sml
type permissions = {
  fsType : int,
  embeddable : bool,
  subsettable : bool,
  bitmapOnly : bool
}
```

Decoded `OS/2.fsType` embedding and subsetting permissions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-permissions.fstype"></a>`fsType` | `int` |  |
| <a name="fld-permissions.embeddable"></a>`embeddable` | `bool` |  |
| <a name="fld-permissions.subsettable"></a>`subsettable` | `bool` |  |
| <a name="fld-permissions.bitmaponly"></a>`bitmapOnly` | `bool` |  |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidHeader
  | InvalidTableDirectory
  | InvalidChecksum
  | MissingRequiredTable
  | CorruptTable
  | UnsupportedFormat
  | RecursionLimitExceeded
  | TruncatedData
```

Structured diagnostic categories carried by [`OpenTypeError`](#exn-opentypeerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Unrecognized or invalid sfnt or TTC header signature. |
| <a name="con-invalidtabledirectory"></a>`InvalidTableDirectory` |  | Malformed sfnt table directory or invalid 4-byte tag. |
| <a name="con-invalidchecksum"></a>`InvalidChecksum` |  | Table or whole-file checksum mismatch. |
| <a name="con-missingrequiredtable"></a>`MissingRequiredTable` |  | A required table such as `head`, `hhea`, `maxp`, or `hmtx` is absent. |
| <a name="con-corrupttable"></a>`CorruptTable` |  | Semantically invalid or inconsistent table payload. |
| <a name="con-unsupportedformat"></a>`UnsupportedFormat` |  | Unsupported container or table format version. |
| <a name="con-recursionlimitexceeded"></a>`RecursionLimitExceeded` |  | Composite glyph or CFF subroutine nesting exceeded the safety limit. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input ended before the expected table or record length. |

### <a name="exn-opentypeerror"></a>`OpenTypeError`

```sml
exception OpenTypeError of {code : error_code, offset : int option, message : string}
```

Raised when parsing, decoding, validating, or serializing OpenType data fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opentypeerror.code"></a>`code` | `error_code` |  |
| <a name="fld-opentypeerror.offset"></a>`offset` | `int option` |  |
| <a name="fld-opentypeerror.message"></a>`message` | `string` |  |

## Parsing and serialization

### <a name="val-parse"></a>`parse`

```sml
val parse : Word8Vector.vector -> font
```

`parse bytes` parses a single sfnt OpenType or TrueType font from `bytes`.

**Raises** [`OpenTypeError`](#exn-opentypeerror) if the header, directory, or required tables are invalid or truncated.

**Example** `(ignore (parse (Word8Vector.fromList [])); false) handle OpenTypeError {code = TruncatedData, ...} => true | OpenTypeError _ => false`

### <a name="val-parsecollection"></a>`parseCollection`

```sml
val parseCollection : Word8Vector.vector -> font vector
```

`parseCollection bytes` parses a `.ttc`/`.otc` collection or a single sfnt face.

A single sfnt font is returned as a one-element vector.

**Raises** [`OpenTypeError`](#exn-opentypeerror) if the container or any contained face is malformed.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : font -> Word8Vector.vector
```

`toBytes font` serializes `font` as a valid sfnt binary with sorted tags and checksums.

Computes per-table checksums and sets the `head` checkSumAdjustment field so the whole-file sum is `0xB1B0AFBA`.

### <a name="val-tocollectionbytes"></a>`toCollectionBytes`

```sml
val toCollectionBytes : font vector -> Word8Vector.vector
```

`toCollectionBytes fonts` serializes one or more faces as a version 1 `ttcf` collection.

Identical table payloads across faces are shared on 4-byte aligned boundaries.

**Raises** [`OpenTypeError`](#exn-opentypeerror) if `fonts` is empty.

## Font metadata, metrics, and cmap queries

### <a name="val-flavor"></a>`flavor`

```sml
val flavor : font -> flavor
```

`flavor font` returns whether `font` uses TrueType, CFF 1.0, or CFF2 outlines.

### <a name="val-metrics"></a>`metrics`

```sml
val metrics : font -> metrics
```

`metrics font` returns the parsed font-wide metrics record of `font`.

### <a name="val-glyphcount"></a>`glyphCount`

```sml
val glyphCount : font -> int
```

`glyphCount font` returns the total number of glyphs (`maxp` numGlyphs) in `font`.

### <a name="val-glyphid"></a>`glyphId`

```sml
val glyphId : font * int -> int option
```

`glyphId (font, cp)` maps Unicode code point `cp` to its glyph ID, or `NONE` if unmapped.

### <a name="val-glyphidvariation"></a>`glyphIdVariation`

```sml
val glyphIdVariation : font * int * int -> int option
```

`glyphIdVariation (font, cp, vs)` resolves a Format 14 Unicode Variation Sequence `(cp, vs)`.

### <a name="val-cmapentries"></a>`cmapEntries`

```sml
val cmapEntries : font -> (int * int) list
```

`cmapEntries font` returns all mapped `(codePoint, glyphId)` pairs in ascending code-point order.

### <a name="val-horizontalmetric"></a>`horizontalMetric`

```sml
val horizontalMetric : font * int -> hmetric
```

`horizontalMetric (font, gid)` returns the horizontal advance width and left side bearing for `gid`.

**Raises** [`OpenTypeError`](#exn-opentypeerror) if `gid` is outside `0 .. glyphCount font - 1`.

### <a name="val-verticalmetric"></a>`verticalMetric`

```sml
val verticalMetric : font * int -> vmetric option
```

`verticalMetric (font, gid)` returns the vertical metric for `gid` if `vhea` and `vmtx` exist.

### <a name="val-glyphname"></a>`glyphName`

```sml
val glyphName : font * int -> string option
```

`glyphName (font, gid)` returns the PostScript glyph name for `gid` from `post` v1.0, v2.0, or v2.5.

### <a name="val-names"></a>`names`

```sml
val names : font -> name_record list
```

`names font` returns all decoded records from the `name` table.

### <a name="val-familyname"></a>`familyName`

```sml
val familyName : font -> string option
```

`familyName font` returns the preferred font family name (`nameID = 1`), if present.

### <a name="val-stylename"></a>`styleName`

```sml
val styleName : font -> string option
```

`styleName font` returns the preferred font subfamily name (`nameID = 2`), if present.

### <a name="val-postscriptname"></a>`postScriptName`

```sml
val postScriptName : font -> string option
```

`postScriptName font` returns the preferred PostScript name (`nameID = 6`), if present.

### <a name="val-embeddingpermissions"></a>`embeddingPermissions`

```sml
val embeddingPermissions : font -> permissions
```

`embeddingPermissions font` returns the decoded `OS/2.fsType` embedding and subsetting flags.

## Table access and table-preserving modification

### <a name="val-tabletags"></a>`tableTags`

```sml
val tableTags : font -> string list
```

`tableTags font` returns the sorted list of 4-byte ASCII table tags in `font`.

### <a name="val-rawtable"></a>`rawTable`

```sml
val rawTable : font * string -> Word8Vector.vector option
```

`rawTable (font, tag)` returns the raw payload bytes of table `tag`, or `NONE` if absent.

### <a name="val-withrawtable"></a>`withRawTable`

```sml
val withRawTable : font * string * Word8Vector.vector -> font
```

`withRawTable (font, tag, data)` replaces or inserts table `tag` and refreshes parsed caches.

**Raises** [`OpenTypeError`](#exn-opentypeerror) if `tag` is not exactly 4 bytes long.

### <a name="val-removetable"></a>`removeTable`

```sml
val removeTable : font * string -> font
```

`removeTable (font, tag)` removes table `tag` if present and refreshes parsed caches.

### <a name="val-withnames"></a>`withNames`

```sml
val withNames : font * name_record list -> font
```

`withNames (font, recs)` encodes `recs` into a Format 0 `name` table and updates `font`.

### <a name="val-withcmapentries"></a>`withCmapEntries`

```sml
val withCmapEntries : font * (int * int) list -> font
```

`withCmapEntries (font, entries)` encodes `entries` as Format 4 (plus Format 12 if needed) and updates `font`.

### <a name="val-verifychecksums"></a>`verifyChecksums`

```sml
val verifyChecksums : Word8Vector.vector -> bool
```

`verifyChecksums bytes` reports whether every sfnt table checksum and the `0xB1B0AFBA` file sum hold.

**Example** `not (verifyChecksums (Word8Vector.fromList [0w0, 0w1, 0w2, 0w3]))`

---

<sub>Generated by runedoc from lib/opentype/opentype\_sig.sml; do not edit.</sub>
