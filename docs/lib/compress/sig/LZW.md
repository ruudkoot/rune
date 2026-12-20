# signature LZW

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **LZW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compress/lzw\_sig.sml](../../../../lib/compress/lzw_sig.sml) |

## Synopsis

```sml
signature LZW
structure Lzw :> LZW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lzw`](../str/Lzw.md) | MSB-first 9..12-bit variable-width LZW codec (TIFF 6.0 Tag 5 and PDF LZWDecode), plus Unix [`compress`](#val-compress) `.Z`. | [lib/compress/lzw.sml](../../../../lib/compress/lzw.sml) |

MSB-first 9..12-bit variable-width LZW codec for TIFF and PDF streams,
plus Unix [`compress`](#val-compress) `.Z` decompression/compression.

Implements TIFF 6.0 (Tag 5) and PDF LZWDecode (ISO 32000-2 section 7.4.4)
with configurable `earlyChange` width transitions, Clear (256), EOI (257),
KwKwK handling, constant-memory streaming encode/decode, and bounded output
against decompression bombs.

## Contents

[Unix \`compress\` \`.Z\` (\`1F 9D\` LSB-First 9..16-Bit LZW)](#unix-compress-z-1f-9d-lsb-first-916-bit-lzw)

## Interface

<pre>
signature LZW =
sig
  type <a href="#type-options">options</a> = {<a href="#fld-options.earlychange">earlyChange</a> : bool, <a href="#fld-options.maxoutput">maxOutput</a> : int option}
  type <a href="#type-decode_options">decode_options</a> = {<a href="#fld-decode_options.earlychange">earlyChange</a> : bool, <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option}
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-compress">compress</a> : {<a href="#fld-compress.earlychange">earlyChange</a> : bool} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-newinflater">newInflater</a> : decode_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : {<a href="#fld-newdeflater.earlychange">earlyChange</a> : bool} -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
  val <a href="#val-isunixcompress">isUnixCompress</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-compressunix">compressUnix</a> : {<a href="#fld-compressunix.maxbits">maxBits</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressunix">decompressUnix</a> : {<a href="#fld-decompressunix.maxoutput">maxOutput</a> : IntInf.int option} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

### <a name="type-options"></a>`options`

```sml
type options = {earlyChange : bool, maxOutput : int option}
```

Decompression options for MSB-first LZW streams (legacy `int option` limit).

`earlyChange` selects whether bit widths increase one code early (`true`
for TIFF 6.0 and PDF default `/EarlyChange 1`, `false` for PDF
`/EarlyChange 0`). `maxOutput` caps decoded output bytes (`SOME n`) or
disables the cap (`NONE`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.earlychange"></a>`earlyChange` | `bool` |  |
| <a name="fld-options.maxoutput"></a>`maxOutput` | `int option` |  |

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {earlyChange : bool, maxOutput : IntInf.int option}
```

Decompression options with `IntInf.int option` output bound.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.earlychange"></a>`earlyChange` | `bool` |  |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming LZW codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable constant-memory streaming MSB-first LZW decoder.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable constant-memory streaming MSB-first LZW encoder.

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default LZW options: `earlyChange = true` and `maxOutput = SOME Deflate.defaultMaxOutput`.

**Example** `#earlyChange defaultOptions andalso #maxOutput defaultOptions = SOME Deflate.defaultMaxOutput`

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default bounded LZW decode options using `IntInf.int option` output limit.

### <a name="val-compress"></a>`compress`

```sml
val compress : {earlyChange : bool} -> Word8Vector.vector -> Word8Vector.vector
```

`compress {earlyChange} data` encodes `data` as an MSB-first 9..12-bit LZW stream.

Emits a leading Clear code (256), clears the dictionary when full, and
terminates with EOI (257).

**Example** `decompress defaultOptions (compress {earlyChange = true} (Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT")) = Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compress.earlychange"></a>`earlyChange` | `bool` |  |

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : options -> Word8Vector.vector -> Word8Vector.vector
```

`decompress opts data` decodes an MSB-first 9..12-bit LZW stream under `opts`.

Tolerates streams ending cleanly without a trailing EOI code as well as
explicit EOI and multiple Clear codes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on negative `maxOutput` (`"INVALID-LIMIT"`),
invalid codes (`"LZW-CODE"`), or exceeded `maxOutput` (`"OUTPUT-LIMIT"`).

**Example** `decompress {earlyChange = false, maxOutput = SOME 64} (compress {earlyChange = false} (Byte.stringToBytes "ABABABABAB")) = Byte.stringToBytes "ABABABABAB"`

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith opts data` decodes an MSB-first 9..12-bit LZW stream under `IntInf.int option` output bound.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on negative `maxOutput` (`"INVALID-LIMIT"`),
invalid codes (`"LZW-CODE"`), or exceeded `maxOutput` (`"OUTPUT-LIMIT"`).

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a constant-memory streaming MSB-first LZW decoder.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"INVALID-LIMIT"` if `maxOutput` is negative.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted output, consumed bytes, and EOI status.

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

`finishInflate inf` marks the streaming LZW decoder complete.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns total input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : {earlyChange : bool} -> deflater
```

`newDeflater {earlyChange}` allocates a constant-memory streaming MSB-first LZW encoder.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newdeflater.earlychange"></a>`earlyChange` | `bool` |  |

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted LZW bytes.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes the pending symbol, writes EOI, byte-aligns, and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns total input/output byte counts and completion status of `def`.

## Unix \`compress\` \`.Z\` (\`1F 9D\` LSB-First 9..16-Bit LZW)

### <a name="val-isunixcompress"></a>`isUnixCompress`

```sml
val isUnixCompress : Word8Vector.vector -> bool
```

`isUnixCompress data` is `true` iff `data` begins with Unix [`compress`](#val-compress) `.Z` magic `1F 9D`.

### <a name="val-compressunix"></a>`compressUnix`

```sml
val compressUnix : {maxBits : int} -> Word8Vector.vector -> Word8Vector.vector
```

`compressUnix {maxBits} data` encodes `data` in Unix [`compress`](#val-compress) `.Z` (`1F 9D` LSB-first 9..16-bit block-mode LZW) format.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"LZW-PARAM"` if `maxBits < 9` or `maxBits > 16`.

**Example** `decompressUnix {maxOutput = SOME (IntInf.fromInt 1024)} (compressUnix {maxBits = 16} (Byte.stringToBytes "unix compress .Z unix compress .Z")) = Byte.stringToBytes "unix compress .Z unix compress .Z"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compressunix.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-decompressunix"></a>`decompressUnix`

```sml
val decompressUnix : {maxOutput : IntInf.int option} -> Word8Vector.vector -> Word8Vector.vector
```

`decompressUnix {maxOutput} data` decodes a Unix [`compress`](#val-compress) `.Z` (`1F 9D`) stream bounded by `maxOutput`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers (`"LZW-HEADER"`),
invalid codes (`"LZW-CODE"`), negative limit (`"INVALID-LIMIT"`), or
`"OUTPUT-LIMIT"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressunix.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

---

<sub>Generated by runedoc from lib/compress/lzw\_sig.sml; do not edit.</sub>
