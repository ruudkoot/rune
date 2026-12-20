# signature PACK_BITS

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **PACK_BITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/compress/packbits\_sig.sml](../../../../lib/compress/packbits_sig.sml) |

## Synopsis

```sml
signature PACK_BITS
structure PackBits :> PACK_BITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PackBits`](../str/PackBits.md) | TIFF 6.0 PackBits and PDF RunLengthDecode run-length codec. | [lib/compress/packbits.sml](../../../../lib/compress/packbits.sml) |

TIFF PackBits and PDF RunLengthDecode byte-oriented run-length codec.

Supports TIFF 6.0 PackBits (Tag 32773, where header byte 128 is a no-op)
and PDF RunLengthDecode (ISO 32000-2 section 7.4.5, where header byte 128
is End-Of-Data), with bounded output against decompression bombs.

## Interface

<pre>
signature PACK_BITS =
sig
  val <a href="#val-compress">compress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-compresspdfrunlength">compressPdfRunLength</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresspdfrunlength">decompressPdfRunLength</a> : Word8Vector.vector -&gt; Word8Vector.vector
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.totalin">totalIn</a> : IntInf.int,
    <a href="#fld-stats.totalout">totalOut</a> : IntInf.int,
    <a href="#fld-stats.finished">finished</a> : bool
  }
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.eodon128">eodOn128</a> : bool,
    <a href="#fld-decode_options.maxoutput">maxOutput</a> : IntInf.int option
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  type <a href="#type-inflater">inflater</a>
  type <a href="#type-deflater">deflater</a>
  val <a href="#val-decompresswith">decompressWith</a> : {<a href="#fld-decompresswith.eodon128">eodOn128</a> : bool, <a href="#fld-decompresswith.maxoutput">maxOutput</a> : int option}
                       -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressbounded">decompressBounded</a> : decode_options -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-newinflater">newInflater</a> : decode_options -&gt; inflater
  val <a href="#val-inflatechunk">inflateChunk</a> :
    inflater * Word8VectorSlice.slice -&gt; {<a href="#fld-inflatechunk.out">out</a> : Word8Vector.vector, <a href="#fld-inflatechunk.consumed">consumed</a> : int, <a href="#fld-inflatechunk.finished">finished</a> : bool}
  val <a href="#val-inflateinto">inflateInto</a> :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -&gt; unit) -&gt; {<a href="#fld-inflateinto.consumed">consumed</a> : int, <a href="#fld-inflateinto.finished">finished</a> : bool}
  val <a href="#val-finishinflate">finishInflate</a> : inflater -&gt; unit
  val <a href="#val-inflaterstats">inflaterStats</a> : inflater -&gt; stats
  val <a href="#val-newdeflater">newDeflater</a> : {<a href="#fld-newdeflater.eodon128">eodOn128</a> : bool} -&gt; deflater
  val <a href="#val-deflatechunk">deflateChunk</a> : deflater * Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-finishdeflate">finishDeflate</a> : deflater -&gt; Word8Vector.vector
  val <a href="#val-deflaterstats">deflaterStats</a> : deflater -&gt; stats
end
</pre>

### <a name="val-compress"></a>`compress`

```sml
val compress : Word8Vector.vector -> Word8Vector.vector
```

`compress data` encodes `data` in TIFF PackBits format without a trailing 0x80 byte.

**Example** `decompress (compress (Byte.stringToBytes "AAAABBC")) = Byte.stringToBytes "AAAABBC"`

### <a name="val-compresspdfrunlength"></a>`compressPdfRunLength`

```sml
val compressPdfRunLength : Word8Vector.vector -> Word8Vector.vector
```

`compressPdfRunLength data` encodes `data` for PDF RunLengthDecode with a trailing 0x80 EOD byte.

**Example** `decompressPdfRunLength (compressPdfRunLength (Byte.stringToBytes "hello")) = Byte.stringToBytes "hello"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` decodes a TIFF PackBits stream using [`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput).

Treats header byte 128 (0x80) as a no-op per TIFF 6.0 section 9.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on truncated input or if output exceeds
[`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput) bytes (`"OUTPUT-LIMIT"`).

### <a name="val-decompresspdfrunlength"></a>`decompressPdfRunLength`

```sml
val decompressPdfRunLength : Word8Vector.vector -> Word8Vector.vector
```

`decompressPdfRunLength data` decodes a PDF RunLengthDecode stream using [`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput).

Stops decoding at the first header byte 128 (0x80) per ISO 32000-2 section 7.4.5.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on truncated input or if output exceeds
[`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput) bytes (`"OUTPUT-LIMIT"`).

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  totalIn : IntInf.int,
  totalOut : IntInf.int,
  finished : bool
}
```

Byte counters and completion status of a streaming PackBits codec.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.totalin"></a>`totalIn` | `IntInf.int` |  |
| <a name="fld-stats.totalout"></a>`totalOut` | `IntInf.int` |  |
| <a name="fld-stats.finished"></a>`finished` | `bool` |  |

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  eodOn128 : bool,
  maxOutput : IntInf.int option
}
```

Bounded decompression options for PackBits/RunLength streams (`IntInf.int option` limit).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.eodon128"></a>`eodOn128` | `bool` |  |
| <a name="fld-decode_options.maxoutput"></a>`maxOutput` | `IntInf.int option` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default PackBits decode options: `eodOn128 = false` and `maxOutput = SOME Deflate.defaultMaxOutput`.

### <a name="type-inflater"></a>`inflater`

```sml
type inflater
```

Mutable streaming PackBits decoder state.

### <a name="type-deflater"></a>`deflater`

```sml
type deflater
```

Mutable streaming PackBits encoder state.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : {eodOn128 : bool, maxOutput : int option}
                     -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith {eodOn128, maxOutput} data` decodes PackBits data with explicit EOD and size controls.

When `eodOn128` is `true`, header byte 128 stops decoding (PDF mode); when
`false`, header byte 128 is skipped as a no-op (TIFF mode). Pass
`SOME n` in `maxOutput` to bound output to `n` bytes or `NONE` for
unbounded output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on negative `maxOutput` (`"INVALID-LIMIT"`),
truncated runs (`"TRUNCATED"`), or exceeded `maxOutput` (`"OUTPUT-LIMIT"`).

**Example** `decompressWith {eodOn128 = true, maxOutput = SOME 16} (Word8Vector.fromList [0wxFE, 0wx41, 0wx80, 0wx00, 0wx42]) = Byte.stringToBytes "AAA"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompresswith.eodon128"></a>`eodOn128` | `bool` |  |
| <a name="fld-decompresswith.maxoutput"></a>`maxOutput` | `int option` |  |

### <a name="val-decompressbounded"></a>`decompressBounded`

```sml
val decompressBounded : decode_options -> Word8Vector.vector -> Word8Vector.vector
```

`decompressBounded opts data` decodes PackBits data bounded by `IntInf.int option` `maxOutput`.

### <a name="val-newinflater"></a>`newInflater`

```sml
val newInflater : decode_options -> inflater
```

`newInflater opts` allocates a constant-memory streaming PackBits decoder.

### <a name="val-inflatechunk"></a>`inflateChunk`

```sml
val inflateChunk :
  inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}
```

`inflateChunk (inf, sl)` decodes PackBits slice `sl`, returning output, consumed bytes, and completion status.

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

`finishInflate inf` verifies no incomplete PackBits run remains at EOF.

### <a name="val-inflaterstats"></a>`inflaterStats`

```sml
val inflaterStats : inflater -> stats
```

`inflaterStats inf` returns input/output byte counts and completion status of `inf`.

### <a name="val-newdeflater"></a>`newDeflater`

```sml
val newDeflater : {eodOn128 : bool} -> deflater
```

`newDeflater {eodOn128}` allocates a streaming PackBits encoder (emitting trailing `0x80` if `eodOn128`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newdeflater.eodon128"></a>`eodOn128` | `bool` |  |

### <a name="val-deflatechunk"></a>`deflateChunk`

```sml
val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector
```

`deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns PackBits bytes.

### <a name="val-finishdeflate"></a>`finishDeflate`

```sml
val finishDeflate : deflater -> Word8Vector.vector
```

`finishDeflate def` flushes any trailing EOD marker (`0x80` if configured) and seals `def`.

### <a name="val-deflaterstats"></a>`deflaterStats`

```sml
val deflaterStats : deflater -> stats
```

`deflaterStats def` returns input/output byte counts and completion status of `def`.

---

<sub>Generated by runedoc from lib/compress/packbits\_sig.sml; do not edit.</sub>
