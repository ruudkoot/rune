# signature ZLIB

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **ZLIB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/compress/zlib\_sig.sml](../../../../lib/compress/zlib_sig.sml) |

## Synopsis

```sml
signature ZLIB
structure Zlib :> ZLIB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Zlib`](../str/Zlib.md) | RFC 1950 ZLIB compression and decompression over Deflate and Adler32. | [lib/compress/zlib.sml](../../../../lib/compress/zlib.sml) |

RFC 1950 ZLIB stream framing over DEFLATE with Adler-32 verification.

Validates the two-byte CMF/FLG header (method 8, window size up to 32 KiB,
FCHECK mod 31, and rejecting preset dictionaries with `ZLIB-FDICT`) and the
big-endian four-byte Adler-32 trailer.

## Contents

[Constant-Memory Streaming ZLIB](#constant-memory-streaming-zlib)

## Interface

<pre>
signature ZLIB =
sig
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.windowbits">windowBits</a> : int,
    <a href="#fld-header.flevel">flevel</a> : int,
    <a href="#fld-header.hasdict">hasDict</a> : bool
  }
  val <a href="#val-compress">compress</a> : Deflate.level -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithlimit">decompressWithLimit</a> : int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : IntInf.int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-inspectheader">inspectHeader</a> : Word8Vector.vector -&gt; header option
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  val <a href="#val-newinflater">newInflater</a> : {<a href="#fld-newinflater.maxoutput">maxOutput</a> : IntInf.int option} -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> : inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> : inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : Deflate.level -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-header"></a>`header`

```sml
type header = {
  windowBits : int,
  flevel : int,
  hasDict : bool
}
```

Parsed RFC 1950 ZLIB header fields.

`windowBits` is `CINFO + 8` (`8..15`), `flevel` is the compression hint
(`0..3`), and `hasDict` reports whether `FDICT` is set.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.windowbits"></a>`windowBits` | `int` |  |
| <a name="fld-header.flevel"></a>`flevel` | `int` |  |
| <a name="fld-header.hasdict"></a>`hasDict` | `bool` |  |

### <a name="val-compress"></a>`compress`

```sml
val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
```

`compress level data` wraps `data` in an RFC 1950 ZLIB stream at `level`.

**Example** `decompress (compress Deflate.Default (Byte.stringToBytes "zlib test")) = Byte.stringToBytes "zlib test"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` decodes a ZLIB stream using [`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, preset dictionaries
(`"ZLIB-FDICT"`), malformed DEFLATE data, output cap exceeded, or Adler-32
mismatch.

### <a name="val-decompresswithlimit"></a>`decompressWithLimit`

```sml
val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWithLimit maxOut data` decodes a ZLIB stream capped at `maxOut`.

Pass `SOME n` to bound output to `n` bytes or `NONE` for unbounded output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, `"ZLIB-FDICT"`,
`"OUTPUT-LIMIT"`, malformed DEFLATE data, or Adler-32 mismatch.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith maxOut data` decodes a ZLIB stream bounded by `IntInf.int option` `maxOut`.

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> header option
```

`inspectHeader data` parses the leading ZLIB header, or `NONE` if invalid.

**Example** `inspectHeader (compress Deflate.Default (Byte.stringToBytes "hi")) = SOME {windowBits = 15, flevel = 2, hasDict = false}`

## Constant-Memory Streaming ZLIB

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable constant-memory streaming ZLIB decoder (validates CMF/FLG and trailing Adler-32).

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable constant-memory streaming ZLIB encoder.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming ZLIB codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : {maxOutput : IntInf.int option} -> inflater
```

`newInflater {maxOutput}` allocates a constant-memory streaming ZLIB decoder capped at `maxOutput` bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newinflater.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk : inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted output, bytes consumed, and completion flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflatechunk.out"></a>`out` | `Word8Vector.vector` |  |
| <a name="fld-inflatechunk.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflatechunk.finished"></a>`finished` | `bool` |  |

### <a name="val-inflateinto"></a>`inflateInto`

```sml
val inflateInto : inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}
```

`inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit` in constant memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` asserts that `inf` ended cleanly on a verified Adler-32 trailer.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns total input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : Deflate.level -> deflater
```

`newDeflater level` allocates a streaming ZLIB encoder at compression effort `level`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted ZLIB bytes.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes DEFLATE, writes the 4-byte Adler-32 trailer, and seals `def`.

**Example** `let val d = newDeflater Deflate.Default val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "stream zlib")) val b = finishDeflate d in decompress (Word8Vector.concat [a, b]) = Byte.stringToBytes "stream zlib" end`

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns total input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/zlib\_sig.sml; do not edit.</sub>
