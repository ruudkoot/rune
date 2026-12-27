# signature FITS_STREAM

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **FITS_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/astro/io/fits\_stream\_sig.sml](../../../../lib/astro/io/fits_stream_sig.sml) |

## Synopsis

```sml
signature FITS_STREAM
structure FitsStream :> FITS_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FitsStream`](../str/FitsStream.md) | Constant-memory O(1) streaming FITS 4.0 reader and writer over `ByteSource.source` and `ByteSink.sink`, supporting huge multi-GB images, tile-compressed `ZIMAGE` streams, and multi-million-row `BINTABLE` catalogs within a fixed heap budget. | [lib/astro/io/fits\_stream.sml](../../../../lib/astro/io/fits_stream.sml) |

Constant-memory \$O(1)\$ streaming FITS 4.0 reader and writer over
[`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) and [`ByteSink.sink`](../../io/sig/BYTE_SINK.md#type-sink), supporting huge multi-GB images,
tile-compressed `ZIMAGE` streams, and multi-million-row `BINTABLE` catalogs
within a fixed heap budget.

## Contents

[Streaming Reader](#streaming-reader) &middot;
[Streaming Writer](#streaming-writer)

## Interface

<pre>
signature FITS_STREAM =
sig
  type <a href="#type-reader">reader</a>
  val <a href="#val-openreader">openReader</a> : Fits.read_options -&gt; ByteSource.source -&gt; reader
  val <a href="#val-hducount">hduCount</a> : reader -&gt; int
  val <a href="#val-hdusummary">hduSummary</a> : reader * int -&gt; Fits.hdu_summary
  val <a href="#val-streamimagerows">streamImageRows</a> : {
    <a href="#fld-streamimagerows.reader">reader</a> : reader,
    <a href="#fld-streamimagerows.hduindex">hduIndex</a> : int,
    <a href="#fld-streamimagerows.chunkrows">chunkRows</a> : int
  } -&gt; (int * FitsArray.t -&gt; unit) -&gt; unit
  val <a href="#val-streamtablerows">streamTableRows</a> : {
    <a href="#fld-streamtablerows.reader">reader</a> : reader,
    <a href="#fld-streamtablerows.hduindex">hduIndex</a> : int,
    <a href="#fld-streamtablerows.chunkrows">chunkRows</a> : int
  } -&gt; (int * FitsTable.t -&gt; unit) -&gt; unit
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  type <a href="#type-writer">writer</a>
  type <a href="#type-image_stream">image_stream</a>
  type <a href="#type-table_stream">table_stream</a>
  val <a href="#val-openwriter">openWriter</a> : Fits.write_options -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writeprimaryempty">writePrimaryEmpty</a> : writer * Fits.header -&gt; unit
  val <a href="#val-beginimage">beginImage</a> : {
    <a href="#fld-beginimage.writer">writer</a> : writer,
    <a href="#fld-beginimage.isprimary">isPrimary</a> : bool,
    <a href="#fld-beginimage.extname">extname</a> : string option,
    <a href="#fld-beginimage.header">header</a> : Fits.header,
    <a href="#fld-beginimage.bitpix">bitpix</a> : FitsArray.bitpix,
    <a href="#fld-beginimage.shape">shape</a> : int list,
    <a href="#fld-beginimage.scaling">scaling</a> : FitsArray.scaling
  } -&gt; image_stream
  val <a href="#val-writeimagechunk">writeImageChunk</a> : image_stream * FitsArray.t -&gt; unit
  val <a href="#val-finishimage">finishImage</a> : image_stream -&gt; unit
  val <a href="#val-beginbintable">beginBinTable</a> : {
    <a href="#fld-beginbintable.writer">writer</a> : writer,
    <a href="#fld-beginbintable.extname">extname</a> : string option,
    <a href="#fld-beginbintable.header">header</a> : Fits.header,
    <a href="#fld-beginbintable.schema">schema</a> : FitsTable.column_spec list,
    <a href="#fld-beginbintable.expectedrows">expectedRows</a> : int option
  } -&gt; table_stream
  val <a href="#val-writetablechunk">writeTableChunk</a> : table_stream * FitsTable.t -&gt; unit
  val <a href="#val-finishbintable">finishBinTable</a> : table_stream -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
end
</pre>

## Streaming Reader

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Open random-access streaming FITS reader holding only HDU header directory metadata.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : Fits.read_options -> ByteSource.source -> reader
```

`openReader opts src` scans HDU directory metadata from `src` in \$O(1)\$ data memory.

### <a name="val-hducount"></a>`hduCount`

```sml
val hduCount : reader -> int
```

`hduCount r` returns the number of HDUs indexed in `r`.

### <a name="val-hdusummary"></a>`hduSummary`

```sml
val hduSummary : reader * int -> Fits.hdu_summary
```

`hduSummary (r, idx)` returns the [`Fits.hdu_summary`](../sig/FITS.md#type-hdu_summary) for HDU `idx`.

### <a name="val-streamimagerows"></a>`streamImageRows`

```sml
val streamImageRows : {
  reader : reader,
  hduIndex : int,
  chunkRows : int
} -> (int * FitsArray.t -> unit) -> unit
```

`streamImageRows {reader, hduIndex, chunkRows}` streams a 2D `IMAGE` or `ZIMAGE` HDU row-strip by row-strip.

Invokes callback `(startRow, chunk)` in \$O(\\text{width} \\times \\text{chunkRows})\$ memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamimagerows.reader"></a>`reader` | `reader` |  |
| <a name="fld-streamimagerows.hduindex"></a>`hduIndex` | `int` |  |
| <a name="fld-streamimagerows.chunkrows"></a>`chunkRows` | `int` |  |

### <a name="val-streamtablerows"></a>`streamTableRows`

```sml
val streamTableRows : {
  reader : reader,
  hduIndex : int,
  chunkRows : int
} -> (int * FitsTable.t -> unit) -> unit
```

`streamTableRows {reader, hduIndex, chunkRows}` streams a `TABLE` or `BINTABLE` HDU row-chunk by row-chunk.

Invokes callback `(startRow, chunk)` in \$O(\\text{chunkRows})\$ memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamtablerows.reader"></a>`reader` | `reader` |  |
| <a name="fld-streamtablerows.hduindex"></a>`hduIndex` | `int` |  |
| <a name="fld-streamtablerows.chunkrows"></a>`chunkRows` | `int` |  |

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes the underlying [`ByteSource`](../../io/str/ByteSource.md) of `r` (idempotent).

## Streaming Writer

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Sequential/seekable streaming FITS multi-HDU writer with automatic 2,880-byte block padding and incremental `DATASUM`/[`CHECKSUM`](../../checksum/sig/CHECKSUM.md) accumulation.

### <a name="type-image_stream"></a>`image_stream`

```sml
type image_stream
```

Active handle for streaming pixel rows into an open `IMAGE` HDU.

### <a name="type-table_stream"></a>`table_stream`

```sml
type table_stream
```

Active handle for streaming table chunks into an open `BINTABLE` HDU.

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : Fits.write_options -> ByteSink.sink -> writer
```

`openWriter opts sink` creates a streaming FITS writer over `sink`.

### <a name="val-writeprimaryempty"></a>`writePrimaryEmpty`

```sml
val writePrimaryEmpty : writer * Fits.header -> unit
```

`writePrimaryEmpty (w, hdr)` writes a header-only `NAXIS = 0` Primary HDU.

### <a name="val-beginimage"></a>`beginImage`

```sml
val beginImage : {
  writer : writer,
  isPrimary : bool,
  extname : string option,
  header : Fits.header,
  bitpix : FitsArray.bitpix,
  shape : int list,
  scaling : FitsArray.scaling
} -> image_stream
```

`beginImage {writer, isPrimary, extname, header, bitpix, shape, scaling}` opens an `IMAGE` HDU for streaming row/slab writes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-beginimage.writer"></a>`writer` | `writer` |  |
| <a name="fld-beginimage.isprimary"></a>`isPrimary` | `bool` |  |
| <a name="fld-beginimage.extname"></a>`extname` | `string option` |  |
| <a name="fld-beginimage.header"></a>`header` | `Fits.header` |  |
| <a name="fld-beginimage.bitpix"></a>`bitpix` | `FitsArray.bitpix` |  |
| <a name="fld-beginimage.shape"></a>`shape` | `int list` |  |
| <a name="fld-beginimage.scaling"></a>`scaling` | `FitsArray.scaling` |  |

### <a name="val-writeimagechunk"></a>`writeImageChunk`

```sml
val writeImageChunk : image_stream * FitsArray.t -> unit
```

`writeImageChunk (s, arr)` writes the next sequential slab `arr` (matching inner axes) into `s`.

### <a name="val-finishimage"></a>`finishImage`

```sml
val finishImage : image_stream -> unit
```

`finishImage s` pads the final 2,880-byte FITS block and backpatches `DATASUM`/[`CHECKSUM`](../../checksum/sig/CHECKSUM.md) if seekable.

### <a name="val-beginbintable"></a>`beginBinTable`

```sml
val beginBinTable : {
  writer : writer,
  extname : string option,
  header : Fits.header,
  schema : FitsTable.column_spec list,
  expectedRows : int option
} -> table_stream
```

`beginBinTable {writer, extname, header, schema, expectedRows}` opens a `BINTABLE` HDU for streaming row chunks.

Backpatches `NAXIS2` on [`finishBinTable`](#val-finishbintable) if `expectedRows = NONE` and sink is seekable.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-beginbintable.writer"></a>`writer` | `writer` |  |
| <a name="fld-beginbintable.extname"></a>`extname` | `string option` |  |
| <a name="fld-beginbintable.header"></a>`header` | `Fits.header` |  |
| <a name="fld-beginbintable.schema"></a>`schema` | `FitsTable.column_spec list` |  |
| <a name="fld-beginbintable.expectedrows"></a>`expectedRows` | `int option` |  |

### <a name="val-writetablechunk"></a>`writeTableChunk`

```sml
val writeTableChunk : table_stream * FitsTable.t -> unit
```

`writeTableChunk (s, tbl)` appends rows of `tbl` to `s`.

### <a name="val-finishbintable"></a>`finishBinTable`

```sml
val finishBinTable : table_stream -> unit
```

`finishBinTable s` flushes VLA heap bytes, pads to 2,880 bytes, and backpatches `NAXIS2`/`PCOUNT`/[`CHECKSUM`](../../checksum/sig/CHECKSUM.md).

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w` (idempotent).

---

<sub>Generated by runedoc from lib/astro/io/fits\_stream\_sig.sml; do not edit.</sub>
