# signature DEFLATE

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **DEFLATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/compress/deflate\_sig.sml](../../../../lib/compress/deflate_sig.sml) |

## Synopsis

```sml
signature DEFLATE
structure Deflate :> DEFLATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Deflate`](../str/Deflate.md) | RFC 1951 DEFLATE compression and bounded decompression backed by `DeflateCore`. | [lib/compress/deflate.sml](../../../../lib/compress/deflate.sml) |

RFC 1951 raw DEFLATE compression and bounded decompression.

Supports stored (`00`), fixed Huffman (`01`), and dynamic Huffman (`10`)
blocks on both compression and decompression, with a default 256 MiB output
cap ([`defaultMaxOutput`](#val-defaultmaxoutput)) against decompression bombs.

## Interface

<pre>
signature DEFLATE =
sig
  datatype <a href="#type-level">level</a> = <a href="#con-store">Store</a> | <a href="#con-fast">Fast</a> | <a href="#con-default">Default</a> | <a href="#con-best">Best</a>
  exception <a href="#exn-compresserror">CompressError</a> of {<a href="#fld-compresserror.code">code</a> : string, <a href="#fld-compresserror.message">message</a> : string, <a href="#fld-compresserror.byteoffset">byteOffset</a> : int}
  val <a href="#val-defaultmaxoutput">defaultMaxOutput</a> : int
  val <a href="#val-compress">compress</a> : level -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompress">decompress</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswithlimit">decompressWithLimit</a> : int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompresswith">decompressWith</a> : IntInf.int option -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressslice">decompressSlice</a> :
    int option -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompressslice.data">data</a> : Word8Vector.vector, <a href="#fld-decompressslice.consumed">consumed</a> : int}
  val <a href="#val-decompressslicewith">decompressSliceWith</a> :
    IntInf.int option -&gt; Word8VectorSlice.slice -&gt; {<a href="#fld-decompressslicewith.data">data</a> : Word8Vector.vector, <a href="#fld-decompressslicewith.consumed">consumed</a> : int}
end
</pre>

### <a name="type-level"></a>`level`

```sml
datatype level = Store | Fast | Default | Best
```

Compression effort level trading speed against compressed size.

[`Store`](#con-store) emits uncompressed stored blocks; [`Fast`](#con-fast), [`Default`](#con-default), and [`Best`](#con-best)
run 32 KiB hash-chain LZ77 with length-limited canonical Huffman coding
and pick the smallest of stored, fixed, and dynamic per block.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-store"></a>`Store` |  |  |
| <a name="con-fast"></a>`Fast` |  |  |
| <a name="con-default"></a>`Default` |  |  |
| <a name="con-best"></a>`Best` |  |  |

### <a name="exn-compresserror"></a>`CompressError`

```sml
exception CompressError of {code : string, message : string, byteOffset : int}
```

Raised on malformed streams, checksum failures, or exceeded output caps.

`code` identifies the failure category (such as `"OUTPUT-LIMIT"`,
`"TRUNCATED"`, `"BAD-NLEN"`, `"INVALID-HUFFMAN"`, `"INVALID-DIST"`,
`"ZLIB-FDICT"`, or `"GZIP-CRC"`), `message` explains the cause, and
`byteOffset` locates the failing input byte.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compresserror.code"></a>`code` | `string` |  |
| <a name="fld-compresserror.message"></a>`message` | `string` |  |
| <a name="fld-compresserror.byteoffset"></a>`byteOffset` | `int` |  |

### <a name="val-defaultmaxoutput"></a>`defaultMaxOutput`

```sml
val defaultMaxOutput : int
```

Default decompression output cap (256 MiB, 268435456 bytes) against zip bombs.

**Example** `defaultMaxOutput = 268435456`

### <a name="val-compress"></a>`compress`

```sml
val compress : level -> Word8Vector.vector -> Word8Vector.vector
```

`compress level data` compresses `data` into an RFC 1951 DEFLATE stream.

**Example** `decompress (compress Default (Byte.stringToBytes "hello hello hello")) = Byte.stringToBytes "hello hello hello"`

### <a name="val-decompress"></a>`decompress`

```sml
val decompress : Word8Vector.vector -> Word8Vector.vector
```

`decompress data` inflates a DEFLATE stream using [`defaultMaxOutput`](#val-defaultmaxoutput).

**Raises** [`CompressError`](#exn-compresserror) if `data` is malformed, truncated, or exceeds
[`defaultMaxOutput`](#val-defaultmaxoutput) bytes.

**Example** `decompress (compress Store (Byte.stringToBytes "abc")) = Byte.stringToBytes "abc"`

### <a name="val-decompresswithlimit"></a>`decompressWithLimit`

```sml
val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWithLimit maxOut data` inflates `data` with output limit `maxOut`.

Pass `SOME n` to cap output at `n` bytes or `NONE` for unbounded output.

**Raises** [`CompressError`](#exn-compresserror) with code `"OUTPUT-LIMIT"` if output would exceed
`maxOut`, or on malformed or truncated input.

### <a name="val-decompresswith"></a>`decompressWith`

```sml
val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector
```

`decompressWith maxOut data` inflates `data` with [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) output limit `maxOut`.

**Raises** [`CompressError`](#exn-compresserror) with code `"OUTPUT-LIMIT"` if output would exceed
`maxOut`, `"INVALID-LIMIT"` if negative, or on malformed/truncated input.

### <a name="val-decompressslice"></a>`decompressSlice`

```sml
val decompressSlice :
  int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressSlice maxOut sl` inflates one DEFLATE stream from `sl`, returning `{data, consumed}`.

`consumed` is the exact number of input bytes consumed from `sl` up to
the byte boundary following the final block, enabling framed formats such
as ZLIB and GZIP to read trailers immediately after the payload.

**Raises** [`CompressError`](#exn-compresserror) with code `"OUTPUT-LIMIT"` if output would exceed
`maxOut`, or on malformed or truncated input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressslice.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressslice.consumed"></a>`consumed` | `int` |  |

### <a name="val-decompressslicewith"></a>`decompressSliceWith`

```sml
val decompressSliceWith :
  IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
```

`decompressSliceWith maxOut sl` inflates one DEFLATE stream from `sl` bounded by `IntInf.int option` `maxOut`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressslicewith.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-decompressslicewith.consumed"></a>`consumed` | `int` |  |

---

<sub>Generated by runedoc from lib/compress/deflate\_sig.sml; do not edit.</sub>
