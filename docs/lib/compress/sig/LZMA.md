# signature LZMA

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **LZMA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/compress/lzma\_sig.sml](../../../../lib/compress/lzma_sig.sml) |

## Synopsis

```sml
signature LZMA
structure Lzma :> LZMA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lzma`](../str/Lzma.md) | LZMA1 compression and bounded decompression for raw streams, standalone `.lzma` (`LZMA_Alone`), 7z Method `03 01 01`, and PKWARE APPNOTE section 5.8 ZIP Method 14, built over internal `LzmaCore` (docs/plans/lib/7zip.md, M2). | [lib/compress/lzma.sml](../../../../lib/compress/lzma.sml) |

LZMA1 compression and bounded decompression for raw streams, standalone
`.lzma` (`LZMA_Alone`), and PKWARE APPNOTE section 5.8 ZIP Method 14.

Enforces both `maxDictSize` (checked prior to dictionary allocation) and
`maxOutput` (checked during every literal and match copy) against LZMA
decompression and allocation bombs.

## Contents

[Standalone \`.lzma\` (LZMA\_Alone, 13-byte header)](#standalone-lzma-lzmaalone-13-byte-header) &middot;
[ZIP Method 14 (4-byte ZIP LZMA header + 5-byte props + stream)](#zip-method-14-4-byte-zip-lzma-header--5-byte-props--stream) &middot;
[Raw LZMA1 &amp; Streaming Codecs](#raw-lzma1--streaming-codecs)

## Interface

<pre>
signature LZMA =
sig
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-props">props</a> = {
    <a href="#fld-props.lc">lc</a> : int,
    <a href="#fld-props.lp">lp</a> : int,
    <a href="#fld-props.pb">pb</a> : int,
    <a href="#fld-props.dictsize">dictSize</a> : int
  }
  val <a href="#val-defaultprops">defaultProps</a> : props
  val <a href="#val-defaultmaxdictsize">defaultMaxDictSize</a> : int
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.props">props</a> : props,
    <a href="#fld-encode_options.level">level</a> : Deflate.level,
    <a href="#fld-encode_options.writeendmarker">writeEndMarker</a> : bool
  }
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option,
    <a href="#fld-decode_options.maxdictsize">maxDictSize</a> : int option,
    <a href="#fld-decode_options.uncompressedsize">uncompressedSize</a> : IntInf.int option
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-encodepropsbyte">encodePropsByte</a> : {<a href="#fld-encodepropsbyte.lc">lc</a> : int, <a href="#fld-encodepropsbyte.lp">lp</a> : int, <a href="#fld-encodepropsbyte.pb">pb</a> : int} -&gt; Word8.word
  val <a href="#val-decodepropsbyte">decodePropsByte</a> : Word8.word -&gt; {<a href="#fld-decodepropsbyte.lc">lc</a> : int, <a href="#fld-decodepropsbyte.lp">lp</a> : int, <a href="#fld-decodepropsbyte.pb">pb</a> : int}
  val <a href="#val-encodeprops5">encodeProps5</a> : props -&gt; Word8Vector.vector
  val <a href="#val-decodeprops5">decodeProps5</a> : Word8Vector.vector -&gt; props
  val <a href="#val-compressalone">compressAlone</a> : encode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressalone">decompressAlone</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressalonewith">decompressAloneWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-compresszip">compressZip</a> : encode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresszipslice">decompressZipSlice</a> :
    decode_options -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompresszipslice.data">data</a> : Word8Vector.vector, <a href="#fld-decompresszipslice.consumed">consumed</a> : int}
  val <a href="#val-compressraw">compressRaw</a> : encode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressrawslice">decompressRawSlice</a> :
    props * decode_options -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompressrawslice.data">data</a> : Word8Vector.vector, <a href="#fld-decompressrawslice.consumed">consumed</a> : int}
  val <a href="#val-newzipinflater">newZipInflater</a> : decode_options -&gt; inflater
  val <a href="#val-newaloneinflater">newAloneInflater</a> : decode_options -&gt; inflater
  val <a href="#val-newrawinflater">newRawInflater</a> : props * decode_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newzipdeflater">newZipDeflater</a> : encode_options -&gt; deflater
  val <a href="#val-newalonedeflater">newAloneDeflater</a> : encode_options -&gt; deflater
  val <a href="#val-newrawdeflater">newRawDeflater</a> : encode_options -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming LZMA1 decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming LZMA1 encoder state.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming LZMA1 codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-props"></a>`props`

```sml
type props = {
  lc : int,
  lp : int,
  pb : int,
  dictSize : int
}
```

LZMA1 model parameters (`0 <= lc <= 8`, `0 <= lp <= 4`, `0 <= pb <= 4`, `dictSize >= 4096`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-props.lc"></a>`lc` | `int` |  |
| <a name="fld-props.lp"></a>`lp` | `int` |  |
| <a name="fld-props.pb"></a>`pb` | `int` |  |
| <a name="fld-props.dictsize"></a>`dictSize` | `int` |  |

### <a name="val-defaultprops"></a>`defaultProps`

```sml
val defaultProps : props
```

Default LZMA1 parameters: `lc = 3`, `lp = 0`, `pb = 2`, `dictSize = 1048576` (1 MiB).

**Example** `#lc defaultProps = 3 andalso #lp defaultProps = 0 andalso #pb defaultProps = 2`

### <a name="val-defaultmaxdictsize"></a>`defaultMaxDictSize`

```sml
val defaultMaxDictSize : int
```

Default dictionary allocation cap (`67108864` \= 64 MiB) against crafted LZMA header OOM bombs.

**Example** `defaultMaxDictSize = 67108864`

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  props : props,
  level : Deflate.level,
  writeEndMarker : bool
}
```

Compression options for LZMA1 encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.props"></a>`props` | `props` |  |
| <a name="fld-encode_options.level"></a>`level` | `Deflate.level` |  |
| <a name="fld-encode_options.writeendmarker"></a>`writeEndMarker` | `bool` |  |

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encode options: [`defaultProps`](#val-defaultprops), [`Deflate.Default`](../sig/DEFLATE.md#con-default), `writeEndMarker = true`.

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  maxOutput : IntInf.int option,
  maxDictSize : int option,
  uncompressedSize : IntInf.int option
}
```

Decompression options for LZMA1 decoding.

`maxOutput` caps decoded output bytes; `maxDictSize` caps the allocated
sliding dictionary (`SOME n` or `NONE`); `uncompressedSize` specifies an
exact expected output length when the stream omits the EOPM marker (e.g.
ZIP Method 14 with General Purpose Bit Flag bit 1 = 0).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |
| <a name="fld-decode_options.maxdictsize"></a>`maxDictSize` | `int option` |  |
| <a name="fld-decode_options.uncompressedsize"></a>`uncompressedSize` | `IntInf.int option` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default decode options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)`, `maxDictSize = SOME defaultMaxDictSize`, `uncompressedSize = NONE`.

### <a name="val-encodepropsbyte"></a>`encodePropsByte`

```sml
val encodePropsByte : {lc : int, lp : int, pb : int} -> Word8.word
```

`encodePropsByte {lc, lp, pb}` packs `(lc, lp, pb)` into the 1-byte LZMA property code (`0..224`).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZMA-PARAM"` if parameters are out of range.

**Example** `encodePropsByte {lc = 3, lp = 0, pb = 2} = 0wx5D`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodepropsbyte.lc"></a>`lc` | `int` |  |
| <a name="fld-encodepropsbyte.lp"></a>`lp` | `int` |  |
| <a name="fld-encodepropsbyte.pb"></a>`pb` | `int` |  |

### <a name="val-decodepropsbyte"></a>`decodePropsByte`

```sml
val decodePropsByte : Word8.word -> {lc : int, lp : int, pb : int}
```

`decodePropsByte b` unpacks 1-byte LZMA property code `b` (`0..224`) into `{lc, lp, pb}`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZMA-HEADER"` if `b >= 225`.

**Example** `decodePropsByte 0wx5D = {lc = 3, lp = 0, pb = 2}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodepropsbyte.lc"></a>`lc` | `int` |  |
| <a name="fld-decodepropsbyte.lp"></a>`lp` | `int` |  |
| <a name="fld-decodepropsbyte.pb"></a>`pb` | `int` |  |

### <a name="val-encodeprops5"></a>`encodeProps5`

```sml
val encodeProps5 : props -> Word8Vector.vector
```

`encodeProps5 props` encodes `{lc, lp, pb, dictSize}` into the 5-byte 7z / `.lzma` property header.

### <a name="val-decodeprops5"></a>`decodeProps5`

```sml
val decodeProps5 : Word8Vector.vector -> props
```

`decodeProps5 v` decodes a 5-byte 7z / `.lzma` property header into [`props`](#type-props).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZMA-HEADER"` if length \<\> 5 or property byte \>= 225.

## Standalone \`.lzma\` (LZMA\_Alone, 13-byte header)

### <a name="val-compressalone"></a>`compressAlone`

```sml
val compressAlone : encode_options -> Word8Vector.vector -> Word8Vector.vector
```

`compressAlone opts data` encodes `data` into the standalone 13-byte-header `.lzma` format.

**Example** `decompressAlone (compressAlone defaultEncodeOptions (Byte.stringToBytes "lzma test test test")) = Byte.stringToBytes "lzma test test test"`

### <a name="val-decompressalone"></a>`decompressAlone`

```sml
val decompressAlone : Word8Vector.vector -> Word8Vector.vector
```

`decompressAlone data` decodes a standalone `.lzma` buffer under [`defaultDecodeOptions`](#val-defaultdecodeoptions).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on malformed headers, `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, or corrupt streams.

### <a name="val-decompressalonewith"></a>`decompressAloneWith`

```sml
val decompressAloneWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressAloneWith opts data` decodes a standalone `.lzma` buffer under `opts`.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decodes a standalone `.lzma` buffer under `opts`.

## ZIP Method 14 (4-byte ZIP LZMA header + 5-byte props + stream)

### <a name="val-compresszip"></a>`compressZip`

```sml
val compressZip : encode_options -> Word8Vector.vector -> Word8Vector.vector
```

`compressZip opts data` encodes `data` into PKWARE APPNOTE section 5.8 ZIP Method 14 format.

Emits the 4-byte ZIP LZMA header (`major=19, minor=0, propSize=5`), 5-byte
LZMA properties, and range-coded LZMA1 stream (with EOPM when `#writeEndMarker opts`).

**Example** `#data (decompressZipSlice defaultDecodeOptions (Word8VectorSlice.full (compressZip defaultEncodeOptions (Byte.stringToBytes "zip method 14")))) = Byte.stringToBytes "zip method 14"`

### <a name="val-decompresszipslice"></a>`decompressZipSlice`

```sml
val decompressZipSlice :
  decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressZipSlice opts sl` decodes one ZIP Method 14 stream from `sl`, returning `{data, consumed}`.

Handles both EOPM-terminated streams (bit 1 = 1) and known-size streams
(bit 1 = 0, passing `uncompressedSize = SOME n` in `opts`).

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid ZIP LZMA header (`"LZMA-HEADER"`),
`"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, or corrupt streams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompresszipslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompresszipslice.consumed"></a>`consumed` | `int` |  |

## Raw LZMA1 &amp; Streaming Codecs

### <a name="val-compressraw"></a>`compressRaw`

```sml
val compressRaw : encode_options -> Word8Vector.vector -> Word8Vector.vector
```

`compressRaw opts data` encodes `data` into a raw LZMA1 stream (no header).

### <a name="val-decompressrawslice"></a>`decompressRawSlice`

```sml
val decompressRawSlice :
  props * decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressRawSlice (props, opts) sl` decodes a raw LZMA1 stream given explicit `props`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressrawslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressrawslice.consumed"></a>`consumed` | `int` |  |

### <a name="val-newzipinflater"></a>`newZipInflater`

```sml
val newZipInflater : decode_options -> inflater
```

`newZipInflater opts` allocates a streaming decoder for ZIP Method 14 streams.

### <a name="val-newaloneinflater"></a>`newAloneInflater`

```sml
val newAloneInflater : decode_options -> inflater
```

`newAloneInflater opts` allocates a streaming decoder for standalone `.lzma` streams.

### <a name="val-newrawinflater"></a>`newRawInflater`

```sml
val newRawInflater : props * decode_options -> inflater
```

`newRawInflater (props, opts)` allocates a streaming decoder for raw LZMA1 streams.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes available output from `sl`, returning emitted bytes, bytes consumed, and completion flag.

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

`inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices to `emit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflateinto.consumed"></a>`consumed` | `int` |  |
| <a name="fld-inflateinto.finished"></a>`finished` | `bool` |  |

### <a name="val-finishinflate"></a>`finishInflate`

```sml
val finishInflate : inflater -> unit
```

`finishInflate inf` verifies that `inf` reached EOPM or exact expected `uncompressedSize`.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-newzipdeflater"></a>`newZipDeflater`

```sml
val newZipDeflater : encode_options -> deflater
```

`newZipDeflater opts` allocates a streaming ZIP Method 14 encoder.

### <a name="val-newalonedeflater"></a>`newAloneDeflater`

```sml
val newAloneDeflater : encode_options -> deflater
```

`newAloneDeflater opts` allocates a streaming standalone `.lzma` encoder (writes unknown-size header + EOPM).

### <a name="val-newrawdeflater"></a>`newRawDeflater`

```sml
val newRawDeflater : encode_options -> deflater
```

`newRawDeflater opts` allocates a streaming raw LZMA1 encoder (no container header, suitable for 7z Method `03 01 01`).

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted compressed bytes.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes the LZMA1 range coder (with EOPM if configured) and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/lzma\_sig.sml; do not edit.</sub>
