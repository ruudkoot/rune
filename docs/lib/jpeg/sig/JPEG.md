# signature JPEG

[JPEG Codec](../README.md) &rsaquo; Graphics &rsaquo; **JPEG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/jpeg/jpeg\_sig.sml](../../../../lib/jpeg/jpeg_sig.sml) |

## Synopsis

```sml
signature JPEG
structure Jpeg :> JPEG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Jpeg`](../str/Jpeg.md) |  | [lib/jpeg/jpeg.sml](../../../../lib/jpeg/jpeg.sml) |

ITU-T T.81 JPEG, JFIF 1.02, Exif APP1, multi-chunk ICC APP2, and Adobe APP14
image codec.

Supports SOF0 Baseline, SOF1 Extended 8/12-bit, SOF2 Progressive decode and
encode, and SOF3 Lossless DPCM across RGB, YCbCr, inverted CMYK, and inverted
YCCK. Provides O(1) header inspection, bounded decoding with pre-allocation
limits, scaled 63-bit integer Loeffler-Ligtenberg-Moschytz and IEEE-754 float
8x8 FDCT/IDCT, fancy triangle chroma upsampling, and 2-pass Annex K.2 16-bit
length-limited optimal Huffman coding.

## Contents

[Types](#types) &middot;
[Default configuration values](#default-configuration-values) &middot;
[Non-decoding header inspection and decoding](#non-decoding-header-inspection-and-decoding) &middot;
[Encoding (Baseline SOF0 and Progressive SOF2)](#encoding-baseline-sof0-and-progressive-sof2) &middot;
[File I/O and lossless metadata editing](#file-io-and-lossless-metadata-editing)

## Interface

<pre>
signature JPEG =
sig
  datatype <a href="#type-mode">mode</a> =
      <a href="#con-baseline">Baseline</a>
    | <a href="#con-extendedsequential">ExtendedSequential</a>
    | <a href="#con-progressive">Progressive</a>
    | <a href="#con-lossless">Lossless</a>
  datatype <a href="#type-subsampling">subsampling</a> =
      <a href="#con-sub444">Sub444</a>
    | <a href="#con-sub422">Sub422</a>
    | <a href="#con-sub420">Sub420</a>
    | <a href="#con-sub440">Sub440</a>
    | <a href="#con-grayscale">Grayscale</a>
  datatype <a href="#type-upsampling">upsampling</a> =
      <a href="#con-fancytriangle">FancyTriangle</a>
    | <a href="#con-boxnearest">BoxNearest</a>
  datatype <a href="#type-dct_method">dct_method</a> =
      <a href="#con-fastintllm">FastIntLlm</a>
    | <a href="#con-floatreference">FloatReference</a>
  type <a href="#type-jfif">jfif</a> = {
    <a href="#fld-jfif.versionmajor">versionMajor</a> : int,
    <a href="#fld-jfif.versionminor">versionMinor</a> : int,
    <a href="#fld-jfif.units">units</a> : int,
    <a href="#fld-jfif.xdensity">xDensity</a> : int,
    <a href="#fld-jfif.ydensity">yDensity</a> : int
  }
  type <a href="#type-adobe">adobe</a> = {
    <a href="#fld-adobe.version">version</a> : int,
    <a href="#fld-adobe.flags0">flags0</a> : int,
    <a href="#fld-adobe.flags1">flags1</a> : int,
    <a href="#fld-adobe.transform">transform</a> : int
  }
  type <a href="#type-raw_app_marker">raw_app_marker</a> = {
    <a href="#fld-raw_app_marker.marker">marker</a> : int,
    <a href="#fld-raw_app_marker.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.jfif">jfif</a> : jfif option,
    <a href="#fld-metadata.exif">exif</a> : Exif.t option,
    <a href="#fld-metadata.icc">icc</a> : Icc.profile option,
    <a href="#fld-metadata.adobe">adobe</a> : adobe option,
    <a href="#fld-metadata.comments">comments</a> : string list,
    <a href="#fld-metadata.rawappmarkers">rawAppMarkers</a> : raw_app_marker list
  }
  type <a href="#type-header_info">header_info</a> = {
    <a href="#fld-header_info.width">width</a> : int,
    <a href="#fld-header_info.height">height</a> : int,
    <a href="#fld-header_info.precision">precision</a> : int,
    <a href="#fld-header_info.components">components</a> : int,
    <a href="#fld-header_info.mode">mode</a> : mode,
    <a href="#fld-header_info.subsampling">subsampling</a> : subsampling option,
    <a href="#fld-header_info.metadata">metadata</a> : metadata
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.image">image</a> : Image.t,
    <a href="#fld-document.info">info</a> : header_info
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxwidth">maxWidth</a> : int,
    <a href="#fld-limits.maxheight">maxHeight</a> : int,
    <a href="#fld-limits.maxpixels">maxPixels</a> : int,
    <a href="#fld-limits.maxmetadatabytes">maxMetadataBytes</a> : int,
    <a href="#fld-limits.maxscans">maxScans</a> : int
  }
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.limits">limits</a> : limits,
    <a href="#fld-decode_options.upsampling">upsampling</a> : upsampling,
    <a href="#fld-decode_options.dct">dct</a> : dct_method,
    <a href="#fld-decode_options.applyexiforientation">applyExifOrientation</a> : bool
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.quality">quality</a> : int,
    <a href="#fld-encode_options.subsampling">subsampling</a> : subsampling,
    <a href="#fld-encode_options.progressive">progressive</a> : bool,
    <a href="#fld-encode_options.optimizehuffman">optimizeHuffman</a> : bool,
    <a href="#fld-encode_options.restartinterval">restartInterval</a> : int,
    <a href="#fld-encode_options.dct">dct</a> : dct_method,
    <a href="#fld-encode_options.customquanttables">customQuantTables</a> : {luma : int vector, chroma : int vector} option,
    <a href="#fld-encode_options.metadata">metadata</a> : metadata
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidmarker">InvalidMarker</a>
    | <a href="#con-invalidframe">InvalidFrame</a>
    | <a href="#con-invalidscan">InvalidScan</a>
    | <a href="#con-invalidhuffmantable">InvalidHuffmanTable</a>
    | <a href="#con-invalidquanttable">InvalidQuantTable</a>
    | <a href="#con-invalidrestartmarker">InvalidRestartMarker</a>
    | <a href="#con-unsupportedarithmeticcoding">UnsupportedArithmeticCoding</a>
    | <a href="#con-unsupportedhierarchicalmode">UnsupportedHierarchicalMode</a>
    | <a href="#con-unsupportedprecision">UnsupportedPrecision</a>
    | <a href="#con-unsupportedimagelayout">UnsupportedImageLayout</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-truncateddata">TruncatedData</a>
  exception <a href="#exn-jpegerror">JpegError</a> of {<a href="#fld-jpegerror.code">code</a> : error_code, <a href="#fld-jpegerror.offset">offset</a> : int option, <a href="#fld-jpegerror.message">message</a> : string}
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-defaultmetadata">defaultMetadata</a> : metadata
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  val <a href="#val-inspectheader">inspectHeader</a> : Word8Vector.vector -&gt; header_info
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; Image.t
  val <a href="#val-decodewith">decodeWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Image.t
  val <a href="#val-decodewithlimits">decodeWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; Image.t
  val <a href="#val-decodedocument">decodeDocument</a> : decode_options -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-decodedocumentdefault">decodeDocumentDefault</a> : Word8Vector.vector -&gt; document
  val <a href="#val-decodedocumentwithlimits">decodeDocumentWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-encode">encode</a> : Image.t -&gt; Word8Vector.vector
  val <a href="#val-encodewith">encodeWith</a> : encode_options -&gt; Image.t -&gt; Word8Vector.vector
  val <a href="#val-inspectheaderfile">inspectHeaderFile</a> : string -&gt; header_info
  val <a href="#val-decodefile">decodeFile</a> : string -&gt; Image.t
  val <a href="#val-decodefilewith">decodeFileWith</a> : decode_options -&gt; string -&gt; Image.t
  val <a href="#val-decodefilewithlimits">decodeFileWithLimits</a> : limits -&gt; string -&gt; Image.t
  val <a href="#val-decodedocumentfile">decodeDocumentFile</a> : decode_options -&gt; string -&gt; document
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

### <a name="type-mode"></a>`mode`

```sml
datatype mode =
    Baseline
  | ExtendedSequential
  | Progressive
  | Lossless
```

ITU-T T.81 Huffman frame coding mode identified by the SOF marker.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-baseline"></a>`Baseline` |  | SOF0 (0xC0): 8-bit baseline sequential DCT. |
| <a name="con-extendedsequential"></a>`ExtendedSequential` |  | SOF1 (0xC1): 8-bit or 12-bit extended sequential DCT. |
| <a name="con-progressive"></a>`Progressive` |  | SOF2 (0xC2): 8-bit or 12-bit multi-scan progressive DCT. |
| <a name="con-lossless"></a>`Lossless` |  | SOF3 (0xC3): 2..16-bit lossless spatial DPCM. |

### <a name="type-subsampling"></a>`subsampling`

```sml
datatype subsampling =
    Sub444
  | Sub422
  | Sub420
  | Sub440
  | Grayscale
```

Standard chroma subsampling geometries for grayscale, YCbCr, and YCCK frames.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sub444"></a>`Sub444` |  | 4:4:4 full-resolution chroma (`1x1`, `1x1`, `1x1`). |
| <a name="con-sub422"></a>`Sub422` |  | 4:2:2 horizontal 2:1 chroma subsampling (`2x1`, `1x1`, `1x1`). |
| <a name="con-sub420"></a>`Sub420` |  | 4:2:0 horizontal and vertical 2:1 chroma subsampling (`2x2`, `1x1`, `1x1`). |
| <a name="con-sub440"></a>`Sub440` |  | 4:4:0 vertical 2:1 chroma subsampling (`1x2`, `1x1`, `1x1`). |
| <a name="con-grayscale"></a>`Grayscale` |  | Single-component grayscale (`1x1`). |

### <a name="type-upsampling"></a>`upsampling`

```sml
datatype upsampling =
    FancyTriangle
  | BoxNearest
```

Chroma upsampling filter applied when expanding subsampled components on decode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fancytriangle"></a>`FancyTriangle` |  | IJG separable `[3/4, 1/4]` linear triangle upsampling with edge clamping. |
| <a name="con-boxnearest"></a>`BoxNearest` |  | Nearest-neighbor box replication upsampling. |

### <a name="type-dct_method"></a>`dct_method`

```sml
datatype dct_method =
    FastIntLlm
  | FloatReference
```

8x8 forward and inverse DCT arithmetic backend.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fastintllm"></a>`FastIntLlm` |  | IJG ISLOW 13-bit fixed-point Loeffler-Ligtenberg-Moschytz 1D-separable DCT. |
| <a name="con-floatreference"></a>`FloatReference` |  | Exact IEEE-754 double-precision cosine reference DCT. |

### <a name="type-jfif"></a>`jfif`

```sml
type jfif = {
  versionMajor : int,
  versionMinor : int,
  units : int,
  xDensity : int,
  yDensity : int
}
```

Parsed JFIF 1.02 APP0 header fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jfif.versionmajor"></a>`versionMajor` | `int` | JFIF major version (normally `1`). |
| <a name="fld-jfif.versionminor"></a>`versionMinor` | `int` | JFIF minor version (normally `1` or `2`). |
| <a name="fld-jfif.units"></a>`units` | `int` | Density units (`0` aspect ratio, `1` dots/inch, `2` dots/cm). |
| <a name="fld-jfif.xdensity"></a>`xDensity` | `int` | Horizontal pixel density or aspect numerator. |
| <a name="fld-jfif.ydensity"></a>`yDensity` | `int` | Vertical pixel density or aspect denominator. |

### <a name="type-adobe"></a>`adobe`

```sml
type adobe = {
  version : int,
  flags0 : int,
  flags1 : int,
  transform : int
}
```

Parsed Adobe APP14 marker fields controlling RGB, YCbCr, CMYK, and YCCK polarity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adobe.version"></a>`version` | `int` | Adobe DCT filter version (typically `100`). |
| <a name="fld-adobe.flags0"></a>`flags0` | `int` | Adobe flags0 bitfield. |
| <a name="fld-adobe.flags1"></a>`flags1` | `int` | Adobe flags1 bitfield. |
| <a name="fld-adobe.transform"></a>`transform` | `int` | Color transform (`0` RGB/inverted CMYK, `1` YCbCr, `2` inverted YCCK). |

### <a name="type-raw_app_marker"></a>`raw_app_marker`

```sml
type raw_app_marker = {
  marker : int,
  data : Word8Vector.vector
}
```

An unrecognized or preserved APP0..APP15 marker segment payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_app_marker.marker"></a>`marker` | `int` | Marker code byte in `0xE0..0xEF`. |
| <a name="fld-raw_app_marker.data"></a>`data` | `Word8Vector.vector` | Marker payload bytes following the 2-byte segment length. |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  jfif : jfif option,
  exif : Exif.t option,
  icc : Icc.profile option,
  adobe : adobe option,
  comments : string list,
  rawAppMarkers : raw_app_marker list
}
```

Format-specific metadata extracted from or written to JPEG marker segments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.jfif"></a>`jfif` | `jfif option` | Parsed JFIF APP0 header, if present. |
| <a name="fld-metadata.exif"></a>`exif` | `Exif.t option` | Parsed Exif APP1 metadata, if present. |
| <a name="fld-metadata.icc"></a>`icc` | `Icc.profile option` | Reassembled multi-chunk APP2 ICC profile, if present. |
| <a name="fld-metadata.adobe"></a>`adobe` | `adobe option` | Parsed Adobe APP14 marker, if present. |
| <a name="fld-metadata.comments"></a>`comments` | `string list` | COM (0xFE) comment strings in stream order. |
| <a name="fld-metadata.rawappmarkers"></a>`rawAppMarkers` | `raw_app_marker list` | Preserved unrecognized APPn markers in stream order. |

### <a name="type-header_info"></a>`header_info`

```sml
type header_info = {
  width : int,
  height : int,
  precision : int,
  components : int,
  mode : mode,
  subsampling : subsampling option,
  metadata : metadata
}
```

Non-decoding header summary produced by [`inspectHeader`](#val-inspectheader) and [`decodeDocument`](#val-decodedocument).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_info.width"></a>`width` | `int` | Image width in pixels from SOF. |
| <a name="fld-header_info.height"></a>`height` | `int` | Image height in pixels from SOF (or DNL when decoded). |
| <a name="fld-header_info.precision"></a>`precision` | `int` | Sample bit precision (`8`, `12`, or `2..16` for Lossless). |
| <a name="fld-header_info.components"></a>`components` | `int` | Number of image components (`1`, `3`, or `4`). |
| <a name="fld-header_info.mode"></a>`mode` | `mode` | ITU-T T.81 frame coding mode. |
| <a name="fld-header_info.subsampling"></a>`subsampling` | `subsampling option` | Recognized standard subsampling geometry, or `NONE` for custom factors. |
| <a name="fld-header_info.metadata"></a>`metadata` | `metadata` | Leading JFIF, Exif, ICC, Adobe, COM, and raw APPn metadata. |

### <a name="type-document"></a>`document`

```sml
type document = {
  image : Image.t,
  info : header_info
}
```

Complete decoded JPEG image together with its frame header and metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.image"></a>`image` | `Image.t` | Decoded raster image (with Exif orientation applied if requested). |
| <a name="fld-document.info"></a>`info` | `header_info` | Frame header summary and extracted metadata. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxWidth : int,
  maxHeight : int,
  maxPixels : int,
  maxMetadataBytes : int,
  maxScans : int
}
```

Pre-allocation resource bounds enforced during JPEG decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxwidth"></a>`maxWidth` | `int` | Maximum allowed image width in pixels. |
| <a name="fld-limits.maxheight"></a>`maxHeight` | `int` | Maximum allowed image height in pixels. |
| <a name="fld-limits.maxpixels"></a>`maxPixels` | `int` | Maximum allowed total pixel count (`width * height`). |
| <a name="fld-limits.maxmetadatabytes"></a>`maxMetadataBytes` | `int` | Maximum cumulative APPn and COM payload bytes. |
| <a name="fld-limits.maxscans"></a>`maxScans` | `int` | Maximum allowed SOS scan segments (defends against scan bombs). |

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  limits : limits,
  upsampling : upsampling,
  dct : dct_method,
  applyExifOrientation : bool
}
```

Configurable decoding options for [`decodeWith`](#val-decodewith) and [`decodeDocument`](#val-decodedocument).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.limits"></a>`limits` | `limits` | Pre-allocation dimension, metadata, and scan limits. |
| <a name="fld-decode_options.upsampling"></a>`upsampling` | `upsampling` | Chroma upsampling algorithm. |
| <a name="fld-decode_options.dct"></a>`dct` | `dct_method` | Inverse 8x8 DCT arithmetic backend. |
| <a name="fld-decode_options.applyexiforientation"></a>`applyExifOrientation` | `bool` | When true, apply Exif Orientation tag `2..8` to the decoded image. |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  quality : int,
  subsampling : subsampling,
  progressive : bool,
  optimizeHuffman : bool,
  restartInterval : int,
  dct : dct_method,
  customQuantTables : {luma : int vector, chroma : int vector} option,
  metadata : metadata
}
```

Configurable encoding options for [`encodeWith`](#val-encodewith).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.quality"></a>`quality` | `int` | IJG quality factor in `1..100`. |
| <a name="fld-encode_options.subsampling"></a>`subsampling` | `subsampling` | Chroma subsampling layout for color images. |
| <a name="fld-encode_options.progressive"></a>`progressive` | `bool` | When true, emit multi-scan SOF2 progressive JPEG instead of SOF0 baseline. |
| <a name="fld-encode_options.optimizehuffman"></a>`optimizeHuffman` | `bool` | When true, build 2-pass Annex K.2 16-bit optimal Huffman tables. |
| <a name="fld-encode_options.restartinterval"></a>`restartInterval` | `int` | DRI restart interval in MCUs (`0` disables restart markers). |
| <a name="fld-encode_options.dct"></a>`dct` | `dct_method` | Forward 8x8 DCT arithmetic backend. |
| <a name="fld-encode_options.customquanttables"></a>`customQuantTables` | `{luma : int vector, chroma : int vector} option` | Optional 64-entry natural-order quantization tables (`1..255`). |
| <a name="fld-encode_options.metadata"></a>`metadata` | `metadata` | Optional JFIF, Exif, ICC, Adobe, COM, and raw APPn metadata to emit. |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidMarker
  | InvalidFrame
  | InvalidScan
  | InvalidHuffmanTable
  | InvalidQuantTable
  | InvalidRestartMarker
  | UnsupportedArithmeticCoding
  | UnsupportedHierarchicalMode
  | UnsupportedPrecision
  | UnsupportedImageLayout
  | LimitExceeded
  | TruncatedData
```

Structured diagnostic categories carried by [`JpegError`](#exn-jpegerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidmarker"></a>`InvalidMarker` |  | Missing SOI, malformed marker length, or unexpected marker code. |
| <a name="con-invalidframe"></a>`InvalidFrame` |  | Malformed, duplicate, missing, or invalid SOF/DNL frame header. |
| <a name="con-invalidscan"></a>`InvalidScan` |  | Malformed SOS header, bad spectral bounds, or corrupt entropy stream. |
| <a name="con-invalidhuffmantable"></a>`InvalidHuffmanTable` |  | Invalid DHT class/id, symbol count, or oversubscribed code table. |
| <a name="con-invalidquanttable"></a>`InvalidQuantTable` |  | Invalid DQT precision/id, zero table entry, or out-of-range quality. |
| <a name="con-invalidrestartmarker"></a>`InvalidRestartMarker` |  | Missing, out-of-sequence, or out-of-range DRI/RST0..RST7 marker. |
| <a name="con-unsupportedarithmeticcoding"></a>`UnsupportedArithmeticCoding` |  | Stream uses arithmetic coding (SOF9..SOF11 or DAC). |
| <a name="con-unsupportedhierarchicalmode"></a>`UnsupportedHierarchicalMode` |  | Stream uses hierarchical or differential mode (SOF5..7, SOF13..15, DHP, EXP). |
| <a name="con-unsupportedprecision"></a>`UnsupportedPrecision` |  | Sample bit precision is invalid for the frame coding mode. |
| <a name="con-unsupportedimagelayout"></a>`UnsupportedImageLayout` |  | Component count or input image layout is unsupported by JPEG. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Image dimensions, pixel count, metadata size, or scan count exceeds limits. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input stream ends before markers, entropy data, or EOI complete. |

### <a name="exn-jpegerror"></a>`JpegError`

```sml
exception JpegError of {code : error_code, offset : int option, message : string}
```

Raised on malformed JPEG streams, unsupported coding modes, or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jpegerror.code"></a>`code` | `error_code` |  |
| <a name="fld-jpegerror.offset"></a>`offset` | `int option` |  |
| <a name="fld-jpegerror.message"></a>`message` | `string` |  |

## Default configuration values

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default pre-allocation decode limits (`32768x32768`, 64 MP, 16 MiB metadata, 64 scans).

**Example** `#maxWidth defaultLimits = 32768 andalso #maxScans defaultLimits = 64`

### <a name="val-defaultmetadata"></a>`defaultMetadata`

```sml
val defaultMetadata : metadata
```

Empty JPEG metadata record with all optional markers unset and empty lists.

**Example** `not (Option.isSome (#exif defaultMetadata)) andalso List.null (#comments defaultMetadata)`

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default decode options ([`defaultLimits`](#val-defaultlimits), [`FancyTriangle`](#con-fancytriangle), [`FastIntLlm`](#con-fastintllm), `applyExifOrientation = false`).

**Example** `#upsampling defaultDecodeOptions = FancyTriangle andalso #dct defaultDecodeOptions = FastIntLlm`

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encode options (quality 85, [`Sub420`](#con-sub420), baseline SOF0, 2-pass optimal Huffman, [`FastIntLlm`](#con-fastintllm)).

**Example** `#quality defaultEncodeOptions = 85 andalso #subsampling defaultEncodeOptions = Sub420`

## Non-decoding header inspection and decoding

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> header_info
```

`inspectHeader bytes` parses SOI through SOF and leading metadata markers in O(1) without decoding scans.

**Raises** [`JpegError`](#exn-jpegerror) if SOI, SOF, or leading markers are malformed, truncated, or use unsupported coding modes.

**Example** `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40]} val info = inspectHeader (encode img) in #width info = 2 andalso #height info = 2 andalso #mode info = Baseline end`

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> Image.t
```

`decode bytes` decodes a JPEG stream into an [`Image.t`](../../image/sig/IMAGE.md#type-t) using [`defaultDecodeOptions`](#val-defaultdecodeoptions).

**Raises** [`JpegError`](#exn-jpegerror) if the stream is malformed, truncated, exceeds [`defaultLimits`](#val-defaultlimits), or uses unsupported modes.

**Example** `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w128, 0w128, 0w128, 0w128]} val out = decode (encode img) in Image.width out = 2 andalso Image.height out = 2 end`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : decode_options -> Word8Vector.vector -> Image.t
```

`decodeWith {limits, upsampling, dct, applyExifOrientation} bytes` decodes a JPEG stream with explicit options.

**Raises** [`JpegError`](#exn-jpegerror) if the stream is malformed, truncated, violates `limits`, or uses unsupported modes.

**Example** `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w64, 0w64, 0w64, 0w64]} val out = decodeWith defaultDecodeOptions (encode img) in Image.layout out = Image.Gray8 end`

### <a name="val-decodewithlimits"></a>`decodeWithLimits`

```sml
val decodeWithLimits : limits -> Word8Vector.vector -> Image.t
```

`decodeWithLimits limits bytes` decodes a JPEG stream enforcing `limits` with default decoder options.

**Raises** [`JpegError`](#exn-jpegerror) with [`LimitExceeded`](#con-limitexceeded) if dimensions, pixels, or metadata exceed `limits`, or on any JPEG decoding error.

### <a name="val-decodedocument"></a>`decodeDocument`

```sml
val decodeDocument : decode_options -> Word8Vector.vector -> document
```

`decodeDocument {limits, upsampling, dct, applyExifOrientation} bytes` decodes both pixel image and full metadata.

**Raises** [`JpegError`](#exn-jpegerror) if the stream is malformed, truncated, violates `limits`, or uses unsupported modes.

**Example** `let val img = Image.fromBytes {width = 3, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, fn _ => 0w120)} val doc = decodeDocument defaultDecodeOptions (encode img) in #width (#info doc) = 3 andalso Image.height (#image doc) = 2 end`

### <a name="val-decodedocumentdefault"></a>`decodeDocumentDefault`

```sml
val decodeDocumentDefault : Word8Vector.vector -> document
```

`decodeDocumentDefault bytes` decodes both pixel image and metadata using [`defaultDecodeOptions`](#val-defaultdecodeoptions).

### <a name="val-decodedocumentwithlimits"></a>`decodeDocumentWithLimits`

```sml
val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document
```

`decodeDocumentWithLimits limits bytes` decodes both pixel image and metadata enforcing `limits` with default decoder options.

## Encoding (Baseline SOF0 and Progressive SOF2)

### <a name="val-encode"></a>`encode`

```sml
val encode : Image.t -> Word8Vector.vector
```

`encode img` encodes `img` as a Baseline SOF0 JPEG stream using [`defaultEncodeOptions`](#val-defaultencodeoptions).

Natively encodes `Gray8`, `Rgb8`, and `Cmyk8` (emitting Adobe APP14 inverted YCCK), converts other image layouts cleanly via [`ImageConvert`](../../image/str/ImageConvert.md), and auto-embeds ICC profiles for `IccProfile`, `DisplayP3`, and `AdobeRgb1998`.

**Raises** [`JpegError`](#exn-jpegerror) if dimensions exceed 65535 or metadata exceeds marker limits.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w200]} val bs = encode img in Word8Vector.sub (bs, 0) = 0wxFF andalso Word8Vector.sub (bs, 1) = 0wxD8 end`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : encode_options -> Image.t -> Word8Vector.vector
```

`encodeWith {quality, subsampling, progressive, optimizeHuffman, restartInterval, dct, customQuantTables, metadata} img` encodes `img` with explicit options.

Supports Baseline SOF0 and Progressive SOF2 coding, quality 1..100, custom quantization tables, 2-pass optimal Huffman tables, restart intervals, and full metadata.

**Raises** [`JpegError`](#exn-jpegerror) if `quality` is outside `1..100`, `customQuantTables` or `restartInterval` is invalid, or limits are exceeded.

**Example** `let val img = Image.fromBytes {width = 4, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (48, fn _ => 0w128)} val opts = {quality = 90, subsampling = Sub444, progressive = true, optimizeHuffman = true, restartInterval = 0, dct = FastIntLlm, customQuantTables = NONE, metadata = defaultMetadata} in #mode (inspectHeader (encodeWith opts img)) = Progressive end`

## File I/O and lossless metadata editing

### <a name="val-inspectheaderfile"></a>`inspectHeaderFile`

```sml
val inspectHeaderFile : string -> header_info
```

`inspectHeaderFile path` reads JPEG header markers up to `SOS` from `path` in O(1) without reading entropy scan payloads.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : string -> Image.t
```

`decodeFile path` reads `path` and decodes it using [`defaultDecodeOptions`](#val-defaultdecodeoptions).

### <a name="val-decodefilewith"></a>`decodeFileWith`

```sml
val decodeFileWith : decode_options -> string -> Image.t
```

`decodeFileWith opts path` reads `path` and decodes it with explicit `opts`.

### <a name="val-decodefilewithlimits"></a>`decodeFileWithLimits`

```sml
val decodeFileWithLimits : limits -> string -> Image.t
```

`decodeFileWithLimits limits path` reads `path` and decodes it enforcing `limits`.

### <a name="val-decodedocumentfile"></a>`decodeDocumentFile`

```sml
val decodeDocumentFile : decode_options -> string -> document
```

`decodeDocumentFile opts path` reads `path` and decodes both pixels and metadata using `opts`.

### <a name="val-decodedocumentfilewithlimits"></a>`decodeDocumentFileWithLimits`

```sml
val decodeDocumentFileWithLimits : limits -> string -> document
```

`decodeDocumentFileWithLimits limits path` reads `path` and decodes both pixels and metadata enforcing `limits`.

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

`updateMetadata f bytes` updates `APPn` and `COM` metadata markers in `bytes` by applying `f`.

Rewrites metadata segments losslessly without decoding or re-encoding DCT coefficients or Huffman scan data.

**Raises** [`JpegError`](#exn-jpegerror) if `bytes` has invalid header markers or the updated metadata exceeds marker segment limits.

**Example** `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (12, fn _ => 0w100)} val b0 = encode img val b1 = updateMetadata (fn m => {jfif = #jfif m, exif = #exif m, icc = #icc m, adobe = #adobe m, comments = ["hi"], rawAppMarkers = #rawAppMarkers m}) b0 val info = inspectHeader b1 in #comments (#metadata info) = ["hi"] end`

### <a name="val-updatemetadatafile"></a>`updateMetadataFile`

```sml
val updateMetadataFile : (metadata -> metadata) -> string -> unit
```

`updateMetadataFile f path` updates JPEG metadata in `path` without re-encoding image scans and writes back to `path`.

### <a name="val-updatemetadataatomic"></a>`updateMetadataAtomic`

```sml
val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
```

`updateMetadataAtomic f path` updates JPEG metadata in `path` without re-encoding image scans and replaces `path` atomically.

---

<sub>Generated by runedoc from lib/jpeg/jpeg\_sig.sml; do not edit.</sub>
