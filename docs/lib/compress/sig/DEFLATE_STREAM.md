# signature DEFLATE_STREAM

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **DEFLATE_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compress/deflate\_stream\_sig.sml](../../../../lib/compress/deflate_stream_sig.sml) |

## Synopsis

```sml
signature DEFLATE_STREAM
structure DeflateStream :> DEFLATE_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DeflateStream`](../str/DeflateStream.md) | Constant-memory streaming RFC 1951 DEFLATE compression and decompression, plus opt-in PKWARE Enhanced Deflate (Deflate64, ZIP Method 9) decode. | [lib/compress/deflate\_stream.sml](../../../../lib/compress/deflate_stream.sml) |

Constant-memory streaming RFC 1951 DEFLATE compression and decompression,
with opt-in PKWARE Enhanced Deflate (Deflate64, ZIP Method 9) decompression.

Maintains a fixed 32 KiB (or 64 KiB for Deflate64) circular sliding window
with 1-byte chunk invariance and exact consumed-byte reporting at stream end
so framed formats such as ZIP Data Descriptors can locate trailing metadata
without seeking.

## Interface

<pre>
signature DEFLATE_STREAM =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-inflate_options">inflate_options</a> = {
    <a href="#fld-inflate_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-inflate_options.deflate64">deflate64</a> : bool
  }
  val <a href="#val-defaultinflateoptions">defaultInflateOptions</a> : inflate_options
  val <a href="#val-newinflater">newInflater</a> : inflate_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-decompressdeflate64slice">decompressDeflate64Slice</a> :
    IntInf.int option -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompressdeflate64slice.data">data</a> : Word8Vector.vector, <a href="#fld-decompressdeflate64slice.consumed">consumed</a> : int}
  val <a href="#val-newdeflater">newDeflater</a> : Deflate.level -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-flushdeflate">flushDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming inflate state with a 32 KiB (or 64 KiB for Deflate64) window.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming deflate state with a 32 KiB sliding history and hash chain.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-inflate_options"></a>`inflate_options`

```sml
type inflate_options = {
  maxOutput : IntInf.int option,
  deflate64 : bool
}
```

Options for creating a streaming inflater.

`maxOutput` bounds total decompressed output bytes (`SOME n` or `NONE` for
unbounded). `deflate64` enables PKWARE Enhanced Deflate (64 KiB window,
distance codes 30-31, and 16-bit extra length on symbol 285) when `true`,
or enforces strict RFC 1951 when `false`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflate_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-inflate_options.deflate64"></a>`deflate64` | `bool` |  |

### <a name="val-defaultinflateoptions"></a>`defaultInflateOptions`

```sml
val defaultInflateOptions : inflate_options
```

Default inflate options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)` and `deflate64 = false`.

**Example** `not (#deflate64 defaultInflateOptions)`

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : inflate_options -> inflater
```

`newInflater opts` allocates a fresh streaming inflater configured by `opts`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"INVALID-LIMIT"` if `maxOutput` is negative.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` feeds slice `sl` into `inf`, returning emitted output, exact bytes consumed from `sl`, and whether the final block completed.

When `finished` is `true`, `consumed` stops at the exact byte boundary
immediately following the final end-of-block symbol, leaving any trailing
framed bytes (such as a ZIP Data Descriptor or GZIP trailer) unconsumed.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed bitstreams or `"OUTPUT-LIMIT"`.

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

`inflateInto (inf, sl, emit)` inflates `sl` while streaming output slices directly to `emit`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed bitstreams or `"OUTPUT-LIMIT"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` asserts that `inf` reached the end of its final block.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"TRUNCATED"` if `inf` is not finished.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns total input/output byte counts and completion status of `inf`.

### <a name="val-decompressdeflate64slice"></a>`decompressDeflate64Slice`

```sml
val decompressDeflate64Slice :
  IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressDeflate64Slice maxOut sl` inflates one PKWARE Deflate64 (Method 9) stream from `sl`, returning `{data, consumed}`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed streams or `"OUTPUT-LIMIT"`.

**Example** `#data (decompressDeflate64Slice (SOME (IntInf.fromInt 64)) (Word8VectorSlice.full (Deflate.compress Deflate.Default (Byte.stringToBytes "hello")))) = Byte.stringToBytes "hello"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressdeflate64slice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressdeflate64slice.consumed"></a>`consumed` | `int` |  |

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : Deflate.level -> deflater
```

`newDeflater level` allocates a fresh streaming RFC 1951 deflater at effort `level`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns any completed compressed output bytes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"DEFLATE-FINISHED"` if called after [`finishDeflate`](#val-finishdeflate).

### <a name="val-flushdeflate"></a>`flushDeflate`

```sml
val flushDeflate : deflater -> Word8Vector.vector
```

`flushDeflate def` flushes all buffered input as byte-aligned non-final RFC 1951 blocks.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"DEFLATE-FINISHED"` if called after [`finishDeflate`](#val-finishdeflate).

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` emits the final RFC 1951 block (`bfinal = 1`), byte-aligns, and seals `def`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"DEFLATE-FINISHED"` if already finished.

**Example** `let val d = newDeflater Deflate.Default val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "hello stream")) val b = finishDeflate d in Deflate.decompress (Word8Vector.concat [a, b]) = Byte.stringToBytes "hello stream" end`

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns total input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/deflate\_stream\_sig.sml; do not edit.</sub>
