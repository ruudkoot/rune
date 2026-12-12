# signature XZ

[Compression](../README.md) &rsaquo; Compression &rsaquo; **XZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/compress/xz\_sig.sml](../../../../lib/compress/xz_sig.sml) |

## Synopsis

```sml
signature XZ
structure Xz :> XZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Xz`](../str/Xz.md) | Pure Standard ML XZ File Format v1.1.0 encoder and bounded streaming decoder composing [`Lzma2`](../str/Lzma2.md), [`Bcj`](../str/Bcj.md), [`Crc32`](../str/Crc32.md), [`Crc64`](../str/Crc64.md), and `Sha256`. | [lib/compress/xz.sml](../../../../lib/compress/xz.sml) |

XZ File Format v1.1.0 compression and bounded streaming decompression.

Composes [`Lzma2`](../str/Lzma2.md), [`Bcj`](../str/Bcj.md), [`Crc32`](../str/Crc32.md), [`Crc64`](../str/Crc64.md), and [`Sha256`](../../digest/str/Sha256.md), supporting
single-stream and concatenated multi-stream `.xz` files, all four XZ
integrity check types (`None`, [`Crc32`](../str/Crc32.md), [`Crc64`](../str/Crc64.md), [`Sha256`](../../digest/str/Sha256.md)), chained filter
pipelines (up to 4 filters: BCJ/Delta + LZMA2), Stream Padding, strict Index
verification, and pre-allocation `maxDictSize` \+ `maxOutput` bomb caps.

## Interface

<pre>
signature XZ =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  datatype <a href="#type-check">check</a> =
      <a href="#con-checknone">CheckNone</a>
    | <a href="#con-checkcrc32">CheckCrc32</a>
    | <a href="#con-checkcrc64">CheckCrc64</a>
    | <a href="#con-checksha256">CheckSha256</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.lzma2">lzma2</a> : Lzma2.encode_options,
    <a href="#fld-encode_options.filters">filters</a> : Bcj.filter list,
    <a href="#fld-encode_options.check">check</a> : check,
    <a href="#fld-encode_options.blocksize">blockSize</a> : int option
  }
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.maxdictsize">maxDictSize</a> : int option,
    <a href="#fld-decode_options.verifycheck">verifyCheck</a> : bool,
    <a href="#fld-decode_options.concatenated">concatenated</a> : bool
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-isxz">isXz</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-compress">compress</a> : encode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-newinflater">newInflater</a> : decode_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : encode_options -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable constant-memory streaming XZ decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable constant-memory streaming XZ encoder state.

### <a name="type-check"></a>`check`

```sml
datatype check =
    CheckNone
  | CheckCrc32
  | CheckCrc64
  | CheckSha256
```

XZ integrity check type (`Stream Flags` byte 1, bits 0..3).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-checknone"></a>`CheckNone` |  | 0x00 |
| <a name="con-checkcrc32"></a>`CheckCrc32` |  | 0x01 |
| <a name="con-checkcrc64"></a>`CheckCrc64` |  | 0x04, default matching `xz` |
| <a name="con-checksha256"></a>`CheckSha256` |  | 0x0A |

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming XZ codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  lzma2 : Lzma2.encode_options,
  filters : Bcj.filter list,
  check : check,
  blockSize : int option
}
```

Options for XZ compression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.lzma2"></a>`lzma2` | `Lzma2.encode_options` |  |
| <a name="fld-encode_options.filters"></a>`filters` | `Bcj.filter list` |  |
| <a name="fld-encode_options.check"></a>`check` | `check` |  |
| <a name="fld-encode_options.blocksize"></a>`blockSize` | `int option` |  |

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default XZ encode options: [`Lzma2.defaultEncodeOptions`](../sig/LZMA2.md#val-defaultencodeoptions), no pre-filters, [`CheckCrc64`](#con-checkcrc64), single block (`NONE`).

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  maxOutput : IntInf.int option,
  maxDictSize : int option,
  verifyCheck : bool,
  concatenated : bool
}
```

Options for bounded XZ decompression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.maxdictsize"></a>`maxDictSize` | `int option` |  |
| <a name="fld-decode_options.verifycheck"></a>`verifyCheck` | `bool` |  |
| <a name="fld-decode_options.concatenated"></a>`concatenated` | `bool` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default XZ decode options (`maxOutput = defaultMaxOutput`, `maxDictSize = defaultMaxDictSize`, verified, concatenated).

### <a name="val-isxz"></a>`isXz`

```sml
val isXz : Word8Vector.vector -> bool
```

`isXz data` is `true` iff `data` starts with the 6-byte XZ magic `FD 37 7A 58 5A 00`.

**Example** `isXz (compress defaultEncodeOptions (Byte.stringToBytes "hello xz"))`

### <a name="val-compress"></a>`compress`

```sml
val compress : encode_options -> Word8Vector.vector -> Word8Vector.vector
```

`compress opts data` encodes `data` into a complete XZ v1.1.0 stream.

**Example** `decompress (compress defaultEncodeOptions (Byte.stringToBytes "hello xz world!")) = Byte.stringToBytes "hello xz world!"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` decodes an XZ stream under [`defaultDecodeOptions`](#val-defaultdecodeoptions).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, `"XZ-CHECK"`, `"XZ-INDEX"`, or truncated streams.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decodes an XZ stream under explicit `opts`.

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a constant-memory streaming XZ decoder configured by `opts`.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag.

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

`inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` verifies that `inf` ended cleanly after a verified Stream Footer and optional 4-byte Stream Padding.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : encode_options -> deflater
```

`newDeflater opts` allocates a streaming XZ encoder configured by `opts`.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns emitted XZ bytes.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes the final Block, writes the Check, Index, and Stream Footer, and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/xz\_sig.sml; do not edit.</sub>
