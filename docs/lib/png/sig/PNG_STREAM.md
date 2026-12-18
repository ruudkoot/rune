# signature PNG_STREAM

[PNG Third Edition](../README.md) &rsaquo; Graphics &rsaquo; **PNG_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/png/png\_stream\_sig.sml](../../../../lib/png/png_stream_sig.sml) |

## Synopsis

```sml
signature PNG_STREAM
structure PngStream :> PNG_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PngStream`](../str/PngStream.md) |  | [lib/png/png\_stream.sml](../../../../lib/png/png_stream.sml) |

Constant-memory scanline-streaming PNG-3 file reader and writer.

Streams sequential PNG images row-by-row in O(width) memory without
buffering full uncompressed canvases or `IDAT` payloads. Interlaced Adam7
inputs are decoded seamlessly on [`openReader`](#val-openreader) and yielded in strips.

## Interface

<pre>
signature PNG_STREAM =
sig
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-openreader">openReader</a> : Png.limits -&gt; string -&gt; reader
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; Png.header_info
  val <a href="#val-readermetadata">readerMetadata</a> : reader -&gt; Png.metadata
  val <a href="#val-rowsremaining">rowsRemaining</a> : reader -&gt; int
  val <a href="#val-readrows">readRows</a> : reader * int -&gt; Image.t option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-foldrows">foldRows</a> : Png.limits -&gt; {<a href="#fld-foldrows.path">path</a> : string, <a href="#fld-foldrows.stripheight">stripHeight</a> : int} -&gt; (Image.t * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-openwriter">openWriter</a> : {
    <a href="#fld-openwriter.path">path</a> : string,
    <a href="#fld-openwriter.width">width</a> : int,
    <a href="#fld-openwriter.height">height</a> : int,
    <a href="#fld-openwriter.layout">layout</a> : Image.pixel_layout,
    <a href="#fld-openwriter.colorspace">colorSpace</a> : Image.color_space,
    <a href="#fld-openwriter.alpha">alpha</a> : Image.alpha_mode,
    <a href="#fld-openwriter.options">options</a> : Png.encode_options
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

Streaming PNG file reader positioned at the image scanlines.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Streaming PNG file writer supporting incremental scanline strip writes.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : Png.limits -> string -> reader
```

`openReader limits path` opens a PNG file, validates its signature, `IHDR`, and pre-`IDAT` metadata without loading `IDAT`, and returns a streaming [`reader`](#type-reader).

**Raises** [`Png.PngError`](../sig/PNG.md#exn-pngerror) on malformed headers, ordering errors, or limit violations.

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> Png.header_info
```

`readerHeader r` returns the [`Png.header_info`](../sig/PNG.md#type-header_info) parsed when `r` was opened.

### <a name="val-readermetadata"></a>`readerMetadata`

```sml
val readerMetadata : reader -> Png.metadata
```

`readerMetadata r` returns the pre-`IDAT` [`Png.metadata`](../sig/PNG.md#type-metadata) parsed when `r` was opened.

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

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxRows <= 0`, or [`Png.PngError`](../sig/PNG.md#exn-pngerror) on malformed `IDAT`/ZLIB/CRC data.

**Example** `let val img = Image.fromBytes {width = 2, height = 3, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, Word8.fromInt)} val p = "/tmp/rune_png_stream_ex.png" val () = Png.writeFile p img val r = openReader Png.defaultLimits p val s1 = readRows (r, 2) val s2 = readRows (r, 2) val s3 = readRows (r, 2) val () = closeReader r val () = OS.FileSys.remove p handle _ => () in Option.isSome s1 andalso Image.height (Option.valOf s1) = 2 andalso Option.isSome s2 andalso Image.height (Option.valOf s2) = 1 andalso not (Option.isSome s3) end`

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes the underlying binary file handle (idempotent).

### <a name="val-foldrows"></a>`foldRows`

```sml
val foldRows : Png.limits -> {path : string, stripHeight : int} -> (Image.t * 'a -> 'a) -> 'a -> 'a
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
  alpha : Image.alpha_mode,
  options : Png.encode_options
} -> writer
```

`openWriter spec` opens `path` for streaming sequential PNG output of dimensions `width x height`.

Writes the PNG signature, `IHDR`, and pre-`IDAT` metadata chunks immediately.

**Raises** [`Png.PngError`](../sig/PNG.md#exn-pngerror) if dimensions are non-positive or `#interlace (#options spec)` is true.

**Example** `let val p = "/tmp/rune_png_stream_wr.png" val strip = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val w = openWriter {path = p, width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, options = Png.defaultEncodeOptions} val () = writeRows (w, strip) val () = writeRows (w, strip) val () = closeWriter w val img = Png.decodeFile p val () = OS.FileSys.remove p handle _ => () in Image.height img = 2 andalso Image.width img = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwriter.path"></a>`path` | `string` |  |
| <a name="fld-openwriter.width"></a>`width` | `int` |  |
| <a name="fld-openwriter.height"></a>`height` | `int` |  |
| <a name="fld-openwriter.layout"></a>`layout` | `Image.pixel_layout` |  |
| <a name="fld-openwriter.colorspace"></a>`colorSpace` | `Image.color_space` |  |
| <a name="fld-openwriter.alpha"></a>`alpha` | `Image.alpha_mode` |  |
| <a name="fld-openwriter.options"></a>`options` | `Png.encode_options` |  |

### <a name="val-writerows"></a>`writeRows`

```sml
val writeRows : writer * Image.t -> unit
```

`writeRows (w, strip)` appends all scanline rows of `strip` to `w`.

**Raises** [`Png.PngError`](../sig/PNG.md#exn-pngerror) if `strip` width differs from `w`, remaining height is exceeded, or `w` is closed.

### <a name="val-rowswritten"></a>`rowsWritten`

```sml
val rowsWritten : writer -> int
```

`rowsWritten w` returns the total scanline rows written to `w` so far.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` finishes the ZLIB stream, writes any remaining `IDAT` and `IEND` chunks, and closes `w`.

**Raises** [`Png.PngError`](../sig/PNG.md#exn-pngerror) (`TruncatedData`) if fewer than `height` rows were written before closing.

## See also

[`PNG`](../sig/PNG.md), `IMAGE`

---

<sub>Generated by runedoc from lib/png/png\_stream\_sig.sml; do not edit.</sub>
