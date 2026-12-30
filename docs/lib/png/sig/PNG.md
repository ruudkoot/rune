# signature PNG

[PNG Third Edition](../README.md) &rsaquo; Graphics &rsaquo; **PNG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/png/png\_sig.sml](../../../../lib/png/png_sig.sml) |

## Synopsis

```sml
signature PNG
structure Png :> PNG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Png`](../str/Png.md) |  | [lib/png/png.sml](../../../../lib/png/png.sml) |

W3C Portable Network Graphics (PNG) Third Edition reader, O(1) header
inspector, writer, metadata codec, and APNG animation decoder/encoder.

Supports all five PNG color types across bit depths 1, 2, 4, 8, and 16, all
five scanline filters plus adaptive minimum-SAD selection, Adam7 7-pass
interlacing, pre-allocation limits with bounded ZLIB decompression, PNG-3
color-space precedence (`cICP > iCCP > sRGB > cHRM+gAMA`), HDR/WCG chunks
(`cICP`, `mDCV`, `cLLI`), `iCCP`, `eXIf`, `tRNS`, `bKGD`, `pHYs`, `sBIT`,
`tIME`, `tEXt`/`zTXt`/`iTXt`, preserved unknown ancillary chunks, and APNG
(`acTL`, `fcTL`, `fdAT`) frame access, coalescing, and encoding.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Non-decoding header inspection and decoding](#non-decoding-header-inspection-and-decoding) &middot;
[Encoding (static PNG-3 and APNG)](#encoding-static-png-3-and-apng) &middot;
[File I/O and lossless metadata editing](#file-io-and-lossless-metadata-editing)

## Interface

<pre>
signature PNG =
sig
  datatype <a href="#type-filter_strategy">filter_strategy</a> =
      <a href="#con-adaptive">Adaptive</a>
    | <a href="#con-filternone">FilterNone</a>
    | <a href="#con-filtersub">FilterSub</a>
    | <a href="#con-filterup">FilterUp</a>
    | <a href="#con-filteraverage">FilterAverage</a>
    | <a href="#con-filterpaeth">FilterPaeth</a>
  datatype <a href="#type-dispose_op">dispose_op</a> =
      <a href="#con-disposenone">DisposeNone</a>
    | <a href="#con-disposebackground">DisposeBackground</a>
    | <a href="#con-disposeprevious">DisposePrevious</a>
  datatype <a href="#type-blend_op">blend_op</a> =
      <a href="#con-blendsource">BlendSource</a>
    | <a href="#con-blendover">BlendOver</a>
  type <a href="#type-cicp">cicp</a> = Icc.cicp_info
  type <a href="#type-mdcv">mdcv</a> = {
    <a href="#fld-mdcv.rx">rx</a> : real,
    <a href="#fld-mdcv.ry">ry</a> : real,
    <a href="#fld-mdcv.gx">gx</a> : real,
    <a href="#fld-mdcv.gy">gy</a> : real,
    <a href="#fld-mdcv.bx">bx</a> : real,
    <a href="#fld-mdcv.by">by</a> : real,
    <a href="#fld-mdcv.wx">wx</a> : real,
    <a href="#fld-mdcv.wy">wy</a> : real,
    <a href="#fld-mdcv.maxluminance">maxLuminance</a> : real,
    <a href="#fld-mdcv.minluminance">minLuminance</a> : real
  }
  type <a href="#type-clli">clli</a> = {
    <a href="#fld-clli.maxcll">maxCll</a> : real,
    <a href="#fld-clli.maxfall">maxFall</a> : real
  }
  type <a href="#type-text_chunk">text_chunk</a> = {
    <a href="#fld-text_chunk.keyword">keyword</a> : string,
    <a href="#fld-text_chunk.text">text</a> : string,
    <a href="#fld-text_chunk.compressed">compressed</a> : bool,
    <a href="#fld-text_chunk.languagetag">languageTag</a> : string option,
    <a href="#fld-text_chunk.translatedkeyword">translatedKeyword</a> : string option
  }
  type <a href="#type-phys">phys</a> = {
    <a href="#fld-phys.xperunit">xPerUnit</a> : int,
    <a href="#fld-phys.yperunit">yPerUnit</a> : int,
    <a href="#fld-phys.meterunit">meterUnit</a> : bool
  }
  type <a href="#type-time_stamp">time_stamp</a> = {
    <a href="#fld-time_stamp.year">year</a> : int,
    <a href="#fld-time_stamp.month">month</a> : int,
    <a href="#fld-time_stamp.day">day</a> : int,
    <a href="#fld-time_stamp.hour">hour</a> : int,
    <a href="#fld-time_stamp.minute">minute</a> : int,
    <a href="#fld-time_stamp.second">second</a> : int
  }
  type <a href="#type-sbit">sbit</a> = {
    <a href="#fld-sbit.channels">channels</a> : int vector
  }
  datatype <a href="#type-background">background</a> =
      <a href="#con-bggray">BgGray</a> of int
    | <a href="#con-bgrgb">BgRgb</a> of int * int * int
    | <a href="#con-bgindexed">BgIndexed</a> of int
  datatype <a href="#type-transparency_key">transparency_key</a> =
      <a href="#con-trnsgray">TrnsGray</a> of int
    | <a href="#con-trnsrgb">TrnsRgb</a> of int * int * int
  type <a href="#type-frame_control">frame_control</a> = {
    <a href="#fld-frame_control.seqnum">seqNum</a> : int,
    <a href="#fld-frame_control.width">width</a> : int,
    <a href="#fld-frame_control.height">height</a> : int,
    <a href="#fld-frame_control.xoffset">xOffset</a> : int,
    <a href="#fld-frame_control.yoffset">yOffset</a> : int,
    <a href="#fld-frame_control.delaynum">delayNum</a> : int,
    <a href="#fld-frame_control.delayden">delayDen</a> : int,
    <a href="#fld-frame_control.dispose">dispose</a> : dispose_op,
    <a href="#fld-frame_control.blend">blend</a> : blend_op
  }
  type <a href="#type-raw_chunk">raw_chunk</a> = {
    <a href="#fld-raw_chunk.tag">tag</a> : string,
    <a href="#fld-raw_chunk.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.cicp">cicp</a> : cicp option,
    <a href="#fld-metadata.iccp">iccp</a> : {name : string, profile : Icc.profile} option,
    <a href="#fld-metadata.srgbintent">srgbIntent</a> : Icc.rendering_intent option,
    <a href="#fld-metadata.chrm">chrm</a> : Image.chromaticities option,
    <a href="#fld-metadata.gamma">gamma</a> : real option,
    <a href="#fld-metadata.mdcv">mdcv</a> : mdcv option,
    <a href="#fld-metadata.clli">clli</a> : clli option,
    <a href="#fld-metadata.exif">exif</a> : Exif.t option,
    <a href="#fld-metadata.phys">phys</a> : phys option,
    <a href="#fld-metadata.time">time</a> : time_stamp option,
    <a href="#fld-metadata.sbit">sbit</a> : sbit option,
    <a href="#fld-metadata.background">background</a> : background option,
    <a href="#fld-metadata.trnskey">trnsKey</a> : transparency_key option,
    <a href="#fld-metadata.texts">texts</a> : text_chunk list,
    <a href="#fld-metadata.rawchunks">rawChunks</a> : raw_chunk list
  }
  type <a href="#type-animation">animation</a> = {
    <a href="#fld-animation.numplays">numPlays</a> : int,
    <a href="#fld-animation.defaultisfirstframe">defaultIsFirstFrame</a> : bool,
    <a href="#fld-animation.frames">frames</a> : {control : frame_control, subImage : Image.t} vector
  }
  type <a href="#type-header_info">header_info</a> = {
    <a href="#fld-header_info.width">width</a> : int,
    <a href="#fld-header_info.height">height</a> : int,
    <a href="#fld-header_info.bitdepth">bitDepth</a> : int,
    <a href="#fld-header_info.colortype">colorType</a> : int,
    <a href="#fld-header_info.interlaced">interlaced</a> : bool
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.header">header</a> : header_info,
    <a href="#fld-document.image">image</a> : Image.t,
    <a href="#fld-document.metadata">metadata</a> : metadata,
    <a href="#fld-document.animation">animation</a> : animation option
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxwidth">maxWidth</a> : int,
    <a href="#fld-limits.maxheight">maxHeight</a> : int,
    <a href="#fld-limits.maxpixels">maxPixels</a> : int,
    <a href="#fld-limits.maxmetadatabytes">maxMetadataBytes</a> : int,
    <a href="#fld-limits.maxframes">maxFrames</a> : int
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.compression">compression</a> : Deflate.level,
    <a href="#fld-encode_options.filter">filter</a> : filter_strategy,
    <a href="#fld-encode_options.interlace">interlace</a> : bool,
    <a href="#fld-encode_options.metadata">metadata</a> : metadata
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidsignature">InvalidSignature</a>
    | <a href="#con-invalidchunk">InvalidChunk</a>
    | <a href="#con-badcrc">BadCrc</a>
    | <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-invalidorder">InvalidOrder</a>
    | <a href="#con-unknowncriticalchunk">UnknownCriticalChunk</a>
    | <a href="#con-invalidpalette">InvalidPalette</a>
    | <a href="#con-invalidfilter">InvalidFilter</a>
    | <a href="#con-invalidzlib">InvalidZlib</a>
    | <a href="#con-invalidapng">InvalidApng</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-truncateddata">TruncatedData</a>
    | <a href="#con-unsupportedimagelayout">UnsupportedImageLayout</a>
  exception <a href="#exn-pngerror">PngError</a> of {<a href="#fld-pngerror.code">code</a> : error_code, <a href="#fld-pngerror.offset">offset</a> : int option, <a href="#fld-pngerror.message">message</a> : string}
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-defaultmetadata">defaultMetadata</a> : metadata
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  val <a href="#val-inspectheader">inspectHeader</a> : Word8Vector.vector -&gt; header_info
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; Image.t
  val <a href="#val-decodewithlimits">decodeWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; Image.t
  val <a href="#val-decodedocument">decodeDocument</a> : Word8Vector.vector -&gt; document
  val <a href="#val-decodedocumentwithlimits">decodeDocumentWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-coalesceanimation">coalesceAnimation</a> : document -&gt; {<a href="#fld-coalesceanimation.delayms">delayMs</a> : real, <a href="#fld-coalesceanimation.image">image</a> : Image.t} vector
  val <a href="#val-encode">encode</a> : Image.t -&gt; Word8Vector.vector
  val <a href="#val-encodewith">encodeWith</a> : encode_options -&gt; Image.t -&gt; Word8Vector.vector
  val <a href="#val-encodeanimation">encodeAnimation</a> : encode_options -&gt; {
    <a href="#fld-encodeanimation.numplays">numPlays</a> : int,
    <a href="#fld-encodeanimation.trimsubrects">trimSubRects</a> : bool,
    <a href="#fld-encodeanimation.frames">frames</a> : {delayNum : int, delayDen : int, image : Image.t} vector
  } -&gt; Word8Vector.vector
  val <a href="#val-inspectheaderfile">inspectHeaderFile</a> : string -&gt; header_info
  val <a href="#val-decodefile">decodeFile</a> : string -&gt; Image.t
  val <a href="#val-decodefilewithlimits">decodeFileWithLimits</a> : limits -&gt; string -&gt; Image.t
  val <a href="#val-decodedocumentfile">decodeDocumentFile</a> : string -&gt; document
  val <a href="#val-decodedocumentfilewithlimits">decodeDocumentFileWithLimits</a> : limits -&gt; string -&gt; document
  val <a href="#val-writefile">writeFile</a> : string -&gt; Image.t -&gt; unit
  val <a href="#val-writefilewith">writeFileWith</a> : encode_options -&gt; string -&gt; Image.t -&gt; unit
  val <a href="#val-writeatomic">writeAtomic</a> : string -&gt; Image.t -&gt; unit
  val <a href="#val-writeatomicwith">writeAtomicWith</a> : encode_options -&gt; string -&gt; Image.t -&gt; unit
  val <a href="#val-updatemetadata">updateMetadata</a> : (metadata -&gt; metadata) -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-updatemetadatafile">updateMetadataFile</a> : (metadata -&gt; metadata) -&gt; string -&gt; unit
  val <a href="#val-updatemetadataatomic">updateMetadataAtomic</a> : (metadata -&gt; metadata) -&gt; string -&gt; unit
end
</pre>

## Types

### <a name="type-filter_strategy"></a>`filter_strategy`

```sml
datatype filter_strategy =
    Adaptive
  | FilterNone
  | FilterSub
  | FilterUp
  | FilterAverage
  | FilterPaeth
```

Scanline pre-compression filter selection policy used by the PNG encoder.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-adaptive"></a>`Adaptive` |  | Evaluate all five filters per scanline and select minimum SAD (or [`FilterNone`](#con-filternone) for indexed/sub-8-bit images). |
| <a name="con-filternone"></a>`FilterNone` |  | Always emit filter type 0 (None). |
| <a name="con-filtersub"></a>`FilterSub` |  | Always emit filter type 1 (Sub). |
| <a name="con-filterup"></a>`FilterUp` |  | Always emit filter type 2 (Up). |
| <a name="con-filteraverage"></a>`FilterAverage` |  | Always emit filter type 3 (Average). |
| <a name="con-filterpaeth"></a>`FilterPaeth` |  | Always emit filter type 4 (Paeth). |

### <a name="type-dispose_op"></a>`dispose_op`

```sml
datatype dispose_op =
    DisposeNone
  | DisposeBackground
  | DisposePrevious
```

APNG frame disposal method applied to the frame rectangle after display (PNG-3 section 11.3.7.2).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-disposenone"></a>`DisposeNone` |  | Leave the canvas unchanged after displaying the frame. |
| <a name="con-disposebackground"></a>`DisposeBackground` |  | Clear the frame rectangle to transparent black `(0, 0, 0, 0)` after display. |
| <a name="con-disposeprevious"></a>`DisposePrevious` |  | Restore the frame rectangle to the canvas contents prior to rendering the frame. |

### <a name="type-blend_op"></a>`blend_op`

```sml
datatype blend_op =
    BlendSource
  | BlendOver
```

APNG frame compositing operator applied when rendering a sub-frame onto the canvas.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-blendsource"></a>`BlendSource` |  | Overwrite destination pixels in the frame rectangle directly with source pixels. |
| <a name="con-blendover"></a>`BlendOver` |  | Composite source pixels over destination pixels using unassociated source-over alpha blending. |

### <a name="type-cicp"></a>`cicp`

```sml
type cicp = Icc.cicp_info
```

Coding-independent code points carried in a PNG-3 `cICP` chunk (ITU-T H.273).

### <a name="type-mdcv"></a>`mdcv`

```sml
type mdcv = {
  rx : real,
  ry : real,
  gx : real,
  gy : real,
  bx : real,
  by : real,
  wx : real,
  wy : real,
  maxLuminance : real,
  minLuminance : real
}
```

Mastering Display Color Volume metadata carried in a PNG-3 `mDCV` chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mdcv.rx"></a>`rx` | `real` | Mastering display red primary x chromaticity. |
| <a name="fld-mdcv.ry"></a>`ry` | `real` | Mastering display red primary y chromaticity. |
| <a name="fld-mdcv.gx"></a>`gx` | `real` | Mastering display green primary x chromaticity. |
| <a name="fld-mdcv.gy"></a>`gy` | `real` | Mastering display green primary y chromaticity. |
| <a name="fld-mdcv.bx"></a>`bx` | `real` | Mastering display blue primary x chromaticity. |
| <a name="fld-mdcv.by"></a>`by` | `real` | Mastering display blue primary y chromaticity. |
| <a name="fld-mdcv.wx"></a>`wx` | `real` | Mastering display white point x chromaticity. |
| <a name="fld-mdcv.wy"></a>`wy` | `real` | Mastering display white point y chromaticity. |
| <a name="fld-mdcv.maxluminance"></a>`maxLuminance` | `real` | Maximum display luminance in cd/m^2. |
| <a name="fld-mdcv.minluminance"></a>`minLuminance` | `real` | Minimum display luminance in cd/m^2. |

### <a name="type-clli"></a>`clli`

```sml
type clli = {
  maxCll : real,
  maxFall : real
}
```

Content Light Level Information carried in a PNG-3 `cLLI` chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clli.maxcll"></a>`maxCll` | `real` | Maximum Content Light Level in cd/m^2. |
| <a name="fld-clli.maxfall"></a>`maxFall` | `real` | Maximum Frame-Average Light Level in cd/m^2. |

### <a name="type-text_chunk"></a>`text_chunk`

```sml
type text_chunk = {
  keyword : string,
  text : string,
  compressed : bool,
  languageTag : string option,
  translatedKeyword : string option
}
```

Decoded or to-be-encoded `tEXt`, `zTXt`, or `iTXt` textual metadata chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text_chunk.keyword"></a>`keyword` | `string` | 1\..79-byte Latin-1 keyword identifying the text item. |
| <a name="fld-text_chunk.text"></a>`text` | `string` | Latin-1 (`tEXt`/`zTXt`) or UTF-8 (`iTXt`) text payload. |
| <a name="fld-text_chunk.compressed"></a>`compressed` | `bool` | True for ZLIB-compressed `zTXt` or compressed `iTXt`. |
| <a name="fld-text_chunk.languagetag"></a>`languageTag` | `string option` | Optional BCP-47 language tag (`SOME` marks an `iTXt` chunk). |
| <a name="fld-text_chunk.translatedkeyword"></a>`translatedKeyword` | `string option` | Optional UTF-8 translated keyword (`SOME` marks an `iTXt` chunk). |

### <a name="type-phys"></a>`phys`

```sml
type phys = {
  xPerUnit : int,
  yPerUnit : int,
  meterUnit : bool
}
```

Physical pixel dimensions carried in a `pHYs` chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-phys.xperunit"></a>`xPerUnit` | `int` | Horizontal pixels per unit. |
| <a name="fld-phys.yperunit"></a>`yPerUnit` | `int` | Vertical pixels per unit. |
| <a name="fld-phys.meterunit"></a>`meterUnit` | `bool` | True when units are meters (`unit = 1`), false for aspect ratio only (`unit = 0`). |

### <a name="type-time_stamp"></a>`time_stamp`

```sml
type time_stamp = {
  year : int,
  month : int,
  day : int,
  hour : int,
  minute : int,
  second : int
}
```

Last-modification UTC timestamp carried in a `tIME` chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-time_stamp.year"></a>`year` | `int` | Full four-digit year (e.g. `2026`). |
| <a name="fld-time_stamp.month"></a>`month` | `int` | Month in `1..12`. |
| <a name="fld-time_stamp.day"></a>`day` | `int` | Day of month in `1..31`. |
| <a name="fld-time_stamp.hour"></a>`hour` | `int` | Hour in `0..23`. |
| <a name="fld-time_stamp.minute"></a>`minute` | `int` | Minute in `0..59`. |
| <a name="fld-time_stamp.second"></a>`second` | `int` | Second in `0..60` (allowing leap seconds). |

### <a name="type-sbit"></a>`sbit`

```sml
type sbit = {
  channels : int vector
}
```

Significant bits per source sample channel carried in an `sBIT` chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sbit.channels"></a>`channels` | `int vector` | Per-channel significant bit counts matching the PNG color type. |

### <a name="type-background"></a>`background`

```sml
datatype background =
    BgGray of int
  | BgRgb of int * int * int
  | BgIndexed of int
```

Suggested default background color carried in a `bKGD` chunk.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bggray"></a>`BgGray` | `int` | Grayscale background sample value for color types 0 and 4. |
| <a name="con-bgrgb"></a>`BgRgb` | `int * int * int` | RGB background sample triple `(r, g, b)` for color types 2 and 6. |
| <a name="con-bgindexed"></a>`BgIndexed` | `int` | Palette index for color type 3. |

### <a name="type-transparency_key"></a>`transparency_key`

```sml
datatype transparency_key =
    TrnsGray of int
  | TrnsRgb of int * int * int
```

Single-color transparency key carried in a `tRNS` chunk for color types 0 and 2.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-trnsgray"></a>`TrnsGray` | `int` | Raw unscaled grayscale sample value treated as fully transparent. |
| <a name="con-trnsrgb"></a>`TrnsRgb` | `int * int * int` | Raw unscaled RGB sample triple treated as fully transparent. |

### <a name="type-frame_control"></a>`frame_control`

```sml
type frame_control = {
  seqNum : int,
  width : int,
  height : int,
  xOffset : int,
  yOffset : int,
  delayNum : int,
  delayDen : int,
  dispose : dispose_op,
  blend : blend_op
}
```

Parsed APNG `fcTL` frame control record specifying sub-frame geometry, timing, disposal, and blending.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frame_control.seqnum"></a>`seqNum` | `int` | Monotonic APNG chunk sequence number. |
| <a name="fld-frame_control.width"></a>`width` | `int` | Sub-frame width in pixels (`>= 1`). |
| <a name="fld-frame_control.height"></a>`height` | `int` | Sub-frame height in pixels (`>= 1`). |
| <a name="fld-frame_control.xoffset"></a>`xOffset` | `int` | Horizontal offset within the canvas (`xOffset + width <= ihdrWidth`). |
| <a name="fld-frame_control.yoffset"></a>`yOffset` | `int` | Vertical offset within the canvas (`yOffset + height <= ihdrHeight`). |
| <a name="fld-frame_control.delaynum"></a>`delayNum` | `int` | Frame delay numerator in seconds (`0..65535`). |
| <a name="fld-frame_control.delayden"></a>`delayDen` | `int` | Frame delay denominator (`0` is interpreted as `100`). |
| <a name="fld-frame_control.dispose"></a>`dispose` | `dispose_op` | Disposal method applied after displaying the frame. |
| <a name="fld-frame_control.blend"></a>`blend` | `blend_op` | Compositing operator used to render the frame onto the canvas. |

### <a name="type-raw_chunk"></a>`raw_chunk`

```sml
type raw_chunk = {
  tag : string,
  data : Word8Vector.vector
}
```

Preserved unknown ancillary chunk with its 4-byte ASCII tag and raw payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_chunk.tag"></a>`tag` | `string` | 4-character ASCII chunk type name. |
| <a name="fld-raw_chunk.data"></a>`data` | `Word8Vector.vector` | Raw uninterpreted chunk payload bytes. |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  cicp : cicp option,
  iccp : {name : string, profile : Icc.profile} option,
  srgbIntent : Icc.rendering_intent option,
  chrm : Image.chromaticities option,
  gamma : real option,
  mdcv : mdcv option,
  clli : clli option,
  exif : Exif.t option,
  phys : phys option,
  time : time_stamp option,
  sbit : sbit option,
  background : background option,
  trnsKey : transparency_key option,
  texts : text_chunk list,
  rawChunks : raw_chunk list
}
```

Complete collection of parsed or writable PNG-3 ancillary metadata chunks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.cicp"></a>`cicp` | `cicp option` | Optional `cICP` H.273 coding-independent code points. |
| <a name="fld-metadata.iccp"></a>`iccp` | `{name : string, profile : Icc.profile} option` | Optional `iCCP` profile name and parsed ICC v2/v4 profile. |
| <a name="fld-metadata.srgbintent"></a>`srgbIntent` | `Icc.rendering_intent option` | Optional `sRGB` rendering intent. |
| <a name="fld-metadata.chrm"></a>`chrm` | `Image.chromaticities option` | Optional `cHRM` CIE 1931 chromaticity coordinates. |
| <a name="fld-metadata.gamma"></a>`gamma` | `real option` | Optional `gAMA` file gamma (`u32 / 100000.0`). |
| <a name="fld-metadata.mdcv"></a>`mdcv` | `mdcv option` | Optional `mDCV` mastering display color volume. |
| <a name="fld-metadata.clli"></a>`clli` | `clli option` | Optional `cLLI` content light level information. |
| <a name="fld-metadata.exif"></a>`exif` | `Exif.t option` | Optional `eXIf` TIFF/Exif metadata. |
| <a name="fld-metadata.phys"></a>`phys` | `phys option` | Optional `pHYs` physical pixel dimensions. |
| <a name="fld-metadata.time"></a>`time` | `time_stamp option` | Optional `tIME` UTC modification timestamp. |
| <a name="fld-metadata.sbit"></a>`sbit` | `sbit option` | Optional `sBIT` significant bit counts. |
| <a name="fld-metadata.background"></a>`background` | `background option` | Optional `bKGD` suggested background color. |
| <a name="fld-metadata.trnskey"></a>`trnsKey` | `transparency_key option` | Optional `tRNS` transparency key for color types 0 and 2. |
| <a name="fld-metadata.texts"></a>`texts` | `text_chunk list` | All `tEXt`, `zTXt`, and `iTXt` chunks in stream order. |
| <a name="fld-metadata.rawchunks"></a>`rawChunks` | `raw_chunk list` | Preserved unknown ancillary chunks in stream order. |

### <a name="type-animation"></a>`animation`

```sml
type animation = {
  numPlays : int,
  defaultIsFirstFrame : bool,
  frames : {control : frame_control, subImage : Image.t} vector
}
```

Decoded APNG animation payload carrying loop count, default-frame flag, and raw sub-frames.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-animation.numplays"></a>`numPlays` | `int` | Loop count from `acTL` (`0` means loop indefinitely). |
| <a name="fld-animation.defaultisfirstframe"></a>`defaultIsFirstFrame` | `bool` | True when an `fcTL` preceded `IDAT` so `IDAT` is frame 0. |
| <a name="fld-animation.frames"></a>`frames` | `{control : frame_control, subImage : Image.t} vector` | Ordered sequence of raw decoded APNG sub-frames. |

### <a name="type-header_info"></a>`header_info`

```sml
type header_info = {
  width : int,
  height : int,
  bitDepth : int,
  colorType : int,
  interlaced : bool
}
```

Decoded `IHDR` image header fields returned by [`inspectHeader`](#val-inspectheader) and stored on [`document`](#type-document).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_info.width"></a>`width` | `int` | Image width in pixels (`>= 1`). |
| <a name="fld-header_info.height"></a>`height` | `int` | Image height in pixels (`>= 1`). |
| <a name="fld-header_info.bitdepth"></a>`bitDepth` | `int` | Sample bit depth (`1`, `2`, `4`, `8`, or `16`). |
| <a name="fld-header_info.colortype"></a>`colorType` | `int` | PNG color type (`0`, `2`, `3`, `4`, or `6`). |
| <a name="fld-header_info.interlaced"></a>`interlaced` | `bool` | True when Adam7 interlacing (`interlace = 1`) is used. |

### <a name="type-document"></a>`document`

```sml
type document = {
  header : header_info,
  image : Image.t,
  metadata : metadata,
  animation : animation option
}
```

Full decoded PNG-3 document combining header, default image, metadata, and optional APNG animation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.header"></a>`header` | `header_info` | Validated `IHDR` fields. |
| <a name="fld-document.image"></a>`image` | `Image.t` | Decoded default (`IDAT`) raster image. |
| <a name="fld-document.metadata"></a>`metadata` | `metadata` | Parsed PNG-3 ancillary metadata chunks. |
| <a name="fld-document.animation"></a>`animation` | `animation option` | Parsed APNG animation data when `acTL` is present. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxWidth : int,
  maxHeight : int,
  maxPixels : int,
  maxMetadataBytes : int,
  maxFrames : int
}
```

Pre-allocation resource bounds enforced against untrusted PNG and APNG inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxwidth"></a>`maxWidth` | `int` | Maximum permitted image or sub-frame width in pixels. |
| <a name="fld-limits.maxheight"></a>`maxHeight` | `int` | Maximum permitted image or sub-frame height in pixels. |
| <a name="fld-limits.maxpixels"></a>`maxPixels` | `int` | Maximum permitted total pixel count (`width * height`). |
| <a name="fld-limits.maxmetadatabytes"></a>`maxMetadataBytes` | `int` | Maximum cumulative ancillary metadata byte budget (including decompressed payloads). |
| <a name="fld-limits.maxframes"></a>`maxFrames` | `int` | Maximum permitted APNG frame count (`acTL.numFrames`). |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  compression : Deflate.level,
  filter : filter_strategy,
  interlace : bool,
  metadata : metadata
}
```

Complete encoder configuration for [`encodeWith`](#val-encodewith) and [`encodeAnimation`](#val-encodeanimation).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.compression"></a>`compression` | `Deflate.level` | ZLIB/DEFLATE compression effort level. |
| <a name="fld-encode_options.filter"></a>`filter` | `filter_strategy` | Scanline filter selection strategy. |
| <a name="fld-encode_options.interlace"></a>`interlace` | `bool` | True to emit Adam7 interlaced scanlines, false for sequential rows. |
| <a name="fld-encode_options.metadata"></a>`metadata` | `metadata` | Explicit metadata chunks to write into the PNG stream. |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidSignature
  | InvalidChunk
  | BadCrc
  | InvalidHeader
  | InvalidOrder
  | UnknownCriticalChunk
  | InvalidPalette
  | InvalidFilter
  | InvalidZlib
  | InvalidApng
  | LimitExceeded
  | TruncatedData
  | UnsupportedImageLayout
```

Structured diagnostic categories reported through [`PngError`](#exn-pngerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidsignature"></a>`InvalidSignature` |  | Missing or mismatched 8-byte PNG file signature. |
| <a name="con-invalidchunk"></a>`InvalidChunk` |  | Malformed chunk length, type characters, or chunk payload format. |
| <a name="con-badcrc"></a>`BadCrc` |  | Chunk CRC-32 checksum mismatch. |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Missing, misplaced, or invalid `IHDR` dimensions, color type, depth, or methods. |
| <a name="con-invalidorder"></a>`InvalidOrder` |  | Chunk violates PNG-3 ordering, multiplicity, or `IDAT` contiguity rules. |
| <a name="con-unknowncriticalchunk"></a>`UnknownCriticalChunk` |  | Encountered an unrecognized critical chunk (uppercase first type byte). |
| <a name="con-invalidpalette"></a>`InvalidPalette` |  | Missing, forbidden, malformed `PLTE`, or out-of-range palette pixel index. |
| <a name="con-invalidfilter"></a>`InvalidFilter` |  | Encountered an unknown scanline filter type byte (`>= 5`). |
| <a name="con-invalidzlib"></a>`InvalidZlib` |  | Malformed ZLIB/DEFLATE stream or mismatched inflated scanline length. |
| <a name="con-invalidapng"></a>`InvalidApng` |  | Malformed `acTL`/`fcTL`/`fdAT` sequencing, bounds, frame count, or animation input. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Image dimensions, pixel count, frame count, or metadata bytes exceeded [`limits`](#type-limits). |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input stream ended prematurely before a chunk, `IEND`, or scanline completed. |
| <a name="con-unsupportedimagelayout"></a>`UnsupportedImageLayout` |  | Image layout or color space cannot be encoded as requested. |

### <a name="exn-pngerror"></a>`PngError`

```sml
exception PngError of {code : error_code, offset : int option, message : string}
```

Raised on malformed PNG/APNG input, CRC or ZLIB errors, security limit violations, or invalid encoder arguments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pngerror.code"></a>`code` | `error_code` |  |
| <a name="fld-pngerror.offset"></a>`offset` | `int option` |  |
| <a name="fld-pngerror.message"></a>`message` | `string` |  |

## Defaults

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default pre-allocation limits (`32768 x 32768`, 64 MP, 16 MiB metadata, 64 APNG frames).

**Example** `#maxWidth defaultLimits = 32768 andalso #maxHeight defaultLimits = 32768 andalso #maxPixels defaultLimits = 67108864 andalso #maxMetadataBytes defaultLimits = 16777216 andalso #maxFrames defaultLimits = 64`

### <a name="val-defaultmetadata"></a>`defaultMetadata`

```sml
val defaultMetadata : metadata
```

Empty PNG-3 metadata record with all optional chunks set to `NONE` and empty text and raw chunk lists.

**Example** `null (#texts defaultMetadata) andalso null (#rawChunks defaultMetadata)`

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encoding options ([`Deflate.Default`](../../compress/sig/DEFLATE.md#con-default), [`Adaptive`](#con-adaptive) filtering, non-interlaced, [`defaultMetadata`](#val-defaultmetadata)).

**Example** `#filter defaultEncodeOptions = Adaptive andalso not (#interlace defaultEncodeOptions)`

## Non-decoding header inspection and decoding

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> header_info
```

`inspectHeader bytes` validates the 8-byte PNG signature and `IHDR` chunk (including CRC-32) in O(1) without reading `IDAT`.

**Raises** [`PngError`](#exn-pngerror) if the signature is wrong, `IHDR` is missing, truncated, fails CRC-32, or has invalid fields.

**Example** `let val img = Image.fromBytes {width = 2, height = 3, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, fn _ => 0w0)} val h = inspectHeader (encode img) in #width h = 2 andalso #height h = 3 andalso #colorType h = 2 andalso #bitDepth h = 8 end`

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> Image.t
```

`decode bytes` decodes the default image of a PNG datastream using [`defaultLimits`](#val-defaultlimits).

Applies PNG-3 color-space precedence (`cICP > iCCP > sRGB > cHRM+gAMA > untagged`), promotes `tRNS` keys on color types 0 and 2 to straight alpha, and unpacks 1/2/4/8/16-bit and Adam7 streams.

**Raises** [`PngError`](#exn-pngerror) on malformed PNG data, CRC/ZLIB errors, or limit violations.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40]} in Image.getRgba8 (decode (encode img), 0, 0) = (0w10, 0w20, 0w30, 0w40) end`

### <a name="val-decodewithlimits"></a>`decodeWithLimits`

```sml
val decodeWithLimits : limits -> Word8Vector.vector -> Image.t
```

`decodeWithLimits limits bytes` decodes the default image of a PNG datastream enforcing `limits` before allocating buffers.

**Raises** [`PngError`](#exn-pngerror) with [`LimitExceeded`](#con-limitexceeded) if header dimensions, pixel count, or metadata bytes exceed `limits`, or on any PNG decoding error.

**Example** `let val img = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w12, 0w34]} in Image.toCompactBytes (decodeWithLimits defaultLimits (encode img)) = Word8Vector.fromList [0w12, 0w34] end`

### <a name="val-decodedocument"></a>`decodeDocument`

```sml
val decodeDocument : Word8Vector.vector -> document
```

`decodeDocument bytes` decodes a full PNG-3 / APNG document (header, default image, metadata, and optional animation) using [`defaultLimits`](#val-defaultlimits).

**Raises** [`PngError`](#exn-pngerror) on malformed PNG/APNG data, CRC/ZLIB errors, or limit violations.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3]} val doc = decodeDocument (encode img) in #bitDepth (#header doc) = 8 andalso not (Option.isSome (#animation doc)) end`

### <a name="val-decodedocumentwithlimits"></a>`decodeDocumentWithLimits`

```sml
val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document
```

`decodeDocumentWithLimits limits bytes` decodes a full PNG-3 / APNG document enforcing `limits`.

Checks `IHDR`, every `fcTL` frame, APNG frame count, and ancillary metadata budgets before allocating buffers.

**Raises** [`PngError`](#exn-pngerror) with [`LimitExceeded`](#con-limitexceeded) if any limit is exceeded, or on any PNG/APNG decoding error.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w7]} val doc = decodeDocumentWithLimits defaultLimits (encode img) in #colorType (#header doc) = 0 end`

### <a name="val-coalesceanimation"></a>`coalesceAnimation`

```sml
val coalesceAnimation : document -> {delayMs : real, image : Image.t} vector
```

`coalesceAnimation doc` renders all APNG frames of `doc` onto a full canvas according to PNG-3 section 11.3.7 disposal and blending rules.

Returns a single-frame vector containing `#image doc` with `delayMs = 0.0` when `#animation doc` is `NONE`. Preserves 8-bit or 16-bit depth (`Rgba8` or `Rgba16`, `Unassociated`) and converts `(delayNum, delayDen)` to milliseconds (`delayDen = 0` treated as `100`).

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w5, 0w6, 0w7, 0w255]} val frames = coalesceAnimation (decodeDocument (encode img)) in Vector.length frames = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coalesceanimation.delayms"></a>`delayMs` | `real` |  |
| <a name="fld-coalesceanimation.image"></a>`image` | `Image.t` |  |

## Encoding (static PNG-3 and APNG)

### <a name="val-encode"></a>`encode`

```sml
val encode : Image.t -> Word8Vector.vector
```

`encode img` encodes `img` as a PNG-3 datastream using [`defaultEncodeOptions`](#val-defaultencodeoptions).

Automatically converts premultiplied alpha to unassociated, `Bgra8` to `Rgba8`, floating-point layouts to `Rgba16`, and `Cmyk8`/`Cmyk16` to `Rgb8`/`Rgb16`, and emits a color-space chunk matching `Image.colorSpace img`.

**Raises** [`PngError`](#exn-pngerror) if an image or metadata argument cannot be validly encoded.

**Example** `Word8Vector.sub (encode (Image.fromBytes {width = 1, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w0]}), 0) = 0wx89`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : encode_options -> Image.t -> Word8Vector.vector
```

`encodeWith opts img` encodes `img` as a PNG-3 datastream using explicit compression, filter strategy, interlacing, and metadata options.

When `#metadata opts` omits all color-space chunks ([`cicp`](#type-cicp), `iccp`, `srgbIntent`, `chrm`, `gamma`), automatically emits the chunk corresponding to `Image.colorSpace img`.

**Raises** [`PngError`](#exn-pngerror) if metadata fields (such as chunk tags, text keywords, or timestamps) are invalid.

**Example** `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (12, Word8.fromInt)} val opts = {compression = Deflate.Fast, filter = FilterPaeth, interlace = true, metadata = defaultMetadata} in Image.toCompactBytes (decode (encodeWith opts img)) = Image.toCompactBytes img end`

### <a name="val-encodeanimation"></a>`encodeAnimation`

```sml
val encodeAnimation : encode_options -> {
  numPlays : int,
  trimSubRects : bool,
  frames : {delayNum : int, delayDen : int, image : Image.t} vector
} -> Word8Vector.vector
```

`encodeAnimation opts {numPlays, trimSubRects, frames}` encodes an APNG animation datastream (`acTL`, `fcTL`, `IDAT`, `fdAT`).

All frames must share identical canvas dimensions. When `trimSubRects` is true, frames after frame 0 are trimmed to the minimal bounding rectangle changed relative to the preceding frame with [`DisposeNone`](#con-disposenone) and [`BlendSource`](#con-blendsource).

**Raises** [`PngError`](#exn-pngerror) ([`InvalidApng`](#con-invalidapng)) if `frames` is empty, frame dimensions differ, `numPlays < 0`, or delay values fall outside `0..65535`.

**Example** `let val f0 = Image.fromBytes {width = 2, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w255, 0w4, 0w5, 0w6, 0w255]} val f1 = Image.fromBytes {width = 2, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w255, 0w9, 0w8, 0w7, 0w255]} val bytes = encodeAnimation defaultEncodeOptions {numPlays = 0, trimSubRects = true, frames = Vector.fromList [{delayNum = 1, delayDen = 10, image = f0}, {delayNum = 1, delayDen = 10, image = f1}]} val out = coalesceAnimation (decodeDocument bytes) in Vector.length out = 2 andalso Image.getRgba8 (#image (Vector.sub (out, 1)), 1, 0) = (0w9, 0w8, 0w7, 0w255) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeanimation.numplays"></a>`numPlays` | `int` |  |
| <a name="fld-encodeanimation.trimsubrects"></a>`trimSubRects` | `bool` |  |
| <a name="fld-encodeanimation.frames"></a>`frames` | `{delayNum : int, delayDen : int, image : Image.t} vector` |  |

## File I/O and lossless metadata editing

### <a name="val-inspectheaderfile"></a>`inspectHeaderFile`

```sml
val inspectHeaderFile : string -> header_info
```

`inspectHeaderFile path` validates the PNG signature and `IHDR` chunk at the start of `path` in O(1) without reading `IDAT`.

**Raises** [`PngError`](#exn-pngerror) on malformed PNG headers or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file read failure.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : string -> Image.t
```

`decodeFile path` reads `path` and decodes its default image using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodefilewithlimits"></a>`decodeFileWithLimits`

```sml
val decodeFileWithLimits : limits -> string -> Image.t
```

`decodeFileWithLimits limits path` reads `path` and decodes its default image enforcing `limits`.

### <a name="val-decodedocumentfile"></a>`decodeDocumentFile`

```sml
val decodeDocumentFile : string -> document
```

`decodeDocumentFile path` reads `path` and decodes the full PNG-3 / APNG document using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodedocumentfilewithlimits"></a>`decodeDocumentFileWithLimits`

```sml
val decodeDocumentFileWithLimits : limits -> string -> document
```

`decodeDocumentFileWithLimits limits path` reads `path` and decodes the full PNG-3 / APNG document enforcing `limits`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> Image.t -> unit
```

`writeFile path img` encodes `img` with [`defaultEncodeOptions`](#val-defaultencodeoptions) and writes it to `path`.

### <a name="val-writefilewith"></a>`writeFileWith`

```sml
val writeFileWith : encode_options -> string -> Image.t -> unit
```

`writeFileWith opts path img` encodes `img` with `opts` and writes it to `path`.

### <a name="val-writeatomic"></a>`writeAtomic`

```sml
val writeAtomic : string -> Image.t -> unit
```

`writeAtomic path img` encodes `img` with [`defaultEncodeOptions`](#val-defaultencodeoptions) and writes it atomically to `path` via [`FileIo.withAtomicFile`](../../io/sig/FILE_IO.md#val-withatomicfile).

### <a name="val-writeatomicwith"></a>`writeAtomicWith`

```sml
val writeAtomicWith : encode_options -> string -> Image.t -> unit
```

`writeAtomicWith opts path img` encodes `img` with `opts` and writes it atomically to `path` via [`FileIo.withAtomicFile`](../../io/sig/FILE_IO.md#val-withatomicfile).

### <a name="val-updatemetadata"></a>`updateMetadata`

```sml
val updateMetadata : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector
```

`updateMetadata f bytes` updates ancillary metadata chunks in `bytes` by applying `f` without decompressing or recompressing `IDAT`/`fdAT` pixel payloads.

**Raises** [`PngError`](#exn-pngerror) if `bytes` fails PNG validation or if the resulting metadata contains invalid chunk fields.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3]} val b0 = encode img val b1 = updateMetadata (fn m => {cicp = #cicp m, iccp = #iccp m, srgbIntent = #srgbIntent m, chrm = #chrm m, gamma = #gamma m, mdcv = #mdcv m, clli = #clli m, exif = #exif m, phys = #phys m, time = #time m, sbit = #sbit m, background = #background m, trnsKey = #trnsKey m, texts = [{keyword = "Title", text = "Hi", compressed = false, languageTag = NONE, translatedKeyword = NONE}], rawChunks = #rawChunks m}) b0 val doc = decodeDocument b1 in length (#texts (#metadata doc)) = 1 andalso Image.toCompactBytes (#image doc) = Word8Vector.fromList [0w1, 0w2, 0w3] end`

### <a name="val-updatemetadatafile"></a>`updateMetadataFile`

```sml
val updateMetadataFile : (metadata -> metadata) -> string -> unit
```

`updateMetadataFile f path` updates ancillary metadata in `path` without recompressing pixel data and writes the result back to `path`.

### <a name="val-updatemetadataatomic"></a>`updateMetadataAtomic`

```sml
val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
```

`updateMetadataAtomic f path` updates ancillary metadata in `path` without recompressing pixel data and replaces `path` atomically.

---

<sub>Generated by runedoc from lib/png/png\_sig.sml; do not edit.</sub>
