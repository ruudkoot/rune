# signature TIFF

[TIFF 6.0 and BigTIFF](../README.md) &rsaquo; Graphics &rsaquo; **TIFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/tiff/tiff\_sig.sml](../../../../lib/tiff/tiff_sig.sml) |

## Synopsis

```sml
signature TIFF
structure Tiff :> TIFF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tiff`](../str/Tiff.md) |  | [lib/tiff/tiff.sml](../../../../lib/tiff/tiff.sml) |

Multi-page TIFF 6.0 and 64-bit BigTIFF image reader, header inspector,
writer, and tag-preserving modifier over lib/image.

Supports little-endian ('II') and big-endian ('MM') Classic TIFF (0x002A)
and BigTIFF (0x002B), strips and tiles, chunky and planar layouts,
1/2/4/8/16/32-bit integer and 32/64-bit IEEE float samples, WhiteIsZero,
BlackIsZero, RGB, PaletteColor, CMYK, YCbCr, CIELab, and ICCLab
photometrics, associated and unassociated ExtraSamples alpha, Uncompressed,
CCITT 1D/Group 3/Group 4, LZW, PackBits, Deflate, and Tech Note \#2 JPEG (7),
horizontal (2) and floating-point (3) predictors, ICC/Exif/DPI/Orientation
metadata, and cycle-safe pre-allocation limits.

## Contents

[Types](#types) &middot;
[Default configuration values](#default-configuration-values) &middot;
[Inspection and decoding](#inspection-and-decoding) &middot;
[Encoding](#encoding) &middot;
[File I/O and lossless metadata editing](#file-io-and-lossless-metadata-editing)

## Interface

<pre>
signature TIFF =
sig
  datatype <a href="#type-byte_order">byte_order</a> = datatype Binary.order
  datatype <a href="#type-compression">compression</a> =
      <a href="#con-uncompressed">Uncompressed</a>
    | <a href="#con-ccitt1d">Ccitt1D</a>
    | <a href="#con-ccittgroup3">CcittGroup3</a>
    | <a href="#con-ccittgroup4">CcittGroup4</a>
    | <a href="#con-lzw">Lzw</a>
    | <a href="#con-jpeg">Jpeg</a>
    | <a href="#con-deflate">Deflate</a>
    | <a href="#con-packbits">PackBits</a>
  datatype <a href="#type-predictor">predictor</a> =
      <a href="#con-prednone">PredNone</a>
    | <a href="#con-predhorizontal">PredHorizontal</a>
    | <a href="#con-predfloatingpoint">PredFloatingPoint</a>
  datatype <a href="#type-storage">storage</a> =
      <a href="#con-strips">Strips</a> of int
    | <a href="#con-tiles">Tiles</a> of {<a href="#fld-tiles.tilewidth">tileWidth</a> : int, <a href="#fld-tiles.tileheight">tileHeight</a> : int}
  datatype <a href="#type-band_data">band_data</a> =
      <a href="#con-bandu8">BandU8</a> of Word8Vector.vector
    | <a href="#con-bands8">BandS8</a> of int vector
    | <a href="#con-bandu16">BandU16</a> of int vector
    | <a href="#con-bands16">BandS16</a> of int vector
    | <a href="#con-bandu32">BandU32</a> of Word32.word vector
    | <a href="#con-bands32">BandS32</a> of Int32.int vector
    | <a href="#con-bandf32">BandF32</a> of real vector
    | <a href="#con-bandf64">BandF64</a> of real vector
  type <a href="#type-raw_bands">raw_bands</a> = {
    <a href="#fld-raw_bands.width">width</a> : int,
    <a href="#fld-raw_bands.height">height</a> : int,
    <a href="#fld-raw_bands.samplesperpixel">samplesPerPixel</a> : int,
    <a href="#fld-raw_bands.planar">planar</a> : bool,
    <a href="#fld-raw_bands.bands">bands</a> : band_data vector
  }
  type <a href="#type-raw_tag">raw_tag</a> = {
    <a href="#fld-raw_tag.tag">tag</a> : int,
    <a href="#fld-raw_tag.fieldtype">fieldType</a> : int,
    <a href="#fld-raw_tag.count">count</a> : int,
    <a href="#fld-raw_tag.bytes">bytes</a> : Word8Vector.vector
  }
  type <a href="#type-page_info">page_info</a> = {
    <a href="#fld-page_info.width">width</a> : int,
    <a href="#fld-page_info.height">height</a> : int,
    <a href="#fld-page_info.samplesperpixel">samplesPerPixel</a> : int,
    <a href="#fld-page_info.bitspersample">bitsPerSample</a> : int vector,
    <a href="#fld-page_info.sampleformat">sampleFormat</a> : int,
    <a href="#fld-page_info.photometric">photometric</a> : int,
    <a href="#fld-page_info.compression">compression</a> : compression,
    <a href="#fld-page_info.planar">planar</a> : bool,
    <a href="#fld-page_info.tiled">tiled</a> : bool,
    <a href="#fld-page_info.orientation">orientation</a> : int option
  }
  type <a href="#type-page">page</a> = {
    <a href="#fld-page.image">image</a> : Image.t,
    <a href="#fld-page.info">info</a> : page_info,
    <a href="#fld-page.exif">exif</a> : Exif.t option,
    <a href="#fld-page.icc">icc</a> : Icc.profile option,
    <a href="#fld-page.dpi">dpi</a> : {x : real, y : real} option,
    <a href="#fld-page.rawtags">rawTags</a> : raw_tag list
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.byteorder">byteOrder</a> : byte_order,
    <a href="#fld-document.bigtiff">bigTiff</a> : bool,
    <a href="#fld-document.pages">pages</a> : page vector
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxwidth">maxWidth</a> : int,
    <a href="#fld-limits.maxheight">maxHeight</a> : int,
    <a href="#fld-limits.maxpixels">maxPixels</a> : int,
    <a href="#fld-limits.maxpages">maxPages</a> : int,
    <a href="#fld-limits.maxmetadatabytes">maxMetadataBytes</a> : int
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.dpi">dpi</a> : {x : real, y : real} option,
    <a href="#fld-metadata.orientation">orientation</a> : int option,
    <a href="#fld-metadata.exif">exif</a> : Exif.t option,
    <a href="#fld-metadata.icc">icc</a> : Icc.profile option,
    <a href="#fld-metadata.extratags">extraTags</a> : raw_tag list
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.byteorder">byteOrder</a> : byte_order,
    <a href="#fld-encode_options.bigtiff">bigTiff</a> : bool,
    <a href="#fld-encode_options.compression">compression</a> : compression,
    <a href="#fld-encode_options.predictor">predictor</a> : predictor,
    <a href="#fld-encode_options.storage">storage</a> : storage,
    <a href="#fld-encode_options.jpegquality">jpegQuality</a> : int,
    <a href="#fld-encode_options.dpi">dpi</a> : {x : real, y : real} option,
    <a href="#fld-encode_options.orientation">orientation</a> : int option,
    <a href="#fld-encode_options.exif">exif</a> : Exif.t option,
    <a href="#fld-encode_options.icc">icc</a> : Icc.profile option,
    <a href="#fld-encode_options.extratags">extraTags</a> : raw_tag list
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-invalidifd">InvalidIfd</a>
    | <a href="#con-cyclicifd">CyclicIfd</a>
    | <a href="#con-missingrequiredtag">MissingRequiredTag</a>
    | <a href="#con-unsupportedcompression">UnsupportedCompression</a>
    | <a href="#con-unsupportedlegacyjpeg6">UnsupportedLegacyJpeg6</a>
    | <a href="#con-unsupportedphotometric">UnsupportedPhotometric</a>
    | <a href="#con-unsupportedbitdepth">UnsupportedBitDepth</a>
    | <a href="#con-decompressionfailed">DecompressionFailed</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-truncateddata">TruncatedData</a>
  exception <a href="#exn-tifferror">TiffError</a> of {<a href="#fld-tifferror.code">code</a> : error_code, <a href="#fld-tifferror.offset">offset</a> : int option, <a href="#fld-tifferror.message">message</a> : string}
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  val <a href="#val-inspectheaders">inspectHeaders</a> : Word8Vector.vector -&gt; page_info vector
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; Image.t
  val <a href="#val-decodewithlimits">decodeWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; Image.t
  val <a href="#val-decodedocument">decodeDocument</a> : Word8Vector.vector -&gt; document
  val <a href="#val-decodedocumentwithlimits">decodeDocumentWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-extractrawbilevelg4">extractRawBilevelG4</a> : Word8Vector.vector -&gt; {
    <a href="#fld-extractrawbilevelg4.width">width</a> : int, <a href="#fld-extractrawbilevelg4.height">height</a> : int, <a href="#fld-extractrawbilevelg4.blackis1">blackIs1</a> : bool, <a href="#fld-extractrawbilevelg4.data">data</a> : Word8Vector.vector
  } option
  val <a href="#val-encode">encode</a> : Image.t -&gt; Word8Vector.vector
  val <a href="#val-encodewith">encodeWith</a> : encode_options -&gt; Image.t -&gt; Word8Vector.vector
  val <a href="#val-encodedocument">encodeDocument</a> : (encode_options * Image.t) list -&gt; Word8Vector.vector
  val <a href="#val-inspectheadersfile">inspectHeadersFile</a> : string -&gt; page_info vector
  val <a href="#val-decodefile">decodeFile</a> : string -&gt; Image.t
  val <a href="#val-decodefilewithlimits">decodeFileWithLimits</a> : limits -&gt; string -&gt; Image.t
  val <a href="#val-decodedocumentfile">decodeDocumentFile</a> : string -&gt; document
  val <a href="#val-decodedocumentfilewithlimits">decodeDocumentFileWithLimits</a> : limits -&gt; string -&gt; document
  val <a href="#val-writefile">writeFile</a> : string -&gt; Image.t -&gt; unit
  val <a href="#val-writefilewith">writeFileWith</a> : encode_options -&gt; string -&gt; Image.t -&gt; unit
  val <a href="#val-writeatomic">writeAtomic</a> : string -&gt; Image.t -&gt; unit
  val <a href="#val-writeatomicwith">writeAtomicWith</a> : encode_options -&gt; string -&gt; Image.t -&gt; unit
  val <a href="#val-writedocumentfile">writeDocumentFile</a> : string -&gt; (encode_options * Image.t) list -&gt; unit
  val <a href="#val-writedocumentatomic">writeDocumentAtomic</a> : string -&gt; (encode_options * Image.t) list -&gt; unit
  val <a href="#val-updatemetadata">updateMetadata</a> : (metadata -&gt; metadata) -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-updatemetadatafile">updateMetadataFile</a> : (metadata -&gt; metadata) -&gt; string -&gt; unit
  val <a href="#val-updatemetadataatomic">updateMetadataAtomic</a> : (metadata -&gt; metadata) -&gt; string -&gt; unit
end
</pre>

## Types

### <a name="type-byte_order"></a>`byte_order`

```sml
datatype byte_order = datatype Binary.order
```

Byte order of a TIFF or BigTIFF binary container.

### <a name="type-compression"></a>`compression`

```sml
datatype compression =
    Uncompressed
  | Ccitt1D
  | CcittGroup3
  | CcittGroup4
  | Lzw
  | Jpeg
  | Deflate
  | PackBits
```

Supported TIFF compression schemes (Tag 259).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uncompressed"></a>`Uncompressed` |  | Tag 259 = 1: uncompressed packed scanlines or tiles. |
| <a name="con-ccitt1d"></a>`Ccitt1D` |  | Tag 259 = 2: CCITT Modified Huffman 1D (CCITTRLE). |
| <a name="con-ccittgroup3"></a>`CcittGroup3` |  | Tag 259 = 3: ITU-T T.4 Group 3 (1D or 2D via T4Options). |
| <a name="con-ccittgroup4"></a>`CcittGroup4` |  | Tag 259 = 4: ITU-T T.6 Group 4 MMR bilevel facsimile. |
| <a name="con-lzw"></a>`Lzw` |  | Tag 259 = 5: MSB-first 9..12-bit LZW with early change. |
| <a name="con-jpeg"></a>`Jpeg` |  | Tag 259 = 7: Adobe Tech Note \#2 JPEG (with optional JPEGTables). |
| <a name="con-deflate"></a>`Deflate` |  | Tag 259 = 8 or 32946: RFC 1950 ZLIB / RFC 1951 DEFLATE. |
| <a name="con-packbits"></a>`PackBits` |  | Tag 259 = 32773: TIFF PackBits byte run-length coding. |

### <a name="type-predictor"></a>`predictor`

```sml
datatype predictor =
    PredNone
  | PredHorizontal
  | PredFloatingPoint
```

Row differencing predictor applied before compression (Tag 317).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prednone"></a>`PredNone` |  | Tag 317 = 1: no prediction. |
| <a name="con-predhorizontal"></a>`PredHorizontal` |  | Tag 317 = 2: horizontal integer sample differencing. |
| <a name="con-predfloatingpoint"></a>`PredFloatingPoint` |  | Tag 317 = 3: Tech Note \#3 floating-point byte-plane delta. |

### <a name="type-storage"></a>`storage`

```sml
datatype storage =
    Strips of int
  | Tiles of {tileWidth : int, tileHeight : int}
```

Strip or tile storage geometry for encoded TIFF pages.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strips"></a>`Strips` | `int` | Contiguous horizontal strips of the given rows per strip. |
| <a name="con-tiles"></a>`Tiles` | `{tileWidth : int, tileHeight : int}` | Rectangular tiles of dimensions tileWidth by tileHeight. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tiles.tilewidth"></a>`tileWidth` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tiles.tileheight"></a>`tileHeight` | `int` |  |

### <a name="type-band_data"></a>`band_data`

```sml
datatype band_data =
    BandU8 of Word8Vector.vector
  | BandS8 of int vector
  | BandU16 of int vector
  | BandS16 of int vector
  | BandU32 of Word32.word vector
  | BandS32 of Int32.int vector
  | BandF32 of real vector
  | BandF64 of real vector
```

Typed single-band sample storage covering 1/2/4/8/16/32-bit integers and 32/64-bit floats.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bandu8"></a>`BandU8` | `Word8Vector.vector` | Unsigned 1/2/4/8-bit integer samples. |
| <a name="con-bands8"></a>`BandS8` | `int vector` | Signed 8-bit two's-complement integer samples. |
| <a name="con-bandu16"></a>`BandU16` | `int vector` | Unsigned 16-bit integer samples. |
| <a name="con-bands16"></a>`BandS16` | `int vector` | Signed 16-bit two's-complement integer samples. |
| <a name="con-bandu32"></a>`BandU32` | `Word32.word vector` | Unsigned 32-bit integer samples. |
| <a name="con-bands32"></a>`BandS32` | `Int32.int vector` | Signed 32-bit two's-complement integer samples. |
| <a name="con-bandf32"></a>`BandF32` | `real vector` | IEEE-754 32-bit floating-point samples. |
| <a name="con-bandf64"></a>`BandF64` | `real vector` | IEEE-754 64-bit floating-point samples. |

### <a name="type-raw_bands"></a>`raw_bands`

```sml
type raw_bands = {
  width : int,
  height : int,
  samplesPerPixel : int,
  planar : bool,
  bands : band_data vector
}
```

Arbitrary N-band raw raster sample container decoupled from 4-channel [`Image.pixel_layout`](../../image/sig/IMAGE.md#type-pixel_layout).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_bands.width"></a>`width` | `int` |  |
| <a name="fld-raw_bands.height"></a>`height` | `int` |  |
| <a name="fld-raw_bands.samplesperpixel"></a>`samplesPerPixel` | `int` |  |
| <a name="fld-raw_bands.planar"></a>`planar` | `bool` |  |
| <a name="fld-raw_bands.bands"></a>`bands` | `band_data vector` |  |

### <a name="type-raw_tag"></a>`raw_tag`

```sml
type raw_tag = {
  tag : int,
  fieldType : int,
  count : int,
  bytes : Word8Vector.vector
}
```

A preserved raw IFD tag storing its numeric tag id, TIFF field type, element count, and byte-order payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_tag.tag"></a>`tag` | `int` |  |
| <a name="fld-raw_tag.fieldtype"></a>`fieldType` | `int` |  |
| <a name="fld-raw_tag.count"></a>`count` | `int` |  |
| <a name="fld-raw_tag.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="type-page_info"></a>`page_info`

```sml
type page_info = {
  width : int,
  height : int,
  samplesPerPixel : int,
  bitsPerSample : int vector,
  sampleFormat : int,
  photometric : int,
  compression : compression,
  planar : bool,
  tiled : bool,
  orientation : int option
}
```

Non-decoding per-page IFD header summary returned by [`inspectHeaders`](#val-inspectheaders) and stored in [`page`](#type-page).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-page_info.width"></a>`width` | `int` |  |
| <a name="fld-page_info.height"></a>`height` | `int` |  |
| <a name="fld-page_info.samplesperpixel"></a>`samplesPerPixel` | `int` |  |
| <a name="fld-page_info.bitspersample"></a>`bitsPerSample` | `int vector` |  |
| <a name="fld-page_info.sampleformat"></a>`sampleFormat` | `int` |  |
| <a name="fld-page_info.photometric"></a>`photometric` | `int` |  |
| <a name="fld-page_info.compression"></a>`compression` | `compression` |  |
| <a name="fld-page_info.planar"></a>`planar` | `bool` |  |
| <a name="fld-page_info.tiled"></a>`tiled` | `bool` |  |
| <a name="fld-page_info.orientation"></a>`orientation` | `int option` |  |

### <a name="type-page"></a>`page`

```sml
type page = {
  image : Image.t,
  info : page_info,
  exif : Exif.t option,
  icc : Icc.profile option,
  dpi : {x : real, y : real} option,
  rawTags : raw_tag list
}
```

A single decoded TIFF page carrying its raster image, header summary, metadata, and preserved raw tags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-page.image"></a>`image` | `Image.t` |  |
| <a name="fld-page.info"></a>`info` | `page_info` |  |
| <a name="fld-page.exif"></a>`exif` | `Exif.t option` |  |
| <a name="fld-page.icc"></a>`icc` | `Icc.profile option` |  |
| <a name="fld-page.dpi"></a>`dpi` | `{x : real, y : real} option` |  |
| <a name="fld-page.rawtags"></a>`rawTags` | `raw_tag list` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  byteOrder : byte_order,
  bigTiff : bool,
  pages : page vector
}
```

Complete multi-page TIFF or BigTIFF document together with its container byte order and version flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.byteorder"></a>`byteOrder` | `byte_order` |  |
| <a name="fld-document.bigtiff"></a>`bigTiff` | `bool` |  |
| <a name="fld-document.pages"></a>`pages` | `page vector` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxWidth : int,
  maxHeight : int,
  maxPixels : int,
  maxPages : int,
  maxMetadataBytes : int
}
```

Pre-allocation resource bounds enforced during TIFF inspection and decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxwidth"></a>`maxWidth` | `int` |  |
| <a name="fld-limits.maxheight"></a>`maxHeight` | `int` |  |
| <a name="fld-limits.maxpixels"></a>`maxPixels` | `int` |  |
| <a name="fld-limits.maxpages"></a>`maxPages` | `int` |  |
| <a name="fld-limits.maxmetadatabytes"></a>`maxMetadataBytes` | `int` |  |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  dpi : {x : real, y : real} option,
  orientation : int option,
  exif : Exif.t option,
  icc : Icc.profile option,
  extraTags : raw_tag list
}
```

Page-level TIFF metadata updated losslessly by [`updateMetadata`](#val-updatemetadata).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.dpi"></a>`dpi` | `{x : real, y : real} option` |  |
| <a name="fld-metadata.orientation"></a>`orientation` | `int option` |  |
| <a name="fld-metadata.exif"></a>`exif` | `Exif.t option` |  |
| <a name="fld-metadata.icc"></a>`icc` | `Icc.profile option` |  |
| <a name="fld-metadata.extratags"></a>`extraTags` | `raw_tag list` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  byteOrder : byte_order,
  bigTiff : bool,
  compression : compression,
  predictor : predictor,
  storage : storage,
  jpegQuality : int,
  dpi : {x : real, y : real} option,
  orientation : int option,
  exif : Exif.t option,
  icc : Icc.profile option,
  extraTags : raw_tag list
}
```

Configurable container, compression, predictor, storage, and metadata options for encoding TIFF pages.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.byteorder"></a>`byteOrder` | `byte_order` |  |
| <a name="fld-encode_options.bigtiff"></a>`bigTiff` | `bool` |  |
| <a name="fld-encode_options.compression"></a>`compression` | `compression` |  |
| <a name="fld-encode_options.predictor"></a>`predictor` | `predictor` |  |
| <a name="fld-encode_options.storage"></a>`storage` | `storage` |  |
| <a name="fld-encode_options.jpegquality"></a>`jpegQuality` | `int` |  |
| <a name="fld-encode_options.dpi"></a>`dpi` | `{x : real, y : real} option` |  |
| <a name="fld-encode_options.orientation"></a>`orientation` | `int option` |  |
| <a name="fld-encode_options.exif"></a>`exif` | `Exif.t option` |  |
| <a name="fld-encode_options.icc"></a>`icc` | `Icc.profile option` |  |
| <a name="fld-encode_options.extratags"></a>`extraTags` | `raw_tag list` |  |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidHeader
  | InvalidIfd
  | CyclicIfd
  | MissingRequiredTag
  | UnsupportedCompression
  | UnsupportedLegacyJpeg6
  | UnsupportedPhotometric
  | UnsupportedBitDepth
  | DecompressionFailed
  | LimitExceeded
  | TruncatedData
```

Structured diagnostic categories carried by [`TiffError`](#exn-tifferror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Invalid byte-order mark, magic number, or BigTIFF header fields. |
| <a name="con-invalidifd"></a>`InvalidIfd` |  | Malformed IFD directory, invalid tag count/type/offset, or bad encode option. |
| <a name="con-cyclicifd"></a>`CyclicIfd` |  | An IFD chain or sub-IFD pointer loops back to a previously visited offset. |
| <a name="con-missingrequiredtag"></a>`MissingRequiredTag` |  | A required image geometry, strip/tile, or ColorMap tag is absent. |
| <a name="con-unsupportedcompression"></a>`UnsupportedCompression` |  | Tag 259 specifies an unrecognized or unsupported compression scheme. |
| <a name="con-unsupportedlegacyjpeg6"></a>`UnsupportedLegacyJpeg6` |  | Tag 259 = 6 specifies deprecated OJPEG (TIFF 6.0 old-style JPEG). |
| <a name="con-unsupportedphotometric"></a>`UnsupportedPhotometric` |  | Tag 262 specifies an unsupported PhotometricInterpretation or InkSet. |
| <a name="con-unsupportedbitdepth"></a>`UnsupportedBitDepth` |  | BitsPerSample or SampleFormat combination is not supported. |
| <a name="con-decompressionfailed"></a>`DecompressionFailed` |  | A strip or tile failed CCITT, LZW, PackBits, Deflate, Predictor, or JPEG decoding. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Dimensions, pixel count, page count, metadata size, or output bytes exceeded limits. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input buffer ends before header, IFD, tag payload, or strip/tile data completes. |

### <a name="exn-tifferror"></a>`TiffError`

```sml
exception TiffError of {code : error_code, offset : int option, message : string}
```

Raised on malformed TIFF/BigTIFF containers, unsupported codecs, limit violations, or invalid encode options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tifferror.code"></a>`code` | `error_code` |  |
| <a name="fld-tifferror.offset"></a>`offset` | `int option` |  |
| <a name="fld-tifferror.message"></a>`message` | `string` |  |

## Default configuration values

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default pre-allocation decode limits (65535x65535, 64 MP, 1024 pages, 16 MiB metadata).

**Example** `#maxPages defaultLimits = 1024 andalso #maxPixels defaultLimits = 67108864`

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encoding options (LittleEndian Classic TIFF, Deflate, PredNone, Strips 64, JPEG quality 85).

**Example** `#byteOrder defaultEncodeOptions = LittleEndian andalso not (#bigTiff defaultEncodeOptions) andalso #compression defaultEncodeOptions = Deflate`

## Inspection and decoding

### <a name="val-inspectheaders"></a>`inspectHeaders`

```sml
val inspectHeaders : Word8Vector.vector -> page_info vector
```

`inspectHeaders bytes` parses every IFD header in `bytes` without allocating pixel buffers or decompressing strips.

Walks the Classic TIFF or BigTIFF IFD chain with cycle detection and [`defaultLimits`](#val-defaultlimits) checks, returning one [`page_info`](#type-page_info) per page.

**Raises** [`TiffError`](#exn-tifferror) if the header or any IFD is malformed, cyclic, truncated, uses legacy JPEG 6, or exceeds [`defaultLimits`](#val-defaultlimits).

**Example** `let val img = Image.fromBytes {width = 3, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, fn i => Word8.fromInt (i * 10))} val hs = inspectHeaders (encode img) in Vector.length hs = 1 andalso #width (Vector.sub (hs, 0)) = 3 andalso #height (Vector.sub (hs, 0)) = 2 end`

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> Image.t
```

`decode bytes` decodes the first page of a TIFF or BigTIFF image using [`defaultLimits`](#val-defaultlimits).

**Raises** [`TiffError`](#exn-tifferror) if the container is invalid, cyclic, truncated, exceeds [`defaultLimits`](#val-defaultlimits), or fails decompression.

**Example** `let val px = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40] val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = px} in Image.toCompactBytes (decode (encode img)) = px end`

### <a name="val-decodewithlimits"></a>`decodeWithLimits`

```sml
val decodeWithLimits : limits -> Word8Vector.vector -> Image.t
```

`decodeWithLimits lim bytes` decodes the first page of `bytes` under explicit resource limits `lim`.

Enforces `maxWidth`, `maxHeight`, `maxPixels`, `maxPages`, and `maxMetadataBytes` before allocating pixel buffers or decompressing strips and tiles.

**Raises** [`TiffError`](#exn-tifferror) on malformed input, unsupported formats, decompression errors, or any violation of `lim`.

### <a name="val-decodedocument"></a>`decodeDocument`

```sml
val decodeDocument : Word8Vector.vector -> document
```

`decodeDocument bytes` decodes every page, header summary, ICC profile, Exif block, DPI, and raw tags using [`defaultLimits`](#val-defaultlimits).

**Raises** [`TiffError`](#exn-tifferror) if the container is invalid, cyclic, truncated, exceeds [`defaultLimits`](#val-defaultlimits), or fails decompression.

**Example** `let val a = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2]} val b = Image.fromBytes {width = 1, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w3, 0w4]} val doc = decodeDocument (encodeDocument [(defaultEncodeOptions, a), (defaultEncodeOptions, b)]) in Vector.length (#pages doc) = 2 end`

### <a name="val-decodedocumentwithlimits"></a>`decodeDocumentWithLimits`

```sml
val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document
```

`decodeDocumentWithLimits lim bytes` decodes all pages and metadata of `bytes` under explicit resource limits `lim`.

**Raises** [`TiffError`](#exn-tifferror) on malformed input, unsupported formats, decompression errors, or any violation of `lim`.

### <a name="val-extractrawbilevelg4"></a>`extractRawBilevelG4`

```sml
val extractRawBilevelG4 : Word8Vector.vector -> {
  width : int, height : int, blackIs1 : bool, data : Word8Vector.vector
} option
```

`extractRawBilevelG4 bytes` checks IFD0 in O(1) and returns the raw single-strip CCITT Group 4 bitstream when eligible.

Returns `SOME {width, height, blackIs1, data}` when IFD0 is a non-tiled single-strip 1-bit CCITT Group 4 image with `FillOrder = 1` and `Predictor = 1`, enabling zero-recompression PDF `/CCITTFaxDecode` embedding; returns `NONE` otherwise.

**Example** `let val img = Image.fromBytes {width = 8, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255,0w255,0w0,0w0,0w255,0w0,0w255,0w0, 0w0,0w0,0w255,0w255,0w0,0w255,0w0,0w255]} val opts = {byteOrder = LittleEndian, bigTiff = false, compression = CcittGroup4, predictor = PredNone, storage = Strips 2, jpegQuality = 85, dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []} in case extractRawBilevelG4 (encodeWith opts img) of SOME r => #width r = 8 andalso #height r = 2 andalso not (#blackIs1 r) | NONE => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractrawbilevelg4.width"></a>`width` | `int` |  |
| <a name="fld-extractrawbilevelg4.height"></a>`height` | `int` |  |
| <a name="fld-extractrawbilevelg4.blackis1"></a>`blackIs1` | `bool` |  |
| <a name="fld-extractrawbilevelg4.data"></a>`data` | `Word8Vector.vector` |  |

## Encoding

### <a name="val-encode"></a>`encode`

```sml
val encode : Image.t -> Word8Vector.vector
```

`encode img` encodes `img` as a single-page Classic TIFF using [`defaultEncodeOptions`](#val-defaultencodeoptions).

**Raises** [`TiffError`](#exn-tifferror) if encoding options or image parameters cannot be serialized.

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : encode_options -> Image.t -> Word8Vector.vector
```

`encodeWith opts img` encodes `img` as a single-page Classic TIFF or BigTIFF according to `opts`.

Supports all [`compression`](#type-compression), [`predictor`](#type-predictor), [`storage`](#type-storage), `byteOrder`, `bigTiff`, `dpi`, `orientation`, `exif`, `icc`, and `extraTags` settings, and auto-embeds ICC profiles for `IccProfile`, `DisplayP3`, and `AdobeRgb1998` color spaces.

**Raises** [`TiffError`](#exn-tifferror) on invalid options (such as incompatible predictor, invalid JPEG quality, invalid orientation/DPI, or Classic TIFF 4 GiB overflow).

### <a name="val-encodedocument"></a>`encodeDocument`

```sml
val encodeDocument : (encode_options * Image.t) list -> Word8Vector.vector
```

`encodeDocument pages` encodes a non-empty list of `(encode_options, Image.t)` pairs into one multi-page TIFF or BigTIFF file.

Uses the first page's `byteOrder` and emits BigTIFF if any page specifies `bigTiff = true`, while applying each page's own compression, predictor, storage, and metadata options independently.

**Raises** [`TiffError`](#exn-tifferror) if `pages` is empty or any page's options are invalid.

## File I/O and lossless metadata editing

### <a name="val-inspectheadersfile"></a>`inspectHeadersFile`

```sml
val inspectHeadersFile : string -> page_info vector
```

`inspectHeadersFile path` reads every IFD header in `path` via [`ByteSource.fromFile`](../../io/sig/BYTE_SOURCE.md#val-fromfile) in O(IFDs) without reading strip or tile pixel payloads.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : string -> Image.t
```

`decodeFile path` reads `path` and decodes its first page using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodefilewithlimits"></a>`decodeFileWithLimits`

```sml
val decodeFileWithLimits : limits -> string -> Image.t
```

`decodeFileWithLimits lim path` reads `path` and decodes its first page under explicit `lim`.

### <a name="val-decodedocumentfile"></a>`decodeDocumentFile`

```sml
val decodeDocumentFile : string -> document
```

`decodeDocumentFile path` reads `path` and decodes every page and metadata using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodedocumentfilewithlimits"></a>`decodeDocumentFileWithLimits`

```sml
val decodeDocumentFileWithLimits : limits -> string -> document
```

`decodeDocumentFileWithLimits lim path` reads `path` and decodes every page and metadata under explicit `lim`.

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

### <a name="val-writedocumentfile"></a>`writeDocumentFile`

```sml
val writeDocumentFile : string -> (encode_options * Image.t) list -> unit
```

`writeDocumentFile path pages` encodes a multi-page document and writes it to `path`.

### <a name="val-writedocumentatomic"></a>`writeDocumentAtomic`

```sml
val writeDocumentAtomic : string -> (encode_options * Image.t) list -> unit
```

`writeDocumentAtomic path pages` encodes a multi-page document and writes it atomically to `path`.

### <a name="val-updatemetadata"></a>`updateMetadata`

```sml
val updateMetadata : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector
```

`updateMetadata f bytes` updates IFD0 metadata in `bytes` without
recompressing strip or tile pixel data.

Updates `dpi`, `orientation`, `exif`, `icc`, and `extraTags` across any
page.

**Raises** [`TiffError`](#exn-tifferror) if `bytes` has invalid IFDs/offsets or if updated metadata values (such as DPI or orientation) are invalid.

**Example** `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} val b0 = encode img val b1 = updateMetadata (fn m => {dpi = SOME {x = 300.0, y = 300.0}, orientation = SOME 6, exif = #exif m, icc = #icc m, extraTags = #extraTags m}) b0 val doc = decodeDocument b1 in #orientation (#info (Vector.sub (#pages doc, 0))) = SOME 6 andalso Option.isSome (#dpi (Vector.sub (#pages doc, 0))) end`

### <a name="val-updatemetadatafile"></a>`updateMetadataFile`

```sml
val updateMetadataFile : (metadata -> metadata) -> string -> unit
```

`updateMetadataFile f path` updates IFD0 metadata in `path` without recompressing pixel data and writes back to `path`.

### <a name="val-updatemetadataatomic"></a>`updateMetadataAtomic`

```sml
val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
```

`updateMetadataAtomic f path` updates IFD0 metadata in `path` without recompressing pixel data and replaces `path` atomically.

---

<sub>Generated by runedoc from lib/tiff/tiff\_sig.sml; do not edit.</sub>
