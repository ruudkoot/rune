# signature BROTLI

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **BROTLI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compress/brotli\_sig.sml](../../../../lib/compress/brotli_sig.sml) |

## Synopsis

```sml
signature BROTLI
structure Brotli :> BROTLI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Brotli`](../str/Brotli.md) | Brotli: Pure Standard ML '97 RFC 7932 Brotli decoder and encoder with full 122,784-byte Appendix A static dictionary and all 121 Appendix B transforms (docs/plans/lib/http.md, M1). | [lib/compress/brotli.sml](../../../../lib/compress/brotli.sml) |

RFC 7932 Brotli (`.br` and HTTP `Content-Encoding: br`) compression and
bounded decompression.

Implements the complete RFC 7932 bitstream specification: variable-width
window headers (`WBITS` 10\..24), empty/metadata/uncompressed/compressed
meta-blocks, block types and counts, all four literal context modes
(`LSB6`, `MSB6`, `UTF8`, `Signed`), RLE + Inverse Move-To-Front context
maps, simple and complex canonical prefix codes, 704-symbol insert-and-copy
commands, `NPOSTFIX`/`NDIRECT` distance coding with 4-entry recent distance
ring buffer, the complete 122,784-byte Appendix A static dictionary with all
121 Appendix B transforms, and pre-allocation window and output caps against
Brotli decompression bombs.

## Interface

<pre>
signature BROTLI =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  val <a href="#val-defaultmaxwindowbytes">defaultMaxWindowBytes</a> : int
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.maxwindowbytes">maxWindowBytes</a> : int option
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-compress">compress</a> : Deflate.level -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithlimit">decompressWithLimit</a> : int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-newinflater">newInflater</a> : decode_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> : inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; Word8Vector.vector
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : Deflate.level -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming Brotli decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming Brotli encoder state.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming Brotli codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="val-defaultmaxwindowbytes"></a>`defaultMaxWindowBytes`

```sml
val defaultMaxWindowBytes : int
```

Default maximum output window size (`16777216` \= 16 MiB, RFC 7932 `WBITS = 24`).

**Example** `Brotli.defaultMaxWindowBytes = 16777216`

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  maxOutput : IntInf.int option,
  maxWindowBytes : int option
}
```

Decompression options bounding window and total decoded output size.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.maxwindowbytes"></a>`maxWindowBytes` | `int option` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default decode options (`maxOutput = SOME Deflate.defaultMaxOutput`, `maxWindowBytes = SOME defaultMaxWindowBytes`).

### <a name="val-compress"></a>`compress`

```sml
val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
```

`compress level data` compresses `data` into an RFC 7932 Brotli stream at effort `level`.

**Example** `Brotli.decompress (Brotli.compress Deflate.Default (Byte.stringToBytes "hello brotli brotli")) = Byte.stringToBytes "hello brotli brotli"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` decodes an RFC 7932 Brotli stream under [`defaultDecodeOptions`](#val-defaultdecodeoptions).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed bitstreams, `"BROTLI-WINDOW-LIMIT"`, or `"OUTPUT-LIMIT"`.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decodes an RFC 7932 Brotli stream enforcing `opts`.

### <a name="val-decompresswithlimit"></a>`decompressWithLimit`

```sml
val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWithLimit maxOut data` decodes an RFC 7932 Brotli stream capped at `maxOut` output bytes.

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a streaming Brotli decoder enforcing `opts`.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk : inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` feeds compressed bytes `sl` into `inf`, returning newly decoded output, bytes consumed, and completion flag.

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

`inflateInto (inf, sl, emit)` feeds compressed bytes `sl` into `inf`, streaming output slices directly to `emit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> Word8Vector.vector
```

`finishInflate inf` finishes decoding any remaining buffered input and asserts clean RFC 7932 stream termination.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : Deflate.level -> deflater
```

`newDeflater level` allocates a streaming Brotli encoder at effort `level`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns emitted Brotli meta-block bytes.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes any remaining buffered bytes, emits the final empty meta-block, and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/brotli\_sig.sml; do not edit.</sub>
