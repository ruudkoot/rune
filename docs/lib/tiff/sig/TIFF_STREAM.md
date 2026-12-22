# signature TIFF_STREAM

[TIFF 6.0 and BigTIFF](../README.md) &rsaquo; Graphics &rsaquo; **TIFF_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/tiff/tiff\_stream\_sig.sml](../../../../lib/tiff/tiff_stream_sig.sml) |

## Synopsis

```sml
signature TIFF_STREAM
structure TiffStream :> TIFF_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TiffStream`](../str/TiffStream.md) |  | [lib/tiff/tiff\_stream.sml](../../../../lib/tiff/tiff_stream.sml) |

Constant-memory strip-streaming TIFF 6.0 and BigTIFF file reader and writer.

Streams single-plane strip-based TIFF and BigTIFF files strip-by-strip in
O(rowsPerStrip \* width) memory over [`ByteSource`](../../io/str/ByteSource.md) and [`ByteSink`](../../io/str/ByteSink.md). Tiled,
planar, or subsampled YCbCr inputs are decoded seamlessly via
[`Tiff.decodeDocumentFileWithLimits`](../sig/TIFF.md#val-decodedocumentfilewithlimits) on [`openReader`](#val-openreader) and yielded in
horizontal strips.

## Contents

[Random-access multi-IFD tiled reader and writer](#random-access-multi-ifd-tiled-reader-and-writer)

## Interface

<pre>
signature TIFF_STREAM =
sig
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-openreader">openReader</a> : Tiff.limits -&gt; string -&gt; reader
  val <a href="#val-readerinfo">readerInfo</a> : reader -&gt; Tiff.page_info
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; Tiff.page_info
  val <a href="#val-readerbyteorder">readerByteOrder</a> : reader -&gt; Tiff.byte_order
  val <a href="#val-readerexif">readerExif</a> : reader -&gt; Exif.t option
  val <a href="#val-readericc">readerIcc</a> : reader -&gt; Icc.profile option
  val <a href="#val-readerdpi">readerDpi</a> : reader -&gt; {<a href="#fld-readerdpi.x">x</a> : real, <a href="#fld-readerdpi.y">y</a> : real} option
  val <a href="#val-stripsremaining">stripsRemaining</a> : reader -&gt; int
  val <a href="#val-readstrip">readStrip</a> : reader -&gt; Image.t option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-foldstrips">foldStrips</a> : Tiff.limits -&gt; string -&gt; (Image.t * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-openwriter">openWriter</a> : {
    <a href="#fld-openwriter.path">path</a> : string,
    <a href="#fld-openwriter.width">width</a> : int,
    <a href="#fld-openwriter.height">height</a> : int,
    <a href="#fld-openwriter.layout">layout</a> : Image.pixel_layout,
    <a href="#fld-openwriter.colorspace">colorSpace</a> : Image.color_space,
    <a href="#fld-openwriter.alpha">alpha</a> : Image.alpha_mode,
    <a href="#fld-openwriter.options">options</a> : Tiff.encode_options
  } -&gt; writer
  val <a href="#val-writestrip">writeStrip</a> : writer * Image.t -&gt; unit
  val <a href="#val-rowswritten">rowsWritten</a> : writer -&gt; int
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
  datatype <a href="#type-band_data">band_data</a> = datatype Tiff.band_data
  type <a href="#type-raw_bands">raw_bands</a> = Tiff.raw_bands
  type <a href="#type-tiled_reader">tiled_reader</a>
  type <a href="#type-tiled_writer">tiled_writer</a>
  type <a href="#type-tile_geom">tile_geom</a> = {
    <a href="#fld-tile_geom.tilewidth">tileWidth</a> : int,
    <a href="#fld-tile_geom.tileheight">tileHeight</a> : int,
    <a href="#fld-tile_geom.tilesx">tilesX</a> : int,
    <a href="#fld-tile_geom.tilesy">tilesY</a> : int
  }
  type <a href="#type-tiled_write_options">tiled_write_options</a> = {
    <a href="#fld-tiled_write_options.byteorder">byteOrder</a> : Tiff.byte_order,
    <a href="#fld-tiled_write_options.bigtiff">bigTiff</a> : bool,
    <a href="#fld-tiled_write_options.compression">compression</a> : Tiff.compression,
    <a href="#fld-tiled_write_options.predictor">predictor</a> : Tiff.predictor,
    <a href="#fld-tiled_write_options.tilewidth">tileWidth</a> : int,
    <a href="#fld-tiled_write_options.tileheight">tileHeight</a> : int,
    <a href="#fld-tiled_write_options.photometric">photometric</a> : int,
    <a href="#fld-tiled_write_options.planar">planar</a> : bool,
    <a href="#fld-tiled_write_options.ifdsbeforedata">ifdsBeforeData</a> : bool,
    <a href="#fld-tiled_write_options.dpi">dpi</a> : {x : real, y : real} option,
    <a href="#fld-tiled_write_options.orientation">orientation</a> : int option,
    <a href="#fld-tiled_write_options.exif">exif</a> : Exif.t option,
    <a href="#fld-tiled_write_options.icc">icc</a> : Icc.profile option,
    <a href="#fld-tiled_write_options.extratags">extraTags</a> : Tiff.raw_tag list
  }
  val <a href="#val-opentiledreader">openTiledReader</a> : Tiff.limits -&gt; string -&gt; tiled_reader
  val <a href="#val-opentiledreaderfromsource">openTiledReaderFromSource</a> : Tiff.limits -&gt; ByteSource.source -&gt; tiled_reader
  val <a href="#val-tiledpagecount">tiledPageCount</a> : tiled_reader -&gt; int
  val <a href="#val-tiledpageinfo">tiledPageInfo</a> : tiled_reader * int -&gt; Tiff.page_info
  val <a href="#val-tiledpagerawtags">tiledPageRawTags</a> : tiled_reader * int -&gt; Tiff.raw_tag list
  val <a href="#val-tilegeometry">tileGeometry</a> : tiled_reader * int -&gt; tile_geom option
  val <a href="#val-readtile">readTile</a> : tiled_reader * int * int * int -&gt; Image.t
  val <a href="#val-readtilebands">readTileBands</a> : tiled_reader * int * int * int -&gt; raw_bands
  val <a href="#val-readwindow">readWindow</a> : tiled_reader * int * Image.rect -&gt; Image.t
  val <a href="#val-readwindowbands">readWindowBands</a> : tiled_reader * int * Image.rect -&gt; raw_bands
  val <a href="#val-closetiledreader">closeTiledReader</a> : tiled_reader -&gt; unit
  val <a href="#val-opentiledwriter">openTiledWriter</a> : {
    <a href="#fld-opentiledwriter.path">path</a> : string,
    <a href="#fld-opentiledwriter.pages">pages</a> : {width : int, height : int, samplesPerPixel : int,
             bitsPerSample : int, sampleFormat : int,
             options : tiled_write_options} list
  } -&gt; tiled_writer
  val <a href="#val-opentiledwritertosink">openTiledWriterToSink</a> : {
    <a href="#fld-opentiledwritertosink.sink">sink</a> : ByteSink.sink,
    <a href="#fld-opentiledwritertosink.pages">pages</a> : {width : int, height : int, samplesPerPixel : int,
             bitsPerSample : int, sampleFormat : int,
             options : tiled_write_options} list
  } -&gt; tiled_writer
  val <a href="#val-writetile">writeTile</a> : tiled_writer * int * int * int * Image.t -&gt; unit
  val <a href="#val-writetilebands">writeTileBands</a> : tiled_writer * int * int * int * raw_bands -&gt; unit
  val <a href="#val-closetiledwriter">closeTiledWriter</a> : tiled_writer -&gt; unit
end
</pre>

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Streaming TIFF/BigTIFF file reader positioned at IFD0 image strips.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Streaming TIFF/BigTIFF file writer supporting incremental strip writes.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : Tiff.limits -> string -> reader
```

`openReader limits path` opens a TIFF or BigTIFF file via [`ByteSource.fromFile`](../../io/sig/BYTE_SOURCE.md#val-fromfile)
and validates IFD0 and strip bounds.

Avoids loading strip payloads eagerly.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) on malformed headers, cyclic IFDs, missing tags, or limit violations.

### <a name="val-readerinfo"></a>`readerInfo`

```sml
val readerInfo : reader -> Tiff.page_info
```

`readerInfo r` returns the [`Tiff.page_info`](../sig/TIFF.md#type-page_info) parsed from IFD0 when `r` was opened.

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> Tiff.page_info
```

`readerHeader r` is an alias for `readerInfo r`.

### <a name="val-readerbyteorder"></a>`readerByteOrder`

```sml
val readerByteOrder : reader -> Tiff.byte_order
```

`readerByteOrder r` returns the container byte order (`LittleEndian` or `BigEndian`).

### <a name="val-readerexif"></a>`readerExif`

```sml
val readerExif : reader -> Exif.t option
```

`readerExif r` returns the parsed Exif metadata attached to IFD0, if any.

### <a name="val-readericc"></a>`readerIcc`

```sml
val readerIcc : reader -> Icc.profile option
```

`readerIcc r` returns the parsed ICC profile attached to IFD0, if any.

### <a name="val-readerdpi"></a>`readerDpi`

```sml
val readerDpi : reader -> {x : real, y : real} option
```

`readerDpi r` returns the resolved physical DPI from IFD0, if present.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readerdpi.x"></a>`x` | `real` |  |
| <a name="fld-readerdpi.y"></a>`y` | `real` |  |

### <a name="val-stripsremaining"></a>`stripsRemaining`

```sml
val stripsRemaining : reader -> int
```

`stripsRemaining r` returns the number of unread horizontal strips remaining in `r`.

### <a name="val-readstrip"></a>`readStrip`

```sml
val readStrip : reader -> Image.t option
```

`readStrip r` reads, decompresses, and unpacks the next horizontal strip into an [`Image.t`](../../image/sig/IMAGE.md#type-t), returning `NONE` when all strips have been read.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) on truncated/corrupt strip data or decompression failure.

**Example** `let val img = Image.fromBytes {width = 2, height = 4, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.tabulate (8, Word8.fromInt)} val opts = {byteOrder = Tiff.LittleEndian, bigTiff = false, compression = Tiff.Deflate, predictor = Tiff.PredNone, storage = Tiff.Strips 2, jpegQuality = 85, dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []} val p = "/tmp/rune_tiff_stream_ex.tif" val () = Tiff.writeFileWith opts p img val r = openReader Tiff.defaultLimits p val s1 = readStrip r val s2 = readStrip r val s3 = readStrip r val () = closeReader r val () = OS.FileSys.remove p handle _ => () in Option.isSome s1 andalso Image.height (Option.valOf s1) = 2 andalso Option.isSome s2 andalso Image.height (Option.valOf s2) = 2 andalso not (Option.isSome s3) end`

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes the underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) handle (idempotent).

### <a name="val-foldstrips"></a>`foldStrips`

```sml
val foldStrips : Tiff.limits -> string -> (Image.t * 'a -> 'a) -> 'a -> 'a
```

`foldStrips limits path f init` folds `f (strip, acc)` over every strip of page 0 of `path` and always closes the file.

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : {
  path : string,
  width : int,
  height : int,
  layout : Image.pixel_layout,
  colorSpace : Image.color_space,
  alpha : Image.alpha_mode,
  options : Tiff.encode_options
} -> writer
```

`openWriter spec` opens `path` via [`ByteSink.toFile`](../../io/sig/BYTE_SINK.md#val-tofile) for streaming strip-based TIFF or BigTIFF output.

Writes the header placeholder immediately, streams each compressed strip directly to disk in O(rowsPerStrip \* width) memory, and emits IFD0 plus patches the first-IFD offset on [`closeWriter`](#val-closewriter).

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if dimensions are non-positive or `#storage (#options spec)` specifies `Tiles` instead of `Strips`.

**Example** `let val p = "/tmp/rune_tiff_stream_wr.tif" val strip = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (12, Word8.fromInt)} val opts = {byteOrder = Tiff.LittleEndian, bigTiff = false, compression = Tiff.Uncompressed, predictor = Tiff.PredNone, storage = Tiff.Strips 2, jpegQuality = 85, dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []} val w = openWriter {path = p, width = 2, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, options = opts} val () = writeStrip (w, strip) val () = writeStrip (w, strip) val () = closeWriter w val out = Tiff.decodeFile p val () = OS.FileSys.remove p handle _ => () in Image.height out = 4 andalso Image.width out = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwriter.path"></a>`path` | `string` |  |
| <a name="fld-openwriter.width"></a>`width` | `int` |  |
| <a name="fld-openwriter.height"></a>`height` | `int` |  |
| <a name="fld-openwriter.layout"></a>`layout` | `Image.pixel_layout` |  |
| <a name="fld-openwriter.colorspace"></a>`colorSpace` | `Image.color_space` |  |
| <a name="fld-openwriter.alpha"></a>`alpha` | `Image.alpha_mode` |  |
| <a name="fld-openwriter.options"></a>`options` | `Tiff.encode_options` |  |

### <a name="val-writestrip"></a>`writeStrip`

```sml
val writeStrip : writer * Image.t -> unit
```

`writeStrip (w, strip)` buffers/compresses `strip` rows and writes complete strips directly to disk.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `strip` width differs from `w`, remaining height is exceeded, or `w` is closed.

### <a name="val-rowswritten"></a>`rowsWritten`

```sml
val rowsWritten : writer -> int
```

`rowsWritten w` returns the total scanline rows passed to `w` so far.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes any trailing partial strip, writes IFD0 (and optional Exif sub-IFDs), patches the header first-IFD offset, and closes `w`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) (`TruncatedData`) if fewer than `height` rows were written before closing.

## Random-access multi-IFD tiled reader and writer

### <a name="type-band_data"></a>`band_data`

```sml
datatype band_data = datatype Tiff.band_data
```

Typed single-band sample storage re-exported from [`Tiff.band_data`](../sig/TIFF.md#type-band_data).

### <a name="type-raw_bands"></a>`raw_bands`

```sml
type raw_bands = Tiff.raw_bands
```

Arbitrary N-band raw raster sample container re-exported from [`Tiff.raw_bands`](../sig/TIFF.md#type-raw_bands).

### <a name="type-tiled_reader"></a>`tiled_reader`

```sml
type tiled_reader
```

Random-access multi-IFD TIFF/BigTIFF reader supporting O(1) tile and window decoding.

### <a name="type-tiled_writer"></a>`tiled_writer`

```sml
type tiled_writer
```

Streaming multi-IFD tiled TIFF/BigTIFF writer supporting COG IFD-before-data layout.

### <a name="type-tile_geom"></a>`tile_geom`

```sml
type tile_geom = {
  tileWidth : int,
  tileHeight : int,
  tilesX : int,
  tilesY : int
}
```

Tile grid dimensions for a tiled TIFF page.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tile_geom.tilewidth"></a>`tileWidth` | `int` | Width of each tile in pixels. |
| <a name="fld-tile_geom.tileheight"></a>`tileHeight` | `int` | Height of each tile in pixels. |
| <a name="fld-tile_geom.tilesx"></a>`tilesX` | `int` | Number of tiles across the image width. |
| <a name="fld-tile_geom.tilesy"></a>`tilesY` | `int` | Number of tiles down the image height. |

### <a name="type-tiled_write_options"></a>`tiled_write_options`

```sml
type tiled_write_options = {
  byteOrder : Tiff.byte_order,
  bigTiff : bool,
  compression : Tiff.compression,
  predictor : Tiff.predictor,
  tileWidth : int,
  tileHeight : int,
  photometric : int,
  planar : bool,
  ifdsBeforeData : bool,
  dpi : {x : real, y : real} option,
  orientation : int option,
  exif : Exif.t option,
  icc : Icc.profile option,
  extraTags : Tiff.raw_tag list
}
```

Page-level options for [`openTiledWriter`](#val-opentiledwriter) and [`openTiledWriterToSink`](#val-opentiledwritertosink).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tiled_write_options.byteorder"></a>`byteOrder` | `Tiff.byte_order` |  |
| <a name="fld-tiled_write_options.bigtiff"></a>`bigTiff` | `bool` |  |
| <a name="fld-tiled_write_options.compression"></a>`compression` | `Tiff.compression` |  |
| <a name="fld-tiled_write_options.predictor"></a>`predictor` | `Tiff.predictor` |  |
| <a name="fld-tiled_write_options.tilewidth"></a>`tileWidth` | `int` |  |
| <a name="fld-tiled_write_options.tileheight"></a>`tileHeight` | `int` |  |
| <a name="fld-tiled_write_options.photometric"></a>`photometric` | `int` |  |
| <a name="fld-tiled_write_options.planar"></a>`planar` | `bool` |  |
| <a name="fld-tiled_write_options.ifdsbeforedata"></a>`ifdsBeforeData` | `bool` |  |
| <a name="fld-tiled_write_options.dpi"></a>`dpi` | `{x : real, y : real} option` |  |
| <a name="fld-tiled_write_options.orientation"></a>`orientation` | `int option` |  |
| <a name="fld-tiled_write_options.exif"></a>`exif` | `Exif.t option` |  |
| <a name="fld-tiled_write_options.icc"></a>`icc` | `Icc.profile option` |  |
| <a name="fld-tiled_write_options.extratags"></a>`extraTags` | `Tiff.raw_tag list` |  |

### <a name="val-opentiledreader"></a>`openTiledReader`

```sml
val openTiledReader : Tiff.limits -> string -> tiled_reader
```

`openTiledReader lim path` opens `path` and parses all IFDs lazily without reading pixel payloads.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) on invalid headers, cyclic IFDs, truncated tables, or limit violations.

### <a name="val-opentiledreaderfromsource"></a>`openTiledReaderFromSource`

```sml
val openTiledReaderFromSource : Tiff.limits -> ByteSource.source -> tiled_reader
```

`openTiledReaderFromSource lim src` parses all IFDs lazily from `src` without reading pixel payloads.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) on invalid headers, cyclic IFDs, truncated tables, or limit violations.

### <a name="val-tiledpagecount"></a>`tiledPageCount`

```sml
val tiledPageCount : tiled_reader -> int
```

`tiledPageCount r` returns the number of IFD pages in `r`.

### <a name="val-tiledpageinfo"></a>`tiledPageInfo`

```sml
val tiledPageInfo : tiled_reader * int -> Tiff.page_info
```

`tiledPageInfo (r, pageIdx)` returns the [`Tiff.page_info`](../sig/TIFF.md#type-page_info) for page `pageIdx`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `pageIdx` is out of range.

### <a name="val-tiledpagerawtags"></a>`tiledPageRawTags`

```sml
val tiledPageRawTags : tiled_reader * int -> Tiff.raw_tag list
```

`tiledPageRawTags (r, pageIdx)` returns all non-structural raw tags (including GeoTIFF tags) of page `pageIdx`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `pageIdx` is out of range.

### <a name="val-tilegeometry"></a>`tileGeometry`

```sml
val tileGeometry : tiled_reader * int -> tile_geom option
```

`tileGeometry (r, pageIdx)` returns `SOME` tile geometry for tiled IFDs, or `NONE` for strip IFDs.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `pageIdx` is out of range.

### <a name="val-readtile"></a>`readTile`

```sml
val readTile : tiled_reader * int * int * int -> Image.t
```

`readTile (r, pageIdx, tx, ty)` decodes tile `(tx, ty)` of page `pageIdx` into an [`Image.t`](../../image/sig/IMAGE.md#type-t).

Reads only the byte range for tile `(tx, ty)`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if closed, out of range, non-tiled, or `samplesPerPixel > 4`.

### <a name="val-readtilebands"></a>`readTileBands`

```sml
val readTileBands : tiled_reader * int * int * int -> raw_bands
```

`readTileBands (r, pageIdx, tx, ty)` decodes tile `(tx, ty)` of page `pageIdx` into N-band [`raw_bands`](#type-raw_bands).

Supports arbitrary `samplesPerPixel >= 1` and reads only the byte range for tile `(tx, ty)`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if closed, out of range, non-tiled, or decompression fails.

### <a name="val-readwindow"></a>`readWindow`

```sml
val readWindow : tiled_reader * int * Image.rect -> Image.t
```

`readWindow (r, pageIdx, rect)` decodes sub-region `rect` using only intersecting tiles or strips.

Reads O(tiles in window) byte ranges without decoding the full page.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if closed, out of range, exceeds `maxPixels`, or `samplesPerPixel > 4`.

### <a name="val-readwindowbands"></a>`readWindowBands`

```sml
val readWindowBands : tiled_reader * int * Image.rect -> raw_bands
```

`readWindowBands (r, pageIdx, rect)` decodes sub-region `rect` into N-band [`raw_bands`](#type-raw_bands) via O(tiles in window) I/O.

Supports arbitrary `samplesPerPixel >= 1` across tiled and strip IFDs.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if closed, out of range, exceeds `maxPixels`, or decompression fails.

### <a name="val-closetiledreader"></a>`closeTiledReader`

```sml
val closeTiledReader : tiled_reader -> unit
```

`closeTiledReader r` closes the underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) handle (idempotent).

### <a name="val-opentiledwriter"></a>`openTiledWriter`

```sml
val openTiledWriter : {
  path : string,
  pages : {width : int, height : int, samplesPerPixel : int,
           bitsPerSample : int, sampleFormat : int,
           options : tiled_write_options} list
} -> tiled_writer
```

`openTiledWriter spec` opens `path` via [`ByteSink.toFile`](../../io/sig/BYTE_SINK.md#val-tofile) for multi-IFD tiled TIFF or COG output.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `pages` is empty or any page specification or option is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opentiledwriter.path"></a>`path` | `string` |  |
| <a name="fld-opentiledwriter.pages"></a>`pages` | `{width : int, height : int, samplesPerPixel : int, bitsPerSample : int, sampleFormat : int, options : tiled_write_options} list` |  |

### <a name="val-opentiledwritertosink"></a>`openTiledWriterToSink`

```sml
val openTiledWriterToSink : {
  sink : ByteSink.sink,
  pages : {width : int, height : int, samplesPerPixel : int,
           bitsPerSample : int, sampleFormat : int,
           options : tiled_write_options} list
} -> tiled_writer
```

`openTiledWriterToSink spec` initializes a multi-IFD tiled TIFF or COG writer over `sink`.

Pre-allocates IFD tables upfront when `ifdsBeforeData = true` (requiring `ByteSink.isSeekable sink`).

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `pages` is empty, options are invalid, or `sink` is not seekable.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opentiledwritertosink.sink"></a>`sink` | `ByteSink.sink` |  |
| <a name="fld-opentiledwritertosink.pages"></a>`pages` | `{width : int, height : int, samplesPerPixel : int, bitsPerSample : int, sampleFormat : int, options : tiled_write_options} list` |  |

### <a name="val-writetile"></a>`writeTile`

```sml
val writeTile : tiled_writer * int * int * int * Image.t -> unit
```

`writeTile (w, pageIdx, tx, ty, img)` encodes and writes `img` as tile `(tx, ty)` of page `pageIdx`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `w` is closed, coordinates are out of range, or `img` is incompatible.

### <a name="val-writetilebands"></a>`writeTileBands`

```sml
val writeTileBands : tiled_writer * int * int * int * raw_bands -> unit
```

`writeTileBands (w, pageIdx, tx, ty, bands)` encodes and writes raw `bands` as tile `(tx, ty)` of page `pageIdx`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if `w` is closed, coordinates are out of range, or `bands` mismatches the page.

### <a name="val-closetiledwriter"></a>`closeTiledWriter`

```sml
val closeTiledWriter : tiled_writer -> unit
```

`closeTiledWriter w` finalizes IFD tables (leaving unwritten tiles as `(0, 0)`) and closes `w`.

**Raises** [`Tiff.TiffError`](../sig/TIFF.md#exn-tifferror) if a Classic TIFF exceeds 4 GiB or sink patching fails.

## See also

[`TIFF`](../sig/TIFF.md), `IMAGE`

---

<sub>Generated by runedoc from lib/tiff/tiff\_stream\_sig.sml; do not edit.</sub>
