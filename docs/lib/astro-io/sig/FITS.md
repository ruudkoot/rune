# signature FITS

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **FITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/astro/io/fits\_sig.sml](../../../../lib/astro/io/fits_sig.sml) |

## Synopsis

```sml
signature FITS
structure Fits :> FITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Fits`](../str/Fits.md) | Pure-SML FITS 4.0 container reader, validator, writer, tile-compression engine (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`), `.fits.gz` wrapper, `CHECKSUM`/`DATASUM` verifier, and lossless surgical HDU editor. | [lib/astro/io/fits.sml](../../../../lib/astro/io/fits.sml) |

Pure-SML FITS 4.0 container reader, validator, writer, tile-compression
engine (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`), `.fits.gz`
wrapper, [`CHECKSUM`](../../checksum/sig/CHECKSUM.md)/`DATASUM` verifier, and lossless surgical HDU editor.

## Contents

[Header Cards &amp; Values](#header-cards--values) &middot;
[Tile Compression Configuration](#tile-compression-configuration) &middot;
[HDUs &amp; FITS Document](#hdus--fits-document) &middot;
[Header Operations](#header-operations) &middot;
[HDU Builders &amp; Queries](#hdu-builders--queries) &middot;
[Inspection, Reading, Writing &amp; Surgical Editing](#inspection-reading-writing--surgical-editing) &middot;
[FITS Checksum Utilities &amp; Pretty Printing](#fits-checksum-utilities--pretty-printing)

## Interface

<pre>
signature FITS =
sig
  datatype <a href="#type-card_value">card_value</a> =
      <a href="#con-vallogical">ValLogical</a> of bool
    | <a href="#con-valint">ValInt</a> of IntInf.int
    | <a href="#con-valreal">ValReal</a> of real
    | <a href="#con-valcomplex">ValComplex</a> of Complex.t
    | <a href="#con-valstring">ValString</a> of string
    | <a href="#con-valempty">ValEmpty</a>
  datatype <a href="#type-card">card</a> =
      <a href="#con-keycard">KeyCard</a> of {
        <a href="#fld-keycard.keyword">keyword</a> : string,
        <a href="#fld-keycard.value">value</a> : card_value,
        <a href="#fld-keycard.comment">comment</a> : string option
      }
    | <a href="#con-commentcard">CommentCard</a> of string
    | <a href="#con-historycard">HistoryCard</a> of string
    | <a href="#con-blankcard">BlankCard</a> of string
  type <a href="#type-header">header</a>
  datatype <a href="#type-tile_compression">tile_compression</a> =
      <a href="#con-tilenocompress">TileNoCompress</a>
    | <a href="#con-tilegzip1">TileGzip1</a>
    | <a href="#con-tilegzip2">TileGzip2</a>
    | <a href="#con-tilerice1">TileRice1</a> of {<a href="#fld-tilerice1.blocksize">blockSize</a> : int, <a href="#fld-tilerice1.bytepix">bytePix</a> : int}
    | <a href="#con-tileplio1">TilePlio1</a>
    | <a href="#con-tilehcompress1">TileHcompress1</a> of {<a href="#fld-tilehcompress1.scale">scale</a> : real, <a href="#fld-tilehcompress1.smooth">smooth</a> : bool}
  datatype <a href="#type-tile_quantize">tile_quantize</a> =
      <a href="#con-quantnone">QuantNone</a>
    | <a href="#con-quantsubtractivedither1">QuantSubtractiveDither1</a> of {<a href="#fld-quantsubtractivedither1.qlevel">qLevel</a> : real, <a href="#fld-quantsubtractivedither1.seed">seed</a> : int}
    | <a href="#con-quantsubtractivedither2">QuantSubtractiveDither2</a> of {<a href="#fld-quantsubtractivedither2.qlevel">qLevel</a> : real, <a href="#fld-quantsubtractivedither2.seed">seed</a> : int}
  type <a href="#type-tile_config">tile_config</a> = {
    <a href="#fld-tile_config.compression">compression</a> : tile_compression,
    <a href="#fld-tile_config.tileshape">tileShape</a> : int list option,
    <a href="#fld-tile_config.quantize">quantize</a> : tile_quantize
  }
  datatype <a href="#type-hdu_kind">hdu_kind</a> =
      <a href="#con-primary">Primary</a>
    | <a href="#con-imageext">ImageExt</a>
    | <a href="#con-asciitableext">AsciiTableExt</a>
    | <a href="#con-bintableext">BinTableExt</a>
    | <a href="#con-compressedimageext">CompressedImageExt</a>
    | <a href="#con-compressedtableext">CompressedTableExt</a>
    | <a href="#con-unknownext">UnknownExt</a> of string
  type <a href="#type-hdu_summary">hdu_summary</a> = {
    <a href="#fld-hdu_summary.index">index</a> : int,
    <a href="#fld-hdu_summary.kind">kind</a> : hdu_kind,
    <a href="#fld-hdu_summary.extname">extname</a> : string option,
    <a href="#fld-hdu_summary.extver">extver</a> : int option,
    <a href="#fld-hdu_summary.header">header</a> : header,
    <a href="#fld-hdu_summary.headeroffset">headerOffset</a> : IntInf.int,
    <a href="#fld-hdu_summary.headerbytes">headerBytes</a> : IntInf.int,
    <a href="#fld-hdu_summary.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-hdu_summary.databytes">dataBytes</a> : IntInf.int,
    <a href="#fld-hdu_summary.paddeddatabytes">paddedDataBytes</a> : IntInf.int
  }
  datatype <a href="#type-hdu_data">hdu_data</a> =
      <a href="#con-nodata">NoData</a>
    | <a href="#con-imagedata">ImageData</a> of FitsArray.t
    | <a href="#con-tabledata">TableData</a> of FitsTable.t
    | <a href="#con-rawdata">RawData</a> of Word8Vector.vector
  type <a href="#type-hdu">hdu</a> = {
    <a href="#fld-hdu.kind">kind</a> : hdu_kind,
    <a href="#fld-hdu.header">header</a> : header,
    <a href="#fld-hdu.data">data</a> : hdu_data
  }
  type <a href="#type-document">document</a> = hdu vector
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : AstroError.limits,
    <a href="#fld-read_options.strict">strict</a> : bool,
    <a href="#fld-read_options.verifychecksums">verifyChecksums</a> : bool,
    <a href="#fld-read_options.autogunzip">autoGunzip</a> : bool,
    <a href="#fld-read_options.decompresstiles">decompressTiles</a> : bool
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.writechecksums">writeChecksums</a> : bool,
    <a href="#fld-write_options.gzipoutput">gzipOutput</a> : bool
  }
  val <a href="#val-emptyheader">emptyHeader</a> : header
  val <a href="#val-headerfromcards">headerFromCards</a> : card list -&gt; header
  val <a href="#val-headercards">headerCards</a> : header -&gt; card list
  val <a href="#val-getcard">getCard</a> : header * string -&gt; (card_value * string option) option
  val <a href="#val-getstring">getString</a> : header * string -&gt; string option
  val <a href="#val-getint">getInt</a> : header * string -&gt; int option
  val <a href="#val-getint64">getInt64</a> : header * string -&gt; Int64.int option
  val <a href="#val-getreal">getReal</a> : header * string -&gt; real option
  val <a href="#val-getbool">getBool</a> : header * string -&gt; bool option
  val <a href="#val-setcard">setCard</a> : header * string * card_value * string option -&gt; header
  val <a href="#val-addcomment">addComment</a> : header * string -&gt; header
  val <a href="#val-addhistory">addHistory</a> : header * string -&gt; header
  val <a href="#val-removecard">removeCard</a> : header * string -&gt; header
  val <a href="#val-primaryhdu">primaryHdu</a> : header * FitsArray.t option -&gt; hdu
  val <a href="#val-imagehdu">imageHdu</a> : string option * header * FitsArray.t -&gt; hdu
  val <a href="#val-compressedimagehdu">compressedImageHdu</a> : string option * header * tile_config * FitsArray.t -&gt; hdu
  val <a href="#val-asciitablehdu">asciiTableHdu</a> : string option * header * FitsTable.t -&gt; hdu
  val <a href="#val-bintablehdu">binTableHdu</a> : string option * header * FitsTable.t -&gt; hdu
  val <a href="#val-findhdu">findHdu</a> : document * string -&gt; (int * hdu) option
  val <a href="#val-findhduversion">findHduVersion</a> : document * string * int -&gt; (int * hdu) option
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-inspectsource">inspectSource</a> : read_options -&gt; ByteSource.source -&gt; hdu_summary vector
  val <a href="#val-readhdufromsource">readHduFromSource</a> : read_options -&gt; ByteSource.source * hdu_summary -&gt; hdu
  val <a href="#val-readsource">readSource</a> : read_options -&gt; ByteSource.source -&gt; document
  val <a href="#val-readbytes">readBytes</a> : read_options -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-readfile">readFile</a> : read_options -&gt; string -&gt; document
  val <a href="#val-writesink">writeSink</a> : write_options -&gt; document * ByteSink.sink -&gt; unit
  val <a href="#val-writebytes">writeBytes</a> : write_options -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string * document -&gt; unit
  val <a href="#val-updateheaders">updateHeaders</a> : {
    <a href="#fld-updateheaders.opts">opts</a> : read_options,
    <a href="#fld-updateheaders.src">src</a> : ByteSource.source,
    <a href="#fld-updateheaders.dst">dst</a> : ByteSink.sink,
    <a href="#fld-updateheaders.transforms">transforms</a> : (int * (header -&gt; header)) list
  } -&gt; unit
  val <a href="#val-datasum">datasum</a> : Word8Vector.vector -&gt; Word32.word
  val <a href="#val-encodechecksum">encodeChecksum</a> : Word32.word -&gt; string
  val <a href="#val-headertopretty">headerToPretty</a> : header -&gt; unit Pretty.doc
end
</pre>

## Header Cards &amp; Values

### <a name="type-card_value"></a>`card_value`

```sml
datatype card_value =
    ValLogical of bool
  | ValInt of IntInf.int
  | ValReal of real
  | ValComplex of Complex.t
  | ValString of string
  | ValEmpty
```

Typed FITS 4.0 header keyword value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vallogical"></a>`ValLogical` | `bool` |  |
| <a name="con-valint"></a>`ValInt` | `IntInf.int` | Exact 64-bit or big integer keyword value. |
| <a name="con-valreal"></a>`ValReal` | `real` |  |
| <a name="con-valcomplex"></a>`ValComplex` | `Complex.t` |  |
| <a name="con-valstring"></a>`ValString` | `string` | Supports multi-card `CONTINUE` long strings. |
| <a name="con-valempty"></a>`ValEmpty` |  | Keyword present with no value indicator or blank value. |

### <a name="type-card"></a>`card`

```sml
datatype card =
    KeyCard of {
      keyword : string,
      value : card_value,
      comment : string option
    }
  | CommentCard of string
  | HistoryCard of string
  | BlankCard of string
```

Single logical FITS header record (preserving raw 80-byte cards for lossless surgical re-emission).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keycard"></a>`KeyCard` | `{ keyword : string, value : card_value, comment : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-keycard.keyword"></a>`keyword` | `string` | Standard 1..8-char uppercase keyword or ESO `HIERARCH ...` key. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-keycard.value"></a>`value` | `card_value` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-keycard.comment"></a>`comment` | `string option` |  |
| <a name="con-commentcard"></a>`CommentCard` | `string` | `COMMENT` commentary card. |
| <a name="con-historycard"></a>`HistoryCard` | `string` | `HISTORY` provenance card. |
| <a name="con-blankcard"></a>`BlankCard` | `string` | Blank-keyword commentary card. |

### <a name="type-header"></a>`header`

```sml
type header
```

Ordered immutable FITS header preserving card order, comments, and `CONTINUE` continuations.

## Tile Compression Configuration

### <a name="type-tile_compression"></a>`tile_compression`

```sml
datatype tile_compression =
    TileNoCompress
  | TileGzip1
  | TileGzip2
  | TileRice1 of {blockSize : int, bytePix : int}
  | TilePlio1
  | TileHcompress1 of {scale : real, smooth : bool}
```

All standard FITS 4.0 Tile-Compressed Image / Table compression algorithms (`ZCMPTYPE`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tilenocompress"></a>`TileNoCompress` |  | `NOCOMPRESS` |
| <a name="con-tilegzip1"></a>`TileGzip1` |  | `GZIP_1` (standard RFC 1952 gzip per tile via `lib/compress`). |
| <a name="con-tilegzip2"></a>`TileGzip2` |  | `GZIP_2` (byte-plane shuffled gzip per tile for float/int arrays). |
| <a name="con-tilerice1"></a>`TileRice1` | `{blockSize : int, bytePix : int}` | `RICE_1` Golomb-Rice coding (`blockSize = 16\|32`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tilerice1.blocksize"></a>`blockSize` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tilerice1.bytepix"></a>`bytePix` | `int` |  |
| <a name="con-tileplio1"></a>`TilePlio1` |  | `PLIO_1` IRAF pixel-list run-length coding. |
| <a name="con-tilehcompress1"></a>`TileHcompress1` | `{scale : real, smooth : bool}` | `HCOMPRESS_1` 2D Haar wavelet + quadtree bitplane coding. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tilehcompress1.scale"></a>`scale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tilehcompress1.smooth"></a>`smooth` | `bool` |  |

### <a name="type-tile_quantize"></a>`tile_quantize`

```sml
datatype tile_quantize =
    QuantNone
  | QuantSubtractiveDither1 of {qLevel : real, seed : int}
  | QuantSubtractiveDither2 of {qLevel : real, seed : int}
```

Quantization dither method (`ZQUANTIZ`) for floating-point tile compression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-quantnone"></a>`QuantNone` |  |  |
| <a name="con-quantsubtractivedither1"></a>`QuantSubtractiveDither1` | `{qLevel : real, seed : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quantsubtractivedither1.qlevel"></a>`qLevel` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quantsubtractivedither1.seed"></a>`seed` | `int` |  |
| <a name="con-quantsubtractivedither2"></a>`QuantSubtractiveDither2` | `{qLevel : real, seed : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quantsubtractivedither2.qlevel"></a>`qLevel` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quantsubtractivedither2.seed"></a>`seed` | `int` |  |

### <a name="type-tile_config"></a>`tile_config`

```sml
type tile_config = {
  compression : tile_compression,
  tileShape : int list option,
  quantize : tile_quantize
}
```

Full tile compression specification for writing `CompressedImageHdu`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tile_config.compression"></a>`compression` | `tile_compression` |  |
| <a name="fld-tile_config.tileshape"></a>`tileShape` | `int list option` | `ZTILEn`; defaults to row-by-row `[NAXIS1, 1, ...]`. |
| <a name="fld-tile_config.quantize"></a>`quantize` | `tile_quantize` |  |

## HDUs &amp; FITS Document

### <a name="type-hdu_kind"></a>`hdu_kind`

```sml
datatype hdu_kind =
    Primary
  | ImageExt
  | AsciiTableExt
  | BinTableExt
  | CompressedImageExt
  | CompressedTableExt
  | UnknownExt of string
```

Kind of FITS Header-Data Unit.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-primary"></a>`Primary` |  |  |
| <a name="con-imageext"></a>`ImageExt` |  |  |
| <a name="con-asciitableext"></a>`AsciiTableExt` |  |  |
| <a name="con-bintableext"></a>`BinTableExt` |  |  |
| <a name="con-compressedimageext"></a>`CompressedImageExt` |  |  |
| <a name="con-compressedtableext"></a>`CompressedTableExt` |  |  |
| <a name="con-unknownext"></a>`UnknownExt` | `string` |  |

### <a name="type-hdu_summary"></a>`hdu_summary`

```sml
type hdu_summary = {
  index : int,
  kind : hdu_kind,
  extname : string option,
  extver : int option,
  header : header,
  headerOffset : IntInf.int,
  headerBytes : IntInf.int,
  dataOffset : IntInf.int,
  dataBytes : IntInf.int,
  paddedDataBytes : IntInf.int
}
```

Light-weight HDU directory entry produced by O(1) [`inspectSource`](#val-inspectsource) without decoding payloads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hdu_summary.index"></a>`index` | `int` |  |
| <a name="fld-hdu_summary.kind"></a>`kind` | `hdu_kind` |  |
| <a name="fld-hdu_summary.extname"></a>`extname` | `string option` |  |
| <a name="fld-hdu_summary.extver"></a>`extver` | `int option` |  |
| <a name="fld-hdu_summary.header"></a>`header` | `header` |  |
| <a name="fld-hdu_summary.headeroffset"></a>`headerOffset` | `IntInf.int` |  |
| <a name="fld-hdu_summary.headerbytes"></a>`headerBytes` | `IntInf.int` |  |
| <a name="fld-hdu_summary.dataoffset"></a>`dataOffset` | `IntInf.int` |  |
| <a name="fld-hdu_summary.databytes"></a>`dataBytes` | `IntInf.int` |  |
| <a name="fld-hdu_summary.paddeddatabytes"></a>`paddedDataBytes` | `IntInf.int` |  |

### <a name="type-hdu_data"></a>`hdu_data`

```sml
datatype hdu_data =
    NoData
  | ImageData of FitsArray.t
  | TableData of FitsTable.t
  | RawData of Word8Vector.vector
```

Materialized FITS HDU payload.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nodata"></a>`NoData` |  |  |
| <a name="con-imagedata"></a>`ImageData` | `FitsArray.t` |  |
| <a name="con-tabledata"></a>`TableData` | `FitsTable.t` |  |
| <a name="con-rawdata"></a>`RawData` | `Word8Vector.vector` |  |

### <a name="type-hdu"></a>`hdu`

```sml
type hdu = {
  kind : hdu_kind,
  header : header,
  data : hdu_data
}
```

Complete FITS HDU combining header metadata and payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hdu.kind"></a>`kind` | `hdu_kind` |  |
| <a name="fld-hdu.header"></a>`header` | `header` |  |
| <a name="fld-hdu.data"></a>`data` | `hdu_data` |  |

### <a name="type-document"></a>`document`

```sml
type document = hdu vector
```

Complete multi-HDU FITS document ([`Primary`](#con-primary) at index 0 followed by 0 or more extensions).

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : AstroError.limits,
  strict : bool,
  verifyChecksums : bool,
  autoGunzip : bool,
  decompressTiles : bool
}
```

Decoding/validation options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `AstroError.limits` |  |
| <a name="fld-read_options.strict"></a>`strict` | `bool` | Reject non-standard cards, unpadded blocks, or invalid `TFORM`. |
| <a name="fld-read_options.verifychecksums"></a>`verifyChecksums` | `bool` | Verify `DATASUM` and `CHECKSUM` whenever present. |
| <a name="fld-read_options.autogunzip"></a>`autoGunzip` | `bool` | Transparently gunzip `.fits.gz` streams via `lib/compress`. |
| <a name="fld-read_options.decompresstiles"></a>`decompressTiles` | `bool` | Automatically decode `ZIMAGE` tile-compressed HDUs into [`ImageData`](#con-imagedata). |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  writeChecksums : bool,
  gzipOutput : bool
}
```

Writing options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.writechecksums"></a>`writeChecksums` | `bool` | Compute and emit `DATASUM` and `CHECKSUM` on every HDU. |
| <a name="fld-write_options.gzipoutput"></a>`gzipOutput` | `bool` | Wrap emitted FITS stream in RFC 1952 gzip via `lib/compress`. |

## Header Operations

### <a name="val-emptyheader"></a>`emptyHeader`

```sml
val emptyHeader : header
```

Empty FITS header.

### <a name="val-headerfromcards"></a>`headerFromCards`

```sml
val headerFromCards : card list -> header
```

`headerFromCards cards` constructs an immutable FITS header from `cards`.

### <a name="val-headercards"></a>`headerCards`

```sml
val headerCards : header -> card list
```

`headerCards hdr` returns all logical cards of `hdr` in order.

### <a name="val-getcard"></a>`getCard`

```sml
val getCard : header * string -> (card_value * string option) option
```

`getCard (hdr, key)` finds the first [`KeyCard`](#con-keycard) matching uppercase/HIERARCH `key`.

### <a name="val-getstring"></a>`getString`

```sml
val getString : header * string -> string option
```

`getString (hdr, key)` extracts a trimmed string value for `key`.

### <a name="val-getint"></a>`getInt`

```sml
val getInt : header * string -> int option
```

`getInt (hdr, key)` extracts an `int` value for `key`.

### <a name="val-getint64"></a>`getInt64`

```sml
val getInt64 : header * string -> Int64.int option
```

`getInt64 (hdr, key)` extracts an [`Int64.int`](../../basis/sig/INTEGER.md#type-int) value for `key`.

### <a name="val-getreal"></a>`getReal`

```sml
val getReal : header * string -> real option
```

`getReal (hdr, key)` extracts a [`real`](../../basis/sig/REAL.md#val-fromint) (coercing integer values) for `key`.

### <a name="val-getbool"></a>`getBool`

```sml
val getBool : header * string -> bool option
```

`getBool (hdr, key)` extracts a logical [`bool`](../../basis/sig/BOOL.md#type-bool) value for `key`.

### <a name="val-setcard"></a>`setCard`

```sml
val setCard : header * string * card_value * string option -> header
```

`setCard (hdr, key, value, comment)` updates `key` in place if present, or appends it.

### <a name="val-addcomment"></a>`addComment`

```sml
val addComment : header * string -> header
```

`addComment (hdr, text)` appends a `COMMENT` card.

### <a name="val-addhistory"></a>`addHistory`

```sml
val addHistory : header * string -> header
```

`addHistory (hdr, text)` appends a `HISTORY` card.

### <a name="val-removecard"></a>`removeCard`

```sml
val removeCard : header * string -> header
```

`removeCard (hdr, key)` deletes all cards matching `key`.

## HDU Builders &amp; Queries

### <a name="val-primaryhdu"></a>`primaryHdu`

```sml
val primaryHdu : header * FitsArray.t option -> hdu
```

`primaryHdu (hdr, arrOpt)` constructs a Primary HDU with optional image array `arrOpt`.

### <a name="val-imagehdu"></a>`imageHdu`

```sml
val imageHdu : string option * header * FitsArray.t -> hdu
```

`imageHdu (extname, hdr, arr)` constructs an `IMAGE` extension HDU.

### <a name="val-compressedimagehdu"></a>`compressedImageHdu`

```sml
val compressedImageHdu : string option * header * tile_config * FitsArray.t -> hdu
```

`compressedImageHdu (extname, hdr, cfg, arr)` constructs a tile-compressed `ZIMAGE` extension HDU.

### <a name="val-asciitablehdu"></a>`asciiTableHdu`

```sml
val asciiTableHdu : string option * header * FitsTable.t -> hdu
```

`asciiTableHdu (extname, hdr, tbl)` constructs an ASCII `TABLE` extension HDU.

### <a name="val-bintablehdu"></a>`binTableHdu`

```sml
val binTableHdu : string option * header * FitsTable.t -> hdu
```

`binTableHdu (extname, hdr, tbl)` constructs a binary `BINTABLE` extension HDU.

### <a name="val-findhdu"></a>`findHdu`

```sml
val findHdu : document * string -> (int * hdu) option
```

`findHdu (doc, extname)` returns the first HDU whose `EXTNAME` matches `extname` (case-insensitive).

### <a name="val-findhduversion"></a>`findHduVersion`

```sml
val findHduVersion : document * string * int -> (int * hdu) option
```

`findHduVersion (doc, extname, extver)` finds an HDU by `(EXTNAME, EXTVER)`.

## Inspection, Reading, Writing &amp; Surgical Editing

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default lenient/observatory read options (`defaultLimits`, `autoGunzip = true`, `decompressTiles = true`).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options (`writeChecksums = false`, `gzipOutput = false`).

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : read_options -> ByteSource.source -> hdu_summary vector
```

`inspectSource opts src` scans all HDU headers and byte offsets of `src` in O(1) payload memory.

### <a name="val-readhdufromsource"></a>`readHduFromSource`

```sml
val readHduFromSource : read_options -> ByteSource.source * hdu_summary -> hdu
```

`readHduFromSource opts (src, summary)` materializes a single HDU identified by `summary`.

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : read_options -> ByteSource.source -> document
```

`readSource opts src` parses a full FITS (or `.fits.gz`) document from `src`.

### <a name="val-readbytes"></a>`readBytes`

```sml
val readBytes : read_options -> Word8Vector.vector -> document
```

`readBytes opts bytes` parses a full FITS document from an in-memory byte vector.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : read_options -> string -> document
```

`readFile opts path` reads a FITS file from disk using [`ByteSource.fromFile`](../../io/sig/BYTE_SOURCE.md#val-fromfile).

### <a name="val-writesink"></a>`writeSink`

```sml
val writeSink : write_options -> document * ByteSink.sink -> unit
```

`writeSink opts (doc, sink)` encodes `doc` to 2,880-byte-aligned FITS blocks on `sink`.

### <a name="val-writebytes"></a>`writeBytes`

```sml
val writeBytes : write_options -> document -> Word8Vector.vector
```

`writeBytes opts doc` encodes `doc` into a [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string * document -> unit
```

`writeFile opts (path, doc)` writes `doc` atomically to `path`.

### <a name="val-updateheaders"></a>`updateHeaders`

```sml
val updateHeaders : {
  opts : read_options,
  src : ByteSource.source,
  dst : ByteSink.sink,
  transforms : (int * (header -> header)) list
} -> unit
```

`updateHeaders {opts, src, dst, transforms}` performs lossless surgical FITS header updates from `src` to `dst`.

Copies untouched HDU payload bytes verbatim via [`ByteSink.copyRange`](../../io/sig/BYTE_SINK.md#val-copyrange) without decoding or re-encoding pixel/table payloads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-updateheaders.opts"></a>`opts` | `read_options` |  |
| <a name="fld-updateheaders.src"></a>`src` | `ByteSource.source` |  |
| <a name="fld-updateheaders.dst"></a>`dst` | `ByteSink.sink` |  |
| <a name="fld-updateheaders.transforms"></a>`transforms` | `(int * (header -> header)) list` |  |

## FITS Checksum Utilities &amp; Pretty Printing

### <a name="val-datasum"></a>`datasum`

```sml
val datasum : Word8Vector.vector -> Word32.word
```

`datasum bytes` computes the FITS 32-bit 1's-complement data checksum (`DATASUM`).

### <a name="val-encodechecksum"></a>`encodeChecksum`

```sml
val encodeChecksum : Word32.word -> string
```

`encodeChecksum word` encodes a 32-bit complement checksum as the standard 16-char ASCII [`CHECKSUM`](../../checksum/sig/CHECKSUM.md) string.

### <a name="val-headertopretty"></a>`headerToPretty`

```sml
val headerToPretty : header -> unit Pretty.doc
```

`headerToPretty hdr` formats `hdr` as a readable [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

---

<sub>Generated by runedoc from lib/astro/io/fits\_sig.sml; do not edit.</sub>
