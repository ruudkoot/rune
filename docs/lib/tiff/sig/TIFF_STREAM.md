# signature TIFF_STREAM

[TIFF 6.0 and BigTIFF](../README.md) &rsaquo; Graphics &rsaquo; **TIFF_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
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

## See also

[`TIFF`](../sig/TIFF.md), `IMAGE`

---

<sub>Generated by runedoc from lib/tiff/tiff\_stream\_sig.sml; do not edit.</sub>
