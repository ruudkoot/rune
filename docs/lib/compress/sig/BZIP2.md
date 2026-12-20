# signature BZIP2

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **BZIP2**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compress/bzip2\_sig.sml](../../../../lib/compress/bzip2_sig.sml) |

## Synopsis

```sml
signature BZIP2
structure Bzip2 :> BZIP2
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bzip2`](../str/Bzip2.md) | BZip2 (`.bz2` and ZIP Method 12) compression and bounded decompression. Implements worst-case O(N) SA-IS BWT, MTF + bijective RUNA/RUNB, multi-table canonical Huffman, MSB-first block/stream CRC-32, legacy randomized-block decode, multi-stream support, and RLE1 bomb caps. | [lib/compress/bzip2.sml](../../../../lib/compress/bzip2.sml) |

BZip2 (`.bz2` and ZIP Method 12) compression and bounded decompression.

Implements the full BZip2 bitstream format: `"BZh1"`..`"BZh9"` streams
(100..900 KiB blocks), concatenated multi-stream decoding, worst-case O(N)
SA-IS Burrows-Wheeler Transform on encode, Move-To-Front and bijective
RUNA/RUNB coding, 2..6 canonical Huffman tables, legacy randomized-block
decoding, MSB-first block and combined stream CRC-32 verification, and
strict output caps enforced during RLE1 expansion against bzip2 bombs.

## Interface

<pre>
signature BZIP2 =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  val <a href="#val-defaultblocksize">defaultBlockSize</a> : int
  val <a href="#val-isbzip2">isBzip2</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-compress">compress</a> : int -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithlimit">decompressWithLimit</a> : IntInf.int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : IntInf.int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressslice">decompressSlice</a> :
    IntInf.int option -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompressslice.data">data</a> : Word8Vector.vector, <a href="#fld-decompressslice.consumed">consumed</a> : int}
  val <a href="#val-newinflater">newInflater</a> : {<a href="#fld-newinflater.maxoutput">maxOutput</a> : IntInf.int option, <a href="#fld-newinflater.multistream">multiStream</a> : bool} -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : int -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming BZip2 decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming BZip2 encoder state.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming BZip2 codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="val-defaultblocksize"></a>`defaultBlockSize`

```sml
val defaultBlockSize : int
```

Default BZip2 block size factor (`9`, i.e., 900,000 bytes per block).

**Example** `defaultBlockSize = 9`

### <a name="val-isbzip2"></a>`isBzip2`

```sml
val isBzip2 : Word8Vector.vector -> bool
```

`isBzip2 data` is `true` when `data` begins with `"BZh"` followed by `'1'..'9'`.

**Example** `isBzip2 (compress defaultBlockSize (Byte.stringToBytes "hello"))`

### <a name="val-compress"></a>`compress`

```sml
val compress : int -> Word8Vector.vector -> Word8Vector.vector
```

`compress blockSize100k data` compresses `data` as a BZip2 stream with block size `1..9`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"BZIP2-PARAM"` if `blockSize100k < 1` or `> 9`.

**Example** `decompress (compress 1 (Byte.stringToBytes "banana bandana banana")) = Byte.stringToBytes "banana bandana banana"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` decodes a single- or multi-stream BZip2 buffer using [`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, corrupt BWT/Huffman
data, CRC mismatch, truncated input, or `"OUTPUT-LIMIT"`.

### <a name="val-decompresswithlimit"></a>`decompressWithLimit`

```sml
val decompressWithLimit : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWithLimit maxOut data` decodes BZip2 `data` capped at `maxOut` output bytes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed streams or `"OUTPUT-LIMIT"`.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith maxOut data` decodes BZip2 `data` capped at `IntInf.int option` `maxOut` bytes.

### <a name="val-decompressslice"></a>`decompressSlice`

```sml
val decompressSlice :
  IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressSlice maxOut sl` decodes one BZip2 stream from `sl`, returning `{data, consumed}`.

Stops after the first complete BZip2 end-of-stream marker so framed
containers (such as ZIP Method 12 with Data Descriptors) obtain the exact
compressed byte length.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed streams or `"OUTPUT-LIMIT"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressslice.consumed"></a>`consumed` | `int` |  |

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : {maxOutput : IntInf.int option, multiStream : bool} -> inflater
```

`newInflater {maxOutput, multiStream}` allocates a streaming BZip2 decoder.

Pass `multiStream = false` for a single ZIP Method 12 member (stopping at
the first end-of-stream marker) or `multiStream = true` for concatenated
`.bz2` files.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newinflater.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-newinflater.multistream"></a>`multiStream` | `bool` |  |

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes available blocks from `sl`, returning emitted output, bytes consumed, and completion flag.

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

`inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` verifies that `inf` reached a valid BZip2 end-of-stream marker and combined CRC.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : int -> deflater
```

`newDeflater blockSize100k` allocates a streaming BZip2 encoder with block size `1..9`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def`, emitting any completed BZip2 blocks.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes the final BZip2 block, writes the end-of-stream marker and combined CRC, and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/bzip2\_sig.sml; do not edit.</sub>
