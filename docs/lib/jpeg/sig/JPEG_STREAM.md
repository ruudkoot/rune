# signature JPEG_STREAM

[JPEG Codec](../README.md) &rsaquo; Graphics &rsaquo; **JPEG_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/jpeg/jpeg\_stream\_sig.sml](../../../../lib/jpeg/jpeg_stream_sig.sml) |

## Synopsis

```sml
signature JPEG_STREAM
structure JpegStream :> JPEG_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JpegStream`](../str/JpegStream.md) |  | [lib/jpeg/jpeg\_stream.sml](../../../../lib/jpeg/jpeg_stream.sml) |

Constant-memory MCU-row streaming JPEG file reader and writer.

Streams single-scan sequential Baseline (`SOF0`) and Extended Sequential
(`SOF1`) JPEG files MCU-row by MCU-row in O(width) memory without buffering
full canvases or compressed scan streams. Progressive (`SOF2`), Lossless
(`SOF3`), DNL (`height = 0`), and multi-scan files are decoded seamlessly
via [`Jpeg.decodeDocumentWithLimits`](../sig/JPEG.md#val-decodedocumentwithlimits) and yielded in horizontal strips.

## Interface

<pre>
signature JPEG_STREAM =
sig
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-openreader">openReader</a> : Jpeg.limits -&gt; string -&gt; reader
  val <a href="#val-readerinfo">readerInfo</a> : reader -&gt; Jpeg.header_info
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; Jpeg.header_info
  val <a href="#val-rowsremaining">rowsRemaining</a> : reader -&gt; int
  val <a href="#val-readrows">readRows</a> : reader * int -&gt; Image.t option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-foldrows">foldRows</a> : Jpeg.limits -&gt; {<a href="#fld-foldrows.path">path</a> : string, <a href="#fld-foldrows.stripheight">stripHeight</a> : int} -&gt; (Image.t * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-openwriter">openWriter</a> : {
    <a href="#fld-openwriter.path">path</a> : string,
    <a href="#fld-openwriter.width">width</a> : int,
    <a href="#fld-openwriter.height">height</a> : int,
    <a href="#fld-openwriter.layout">layout</a> : Image.pixel_layout,
    <a href="#fld-openwriter.colorspace">colorSpace</a> : Image.color_space,
    <a href="#fld-openwriter.options">options</a> : Jpeg.encode_options
  } -&gt; writer
  val <a href="#val-writerows">writeRows</a> : writer * Image.t -&gt; unit
  val <a href="#val-rowswritten">rowsWritten</a> : writer -&gt; int
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Streaming JPEG file reader positioned at the image scanlines.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Streaming JPEG file writer supporting incremental scanline strip writes.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : Jpeg.limits -> string -> reader
```

`openReader limits path` opens a JPEG file and validates its header without buffering scan payloads.

Parses SOI, metadata, quantization/Huffman tables, and SOF under `limits`, returning a streaming [`reader`](#type-reader).

**Raises** [`Jpeg.JpegError`](../sig/JPEG.md#exn-jpegerror) on malformed headers, unsupported modes, or limit violations.

### <a name="val-readerinfo"></a>`readerInfo`

```sml
val readerInfo : reader -> Jpeg.header_info
```

`readerInfo r` returns the [`Jpeg.header_info`](../sig/JPEG.md#type-header_info) parsed when `r` was opened.

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> Jpeg.header_info
```

`readerHeader r` is an alias for `readerInfo r`.

### <a name="val-rowsremaining"></a>`rowsRemaining`

```sml
val rowsRemaining : reader -> int
```

`rowsRemaining r` returns the number of unread scanline rows left in `r`.

### <a name="val-readrows"></a>`readRows`

```sml
val readRows : reader * int -> Image.t option
```

`readRows (r, maxRows)` reads up to `maxRows` scanline rows from `r` into a compact [`Image.t`](../../image/sig/IMAGE.md#type-t), returning `NONE` at end-of-image.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxRows <= 0`, or [`Jpeg.JpegError`](../sig/JPEG.md#exn-jpegerror) on malformed scan data.

**Example** `let val img = Image.fromBytes {width = 16, height = 16, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (768, fn _ => 0w120)} val p = "/tmp/rune_jpg_stream_ex.jpg" val () = Jpeg.writeFile p img val r = openReader Jpeg.defaultLimits p val s1 = readRows (r, 8) val s2 = readRows (r, 8) val s3 = readRows (r, 8) val () = closeReader r val () = OS.FileSys.remove p handle _ => () in Option.isSome s1 andalso Image.height (Option.valOf s1) = 8 andalso Option.isSome s2 andalso Image.height (Option.valOf s2) = 8 andalso not (Option.isSome s3) end`

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes the underlying binary file handle (idempotent).

### <a name="val-foldrows"></a>`foldRows`

```sml
val foldRows : Jpeg.limits -> {path : string, stripHeight : int} -> (Image.t * 'a -> 'a) -> 'a -> 'a
```

`foldRows limits {path, stripHeight} f init` folds `f (strip, acc)` over every non-empty horizontal strip of `path` and always closes the file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldrows.path"></a>`path` | `string` |  |
| <a name="fld-foldrows.stripheight"></a>`stripHeight` | `int` |  |

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : {
  path : string,
  width : int,
  height : int,
  layout : Image.pixel_layout,
  colorSpace : Image.color_space,
  options : Jpeg.encode_options
} -> writer
```

`openWriter spec` opens `path` for single-pass MCU-row streaming Baseline (`SOF0`) JPEG output of dimensions `width x height`.

Uses standard ITU-T T.81 Annex K.3 Huffman tables so scan bytes stream directly to disk in O(width) memory.

**Raises** [`Jpeg.JpegError`](../sig/JPEG.md#exn-jpegerror) if dimensions are outside `1..65535`, `#progressive (#options spec)` is true, or options/metadata are invalid.

**Example** `let val p = "/tmp/rune_jpg_stream_wr.jpg" val strip = Image.fromBytes {width = 8, height = 4, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.tabulate (32, fn _ => 0w100)} val w = openWriter {path = p, width = 8, height = 8, layout = Image.Gray8, colorSpace = Image.SGray, options = Jpeg.defaultEncodeOptions} val () = writeRows (w, strip) val () = writeRows (w, strip) val () = closeWriter w val img = Jpeg.decodeFile p val () = OS.FileSys.remove p handle _ => () in Image.width img = 8 andalso Image.height img = 8 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwriter.path"></a>`path` | `string` |  |
| <a name="fld-openwriter.width"></a>`width` | `int` |  |
| <a name="fld-openwriter.height"></a>`height` | `int` |  |
| <a name="fld-openwriter.layout"></a>`layout` | `Image.pixel_layout` |  |
| <a name="fld-openwriter.colorspace"></a>`colorSpace` | `Image.color_space` |  |
| <a name="fld-openwriter.options"></a>`options` | `Jpeg.encode_options` |  |

### <a name="val-writerows"></a>`writeRows`

```sml
val writeRows : writer * Image.t -> unit
```

`writeRows (w, strip)` appends all scanline rows of `strip` to `w`.

**Raises** [`Jpeg.JpegError`](../sig/JPEG.md#exn-jpegerror) if `strip` width differs from `w`, remaining height is exceeded, or `w` is closed.

### <a name="val-rowswritten"></a>`rowsWritten`

```sml
val rowsWritten : writer -> int
```

`rowsWritten w` returns the total scanline rows written to `w` so far.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` pads and encodes any buffered final MCU row, flushes the entropy bit writer, writes `EOI` (`0xFF 0xD9`), and closes `w`.

**Raises** [`Jpeg.JpegError`](../sig/JPEG.md#exn-jpegerror) (`TruncatedData`) if fewer than `height` rows were written before closing.

## See also

[`JPEG`](../sig/JPEG.md), `IMAGE`

---

<sub>Generated by runedoc from lib/jpeg/jpeg\_stream\_sig.sml; do not edit.</sub>
