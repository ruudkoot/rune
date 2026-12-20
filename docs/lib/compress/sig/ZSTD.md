# signature ZSTD

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **ZSTD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/compress/zstd\_sig.sml](../../../../lib/compress/zstd_sig.sml) |

## Synopsis

```sml
signature ZSTD
structure Zstd :> ZSTD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Zstd`](../str/Zstd.md) | RFC 8878 Zstandard (`.zst` and ZIP Method 93) compression and bounded decompression. | [lib/compress/zstd.sml](../../../../lib/compress/zstd.sml) |

RFC 8878 Zstandard (`.zst` and ZIP Method 93) compression and bounded
decompression.

Implements the complete RFC 8878 frame and block specification: Zstandard
magic `0xFD2FB528`, skippable frames (`0x184D2A50..0x184D2A5F`), Raw/RLE/
Compressed blocks, 1- and 4-stream canonical Huffman and treeless literals,
FSE/tANS sequence tables (predefined, RLE, FSE-compressed, repeat modes),
repeat offsets, 32-bit XXH64 content checksums, concatenated multi-frame
decoding, and pre-allocation window &amp; output caps against Zstd bombs.

## Interface

<pre>
signature ZSTD =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-frame_header">frame_header</a> = {
    <a href="#fld-frame_header.windowsize">windowSize</a> : IntInf.int,
    <a href="#fld-frame_header.contentsize">contentSize</a> : IntInf.int option,
    <a href="#fld-frame_header.dictid">dictId</a> : Word32.word option,
    <a href="#fld-frame_header.haschecksum">hasChecksum</a> : bool,
    <a href="#fld-frame_header.singlesegment">singleSegment</a> : bool
  }
  val <a href="#val-defaultmaxwindowbytes">defaultMaxWindowBytes</a> : IntInf.int
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.level">level</a> : Deflate.level,
    <a href="#fld-encode_options.checksum">checksum</a> : bool,
    <a href="#fld-encode_options.windowlog">windowLog</a> : int
  }
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.maxwindowbytes">maxWindowBytes</a> : IntInf.int option,
    <a href="#fld-decode_options.multiframe">multiFrame</a> : bool
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-iszstd">isZstd</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-inspectheader">inspectHeader</a> : Word8Vector.vector -&gt; frame_header option
  val <a href="#val-compress">compress</a> : Deflate.level -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-compresswith">compressWith</a> : encode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressslice">decompressSlice</a> :
    decode_options -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompressslice.data">data</a> : Word8Vector.vector, <a href="#fld-decompressslice.consumed">consumed</a> : int}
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

Mutable streaming Zstandard decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming Zstandard encoder state.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming Zstandard codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-frame_header"></a>`frame_header`

```sml
type frame_header = {
  windowSize : IntInf.int,
  contentSize : IntInf.int option,
  dictId : Word32.word option,
  hasChecksum : bool,
  singleSegment : bool
}
```

Parsed RFC 8878 Zstandard frame header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frame_header.windowsize"></a>`windowSize` | `IntInf.int` |  |
| <a name="fld-frame_header.contentsize"></a>`contentSize` | `IntInf.int option` |  |
| <a name="fld-frame_header.dictid"></a>`dictId` | `Word32.word option` |  |
| <a name="fld-frame_header.haschecksum"></a>`hasChecksum` | `bool` |  |
| <a name="fld-frame_header.singlesegment"></a>`singleSegment` | `bool` |  |

### <a name="val-defaultmaxwindowbytes"></a>`defaultMaxWindowBytes`

```sml
val defaultMaxWindowBytes : IntInf.int
```

Default window allocation cap (`134217728` \= 128 MiB, per RFC 8878 section 3.1.1.1.2).

**Example** `defaultMaxWindowBytes = IntInf.fromInt 134217728`

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  level : Deflate.level,
  checksum : bool,
  windowLog : int
}
```

Encoding options for Zstandard compression.

`level` selects compression effort (`Store` emits raw/RLE blocks;
`Fast`/`Default`/`Best` run hash-chain LZ77 with repeat offsets, Huffman
literals, and FSE sequences). `checksum` enables the 4-byte XXH64 content
checksum trailer (default `true`). `windowLog` selects window size
`2^windowLog` (`10..22`, default `18` \= 256 KiB).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.level"></a>`level` | `Deflate.level` |  |
| <a name="fld-encode_options.checksum"></a>`checksum` | `bool` |  |
| <a name="fld-encode_options.windowlog"></a>`windowLog` | `int` |  |

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encode options: `level = Deflate.Default`, `checksum = true`, `windowLog = 18` (256 KiB).

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  maxOutput : IntInf.int option,
  maxWindowBytes : IntInf.int option,
  multiFrame : bool
}
```

Decompression options for Zstandard decoding.

`maxOutput` caps total decoded output bytes; `maxWindowBytes` caps window
buffer allocation prior to decoding; `multiFrame` selects whether
concatenated frames and skippable frames are consumed (`true` for `.zst`
files, `false` to stop after one frame for ZIP Method 93 Data Descriptors).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.maxwindowbytes"></a>`maxWindowBytes` | `IntInf.int option` |  |
| <a name="fld-decode_options.multiframe"></a>`multiFrame` | `bool` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default decode options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)`, `maxWindowBytes = SOME defaultMaxWindowBytes`, `multiFrame = true`.

### <a name="val-iszstd"></a>`isZstd`

```sml
val isZstd : Word8Vector.vector -> bool
```

`isZstd data` is `true` when `data` begins with Zstandard magic `0xFD2FB528` or a skippable frame magic `0x184D2A50..0x184D2A5F`.

**Example** `isZstd (compress Deflate.Default (Byte.stringToBytes "hello zstd"))`

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> frame_header option
```

`inspectHeader data` parses the leading Zstandard frame header, or `NONE` if not a valid Zstandard frame header.

### <a name="val-compress"></a>`compress`

```sml
val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
```

`compress level data` compresses `data` into a single RFC 8878 Zstandard frame with XXH64 checksum and exact content size.

**Example** `decompress (compress Deflate.Default (Byte.stringToBytes "zstd zstd zstd")) = Byte.stringToBytes "zstd zstd zstd"`

### <a name="val-compresswith"></a>`compressWith`

```sml
val compressWith : encode_options -> Word8Vector.vector -> Word8Vector.vector
```

`compressWith opts data` compresses `data` according to `opts`.

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` decodes a single- or multi-frame Zstandard buffer under [`defaultDecodeOptions`](#val-defaultdecodeoptions).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, `"ZSTD-WINDOW-LIMIT"`,
`"ZSTD-DICT"`, `"ZSTD-CHECKSUM"`, `"OUTPUT-LIMIT"`, or corrupt blocks/FSE/Huffman.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decodes Zstandard `data` according to `opts`.

### <a name="val-decompressslice"></a>`decompressSlice`

```sml
val decompressSlice :
  decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressSlice opts sl` decodes one Zstandard frame from `sl` (skipping any leading skippable frames), returning `{data, consumed}`.

Stops cleanly at the exact end of the frame (after its optional 4-byte
XXH64 checksum) for ZIP Method 93 Data Descriptors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressslice.consumed"></a>`consumed` | `int` |  |

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a streaming Zstandard decoder configured by `opts`.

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

`finishInflate inf` verifies frame completion and trailing XXH64 checksum.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : encode_options -> deflater
```

`newDeflater opts` allocates a streaming Zstandard encoder emitting \<= 128 KiB blocks.

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns completed compressed blocks.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` emits the final block (`Last_Block = 1`), writes the optional XXH64 checksum, and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/zstd\_sig.sml; do not edit.</sub>
