# signature PPMD

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **PPMD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compress/ppmd\_sig.sml](../../../../lib/compress/ppmd_sig.sml) |

## Synopsis

```sml
signature PPMD
structure Ppmd :> PPMD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ppmd`](../str/Ppmd.md) | Pure Standard ML Dmitry Shkarin PPMd Variant H (`PPMd7`, 7z Method `03 04 01`) context-modeling compression and bounded decompression (docs/plans/lib/7zip.md, M4). | [lib/compress/ppmd.sml](../../../../lib/compress/ppmd.sml) |

Pure Standard ML Dmitry Shkarin PPMd Variant H (`PPMd7`, 7z Method `03 04 01`)
context-modeling compression and bounded decompression.

Enforces both `maxMemBytes` (checked prior to allocating the PPMd7 arena)
and `maxOutput` (checked on every emitted symbol).

## Interface

<pre>
signature PPMD =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-params">params</a> = {
    <a href="#fld-params.order">order</a> : int,
    <a href="#fld-params.memsize">memSize</a> : int
  }
  val <a href="#val-defaultparams">defaultParams</a> : params
  val <a href="#val-defaultmaxmembytes">defaultMaxMemBytes</a> : int
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.params">params</a> : params,
    <a href="#fld-decode_options.expectedsize">expectedSize</a> : IntInf.int,
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.maxmembytes">maxMemBytes</a> : int option
  }
  val <a href="#val-encodeprops5">encodeProps5</a> : params -&gt; Word8Vector.vector
  val <a href="#val-decodeprops5">decodeProps5</a> : Word8Vector.vector -&gt; params
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : params * IntInf.int -&gt; decode_options
  val <a href="#val-compress7z">compress7z</a> : params -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress7z">decompress7z</a> : params * IntInf.int -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress7zwith">decompress7zWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-new7zinflater">new7zInflater</a> : decode_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-new7zdeflater">new7zDeflater</a> : params -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming PPMd7 decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming PPMd7 encoder state.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming PPMd7 codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-params"></a>`params`

```sml
type params = {
  order : int,
  memSize : int
}
```

PPMd7 parameters (`2 <= order <= 64`, `2048 <= memSize <= 2147483647`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.order"></a>`order` | `int` |  |
| <a name="fld-params.memsize"></a>`memSize` | `int` |  |

### <a name="val-defaultparams"></a>`defaultParams`

```sml
val defaultParams : params
```

Default PPMd7 parameters: `order = 6`, `memSize = 4194304` (4 MiB).

### <a name="val-defaultmaxmembytes"></a>`defaultMaxMemBytes`

```sml
val defaultMaxMemBytes : int
```

Default PPMd7 memory allocation cap (`67108864` \= 64 MiB) against crafted OOM headers.

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  params : params,
  expectedSize : IntInf.int,
  maxOutput : IntInf.int option,
  maxMemBytes : int option
}
```

Options for bounded PPMd7 decompression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.params"></a>`params` | `params` |  |
| <a name="fld-decode_options.expectedsize"></a>`expectedSize` | `IntInf.int` |  |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.maxmembytes"></a>`maxMemBytes` | `int option` |  |

### <a name="val-encodeprops5"></a>`encodeProps5`

```sml
val encodeProps5 : params -> Word8Vector.vector
```

`encodeProps5 p` encodes `{order, memSize}` into the 5-byte 7z PPMd property block `[order: u8][memSize: u32LE]`.

**Example** `decodeProps5 (encodeProps5 defaultParams) = defaultParams`

### <a name="val-decodeprops5"></a>`decodeProps5`

```sml
val decodeProps5 : Word8Vector.vector -> params
```

`decodeProps5 v` decodes a 5-byte 7z PPMd property block into [`params`](#type-params).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"PPMD-HEADER"` on invalid length, order, or memSize.

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : params * IntInf.int -> decode_options
```

`defaultDecodeOptions (p, expectedSize)` builds safe default PPMd7 decode options.

### <a name="val-compress7z"></a>`compress7z`

```sml
val compress7z : params -> Word8Vector.vector -> Word8Vector.vector
```

`compress7z p data` compresses `data` with PPMd Variant H (`PPMd7`) under parameters `p`.

**Example** `decompress7z (defaultParams, IntInf.fromInt 25) (compress7z defaultParams (Byte.stringToBytes "ppmd text ppmd text ppmd!")) = Byte.stringToBytes "ppmd text ppmd text ppmd!"`

### <a name="val-decompress7z"></a>`decompress7z`

```sml
val decompress7z : params * IntInf.int -> Word8Vector.vector -> Word8Vector.vector
```

`decompress7z (p, expectedSize) data` decompresses a PPMd7 stream under `defaultDecodeOptions (p, expectedSize)`.

### <a name="val-decompress7zwith"></a>`decompress7zWith`

```sml
val decompress7zWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompress7zWith opts data` decompresses a PPMd7 stream under explicit `opts`.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decompresses a PPMd7 stream under explicit `opts`.

### <a name="val-new7zinflater"></a>`new7zInflater`

```sml
val new7zInflater : decode_options -> inflater
```

`new7zInflater opts` allocates a bounded streaming PPMd7 decoder, checking `maxMemBytes` BEFORE allocation.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` feeds compressed slice `sl` into `inf`, returning newly decoded bytes, consumed count, and completion flag.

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

`finishInflate inf` asserts that `inf` emitted exactly `expectedSize` bytes.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-new7zdeflater"></a>`new7zDeflater`

```sml
val new7zDeflater : params -> deflater
```

`new7zDeflater p` allocates a streaming PPMd7 encoder under parameters `p`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def`.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes the PPMd7 range coder and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/ppmd\_sig.sml; do not edit.</sub>
