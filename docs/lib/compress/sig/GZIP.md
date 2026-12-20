# signature GZIP

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **GZIP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compress/gzip\_sig.sml](../../../../lib/compress/gzip_sig.sml) |

## Synopsis

```sml
signature GZIP
structure Gzip :> GZIP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gzip`](../str/Gzip.md) | RFC 1952 GZIP single-member and multi-member compression and decompression. | [lib/compress/gzip.sml](../../../../lib/compress/gzip.sml) |

RFC 1952 GZIP single-member and multi-member stream compression and decoding.

Supports all RFC 1952 header flags (`FTEXT`, `FHCRC`, `FEXTRA`, `FNAME`,
`FCOMMENT`), deterministic header defaults (`mtime = 0`, `os = 255`),
IEEE 802.3 CRC-32 and `ISIZE mod 2^32` trailer verification, and bounded
output across concatenated multi-member streams.

## Contents

[Constant-Memory Streaming GZIP](#constant-memory-streaming-gzip)

## Interface

<pre>
signature GZIP =
sig
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.mtime">mtime</a> : Word32.word,
    <a href="#fld-header.os">os</a> : Word8.word,
    <a href="#fld-header.filename">filename</a> : string option,
    <a href="#fld-header.comment">comment</a> : string option,
    <a href="#fld-header.extra">extra</a> : Word8Vector.vector option
  }
  val <a href="#val-defaultheader">defaultHeader</a> : header
  val <a href="#val-isgzip">isGzip</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-compress">compress</a> : Deflate.level -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-compresswithheader">compressWithHeader</a> : Deflate.level * header -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithlimit">decompressWithLimit</a> : int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : IntInf.int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithheader">decompressWithHeader</a> :
    int option -&gt; Word8Vector.vector -&gt; {<a href="#fld-decompresswithheader.header">header</a> : header, <a href="#fld-decompresswithheader.data">data</a> : Word8Vector.vector}
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  val <a href="#val-newinflater">newInflater</a> : {<a href="#fld-newinflater.maxoutput">maxOutput</a> : IntInf.int option} -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : Deflate.level -&gt; deflater
  val <a href="#val-newdeflaterwithheader">newDeflaterWithHeader</a> : Deflate.level * header -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-header"></a>`header`

```sml
type header = {
  mtime : Word32.word,
  os : Word8.word,
  filename : string option,
  comment : string option,
  extra : Word8Vector.vector option
}
```

RFC 1952 GZIP member header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.mtime"></a>`mtime` | `Word32.word` |  |
| <a name="fld-header.os"></a>`os` | `Word8.word` |  |
| <a name="fld-header.filename"></a>`filename` | `string option` |  |
| <a name="fld-header.comment"></a>`comment` | `string option` |  |
| <a name="fld-header.extra"></a>`extra` | `Word8Vector.vector option` |  |

### <a name="val-defaultheader"></a>`defaultHeader`

```sml
val defaultHeader : header
```

Deterministic default header: `mtime = 0w0`, `os = 0w255` (unknown).

**Example** `#mtime defaultHeader = 0w0 andalso #os defaultHeader = 0w255`

### <a name="val-isgzip"></a>`isGzip`

```sml
val isGzip : Word8Vector.vector -> bool
```

`isGzip data` is `true` when `data` begins with magic bytes 0x1F 0x8B.

**Example** `isGzip (compress Deflate.Default (Byte.stringToBytes "svg"))`

### <a name="val-compress"></a>`compress`

```sml
val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
```

`compress level data` compresses `data` as a deterministic GZIP member.

Uses [`defaultHeader`](#val-defaultheader) so repeated calls on identical input produce
byte-for-byte identical output.

**Example** `decompress (compress Deflate.Default (Byte.stringToBytes "hello gzip")) = Byte.stringToBytes "hello gzip"`

### <a name="val-compresswithheader"></a>`compressWithHeader`

```sml
val compressWithHeader : Deflate.level * header -> Word8Vector.vector -> Word8Vector.vector
```

`compressWithHeader (level, hdr) data` compresses `data` with header `hdr`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) if `extra` exceeds 65535 bytes or if
`filename` or `comment` contains a NUL byte.

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` inflates a single-member or multi-member GZIP stream.

Uses [`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput) across the full concatenated output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, corrupt DEFLATE data,
output cap exceeded, CRC-32 mismatch, or ISIZE mismatch.

### <a name="val-decompresswithlimit"></a>`decompressWithLimit`

```sml
val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWithLimit maxOut data` inflates GZIP data capped at `maxOut`.

Pass `SOME n` to bound total output across all members to `n` bytes or
`NONE` for unbounded output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, `"OUTPUT-LIMIT"`,
corrupt DEFLATE data, CRC-32 mismatch, or ISIZE mismatch.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith maxOut data` inflates GZIP data bounded by `IntInf.int option` `maxOut`.

### <a name="val-decompresswithheader"></a>`decompressWithHeader`

```sml
val decompressWithHeader :
  int option -> Word8Vector.vector -> {header : header, data : Word8Vector.vector}
```

`decompressWithHeader maxOut data` inflates GZIP data returning first header and payload.

Handles single-member and concatenated multi-member streams while
enforcing `maxOut` across the combined output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, `"OUTPUT-LIMIT"`,
corrupt DEFLATE data, CRC-32 mismatch, or ISIZE mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompresswithheader.header"></a>`header` | `header` |  |
| <a name="fld-decompresswithheader.data"></a>`data` | `Word8Vector.vector` |  |

## Constant-Memory Streaming GZIP

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable constant-memory streaming GZIP decoder (supports concatenated multi-member `.gz` streams).

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable constant-memory streaming GZIP encoder.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming GZIP codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : {maxOutput : IntInf.int option} -> inflater
```

`newInflater {maxOutput}` allocates a constant-memory streaming GZIP decoder capped at `maxOutput` total bytes across all members.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newinflater.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted output, bytes consumed, and completion flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflatechunk.out"></a>`out` | `Word8Vector.vector` |  |
| <a name="fld-inflatechunk.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflatechunk.finished"></a>`finished` | `bool` |  |

### <a name="val-inflateinto"></a>`inflateInto`

```sml
val inflateInto :
  inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}
```

`inflateInto (inf, sl, emit)` streams decoded slices directly to `emit` in constant memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` asserts that `inf` ended cleanly on a verified GZIP member trailer boundary.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : Deflate.level -> deflater
```

`newDeflater level` allocates a streaming GZIP encoder with [`defaultHeader`](#val-defaultheader).

### <a name="val-newdeflaterwithheader"></a>`newDeflaterWithHeader`

```sml
val newDeflaterWithHeader : Deflate.level * header -> deflater
```

`newDeflaterWithHeader (level, hdr)` allocates a streaming GZIP encoder with explicit header `hdr`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted GZIP bytes.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes DEFLATE, writes the 8-byte CRC-32 + ISIZE trailer, and seals `def`.

**Example** `let val d = newDeflater Deflate.Default val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "stream gz")) val b = finishDeflate d in decompress (Word8Vector.concat [a, b]) = Byte.stringToBytes "stream gz" end`

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/gzip\_sig.sml; do not edit.</sub>
