# signature LZ4

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **LZ4**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compress/lz4\_sig.sml](../../../../lib/compress/lz4_sig.sml) |

## Synopsis

```sml
signature LZ4
structure Lz4 :> LZ4
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lz4`](../str/Lz4.md) | Pure Standard ML LZ4 Frame Format v1.6.4 and raw block encoder and bounded streaming decoder over `Xxh32` (`lib/checksum`). | [lib/compress/lz4.sml](../../../../lib/compress/lz4.sml) |

Pure Standard ML LZ4 Frame Format v1.6.4 (`.lz4` and `.tar.lz4`) and raw
LZ4 block compression and bounded streaming decompression.

Supports independent and dependent (linked 64 KiB history) blocks up to
4 MiB, XXH32 header/block/content checksums, optional 64-bit content size,
skippable frames (`0x184D2A50..0x184D2A5F`), concatenated multi-frame `.lz4`
streams, and `maxBlockSize` \+ `maxOutput` bomb caps.

## Interface

<pre>
signature LZ4 =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  datatype <a href="#type-block_max_size">block_max_size</a> =
      <a href="#con-block64k">Block64K</a>
    | <a href="#con-block256k">Block256K</a>
    | <a href="#con-block1m">Block1M</a>
    | <a href="#con-block4m">Block4M</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.blockmaxsize">blockMaxSize</a> : block_max_size,
    <a href="#fld-encode_options.blockindependent">blockIndependent</a> : bool,
    <a href="#fld-encode_options.blockchecksum">blockChecksum</a> : bool,
    <a href="#fld-encode_options.contentchecksum">contentChecksum</a> : bool
  }
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.maxblocksize">maxBlockSize</a> : int option,
    <a href="#fld-decode_options.verifychecksums">verifyChecksums</a> : bool
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-islz4">isLz4</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-compressblock">compressBlock</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressblock">decompressBlock</a> : {<a href="#fld-decompressblock.data">data</a> : Word8Vector.vector, <a href="#fld-decompressblock.maxoutput">maxOutput</a> : int option} -&gt; Word8Vector.vector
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

Mutable constant-memory streaming LZ4 Frame decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable constant-memory streaming LZ4 Frame encoder state.

### <a name="type-block_max_size"></a>`block_max_size`

```sml
datatype block_max_size =
    Block64K
  | Block256K
  | Block1M
  | Block4M
```

LZ4 Frame maximum block size selector (`BD` bits 4..6).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-block64k"></a>`Block64K` |  |  |
| <a name="con-block256k"></a>`Block256K` |  |  |
| <a name="con-block1m"></a>`Block1M` |  |  |
| <a name="con-block4m"></a>`Block4M` |  |  |

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming LZ4 codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  blockMaxSize : block_max_size,
  blockIndependent : bool,
  blockChecksum : bool,
  contentChecksum : bool
}
```

Options for LZ4 Frame compression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.blockmaxsize"></a>`blockMaxSize` | `block_max_size` |  |
| <a name="fld-encode_options.blockindependent"></a>`blockIndependent` | `bool` |  |
| <a name="fld-encode_options.blockchecksum"></a>`blockChecksum` | `bool` |  |
| <a name="fld-encode_options.contentchecksum"></a>`contentChecksum` | `bool` |  |

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default LZ4 Frame encode options: [`Block4M`](#con-block4m), independent blocks, `contentChecksum = true`.

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  maxOutput : IntInf.int option,
  maxBlockSize : int option,
  verifyChecksums : bool
}
```

Options for bounded LZ4 Frame decompression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.maxblocksize"></a>`maxBlockSize` | `int option` |  |
| <a name="fld-decode_options.verifychecksums"></a>`verifyChecksums` | `bool` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default LZ4 Frame decode options: `maxOutput = SOME Deflate.defaultMaxOutput`, `maxBlockSize = SOME 4194304`, `verifyChecksums = true`.

### <a name="val-islz4"></a>`isLz4`

```sml
val isLz4 : Word8Vector.vector -> bool
```

`isLz4 data` is `true` iff `data` starts with LZ4 Frame magic `04 22 4D 18` or a skippable frame magic.

**Example** `isLz4 (compress defaultEncodeOptions (Byte.stringToBytes "hello lz4"))`

### <a name="val-compressblock"></a>`compressBlock`

```sml
val compressBlock : Word8Vector.vector -> Word8Vector.vector
```

`compressBlock data` encodes `data` as a single raw LZ4 block (no frame header).

### <a name="val-decompressblock"></a>`decompressBlock`

```sml
val decompressBlock : {data : Word8Vector.vector, maxOutput : int option} -> Word8Vector.vector
```

`decompressBlock {data, maxOutput}` decodes a single raw LZ4 block bounded by `maxOutput`.

**Example** `decompressBlock {data = compressBlock (Byte.stringToBytes "lz4 block lz4 block"), maxOutput = SOME 64} = Byte.stringToBytes "lz4 block lz4 block"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressblock.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressblock.maxoutput"></a>`maxOutput` | `int option` |  |

### <a name="val-compress"></a>`compress`

```sml
val compress : encode_options -> Word8Vector.vector -> Word8Vector.vector
```

`compress opts data` compresses `data` into a complete LZ4 Frame v1.6.4 stream.

**Example** `decompress (compress defaultEncodeOptions (Byte.stringToBytes "hello lz4 frame!")) = Byte.stringToBytes "hello lz4 frame!"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` decodes a single- or multi-frame LZ4 stream under [`defaultDecodeOptions`](#val-defaultdecodeoptions).

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decodes an LZ4 stream under explicit `opts`.

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a constant-memory streaming LZ4 Frame decoder.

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

`finishInflate inf` verifies that `inf` ended cleanly on a verified LZ4 frame EndMark + optional content checksum.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion flag of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : encode_options -> deflater
```

`newDeflater opts` allocates a constant-memory streaming LZ4 Frame encoder.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed LZ4 blocks.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes any partial block, emits EndMark + optional XXH32 content checksum, and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion flag of `def`.

---

<sub>Generated by runedoc from lib/compress/lz4\_sig.sml; do not edit.</sub>
