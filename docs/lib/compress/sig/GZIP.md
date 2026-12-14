# signature GZIP

[Compression](../README.md) &rsaquo; Compression &rsaquo; **GZIP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/compress/gzip\_sig.sml](../../../../lib/compress/gzip_sig.sml) |

## Synopsis

```sml
signature GZIP
structure Gzip : GZIP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gzip`](../str/Gzip.md) | RFC 1952 GZIP single-member and multi-member compression and decompression. | [lib/compress/gzip.sml](../../../../lib/compress/gzip.sml) |

RFC 1952 GZIP single-member and multi-member stream compression and decoding.

Supports all RFC 1952 header flags (`FTEXT`, `FHCRC`, `FEXTRA`, `FNAME`,
`FCOMMENT`), deterministic header defaults (`mtime = 0`, `os = 255`),
IEEE 802.3 CRC-32 and `ISIZE mod 2^32` trailer verification, and bounded
output across concatenated multi-member streams.

## Interface

<pre>
signature GZIP =
sig
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.mtime">mtime</a> : Word32.word,
    <a href="#fld-header.os">os</a> : Word8.word,
    <a href="#fld-header.filename">filename</a> : string option,
    <a href="#fld-header.comment">comment</a> : string option,
    <a href="#fld-header.extra">extra</a> : Word8Vector.vector option
  }
  val <a href="#val-defaultheader">defaultHeader</a> : header
  val <a href="#val-isgzip">isGzip</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-compress">compress</a> : Deflate.level -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-compresswithheader">compressWithHeader</a> : Deflate.level * header -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithlimit">decompressWithLimit</a> : int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithheader">decompressWithHeader</a> :
    int option -&gt; Word8Vector.vector -&gt; {<a href="#fld-decompresswithheader.header">header</a> : header, <a href="#fld-decompresswithheader.data">data</a> : Word8Vector.vector}
end
</pre>

### <a name="type-header"></a>`header`

```sml
type header = {
  mtime : Word32.word,
  os : Word8.word,
  filename : string option,
  comment : string option,
  extra : Word8Vector.vector option
}
```

RFC 1952 GZIP member header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.mtime"></a>`mtime` | `Word32.word` |  |
| <a name="fld-header.os"></a>`os` | `Word8.word` |  |
| <a name="fld-header.filename"></a>`filename` | `string option` |  |
| <a name="fld-header.comment"></a>`comment` | `string option` |  |
| <a name="fld-header.extra"></a>`extra` | `Word8Vector.vector option` |  |

### <a name="val-defaultheader"></a>`defaultHeader`

```sml
val defaultHeader : header
```

Deterministic default header: `mtime = 0w0`, `os = 0w255` (unknown).

**Example** `#mtime defaultHeader = 0w0 andalso #os defaultHeader = 0w255`

### <a name="val-isgzip"></a>`isGzip`

```sml
val isGzip : Word8Vector.vector -> bool
```

`isGzip data` is `true` when `data` begins with magic bytes 0x1F 0x8B.

**Example** `isGzip (compress Deflate.Default (Byte.stringToBytes "svg"))`

### <a name="val-compress"></a>`compress`

```sml
val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector
```

`compress level data` compresses `data` as a deterministic GZIP member.

Uses [`defaultHeader`](#val-defaultheader) so repeated calls on identical input produce
byte-for-byte identical output.

**Example** `decompress (compress Deflate.Default (Byte.stringToBytes "hello gzip")) = Byte.stringToBytes "hello gzip"`

### <a name="val-compresswithheader"></a>`compressWithHeader`

```sml
val compressWithHeader : Deflate.level * header -> Word8Vector.vector -> Word8Vector.vector
```

`compressWithHeader (level, hdr) data` compresses `data` with header `hdr`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) if `extra` exceeds 65535 bytes or if
`filename` or `comment` contains a NUL byte.

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` inflates a single-member or multi-member GZIP stream.

Uses [`Deflate.defaultMaxOutput`](../sig/DEFLATE.md#val-defaultmaxoutput) across the full concatenated output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, corrupt DEFLATE data,
output cap exceeded, CRC-32 mismatch, or ISIZE mismatch.

### <a name="val-decompresswithlimit"></a>`decompressWithLimit`

```sml
val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWithLimit maxOut data` inflates GZIP data capped at `maxOut`.

Pass `SOME n` to bound total output across all members to `n` bytes or
`NONE` for unbounded output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, `"OUTPUT-LIMIT"`,
corrupt DEFLATE data, CRC-32 mismatch, or ISIZE mismatch.

### <a name="val-decompresswithheader"></a>`decompressWithHeader`

```sml
val decompressWithHeader :
  int option -> Word8Vector.vector -> {header : header, data : Word8Vector.vector}
```

`decompressWithHeader maxOut data` inflates GZIP data returning first header and payload.

Handles single-member and concatenated multi-member streams while
enforcing `maxOut` across the combined output.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid headers, `"OUTPUT-LIMIT"`,
corrupt DEFLATE data, CRC-32 mismatch, or ISIZE mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompresswithheader.header"></a>`header` | `header` |  |
| <a name="fld-decompresswithheader.data"></a>`data` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/compress/gzip\_sig.sml; do not edit.</sub>
