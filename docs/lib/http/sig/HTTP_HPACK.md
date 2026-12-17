# signature HTTP_HPACK

[HTTP](../README.md) &rsaquo; Protocols &rsaquo; **HTTP_HPACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_hpack\_sig.sml](../../../../lib/http/http_hpack_sig.sml) |

## Synopsis

```sml
signature HTTP_HPACK
structure HttpHpack :> HTTP_HPACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpHpack`](../str/HttpHpack.md) | HttpHpack: Complete RFC 7541 HPACK encoder/decoder with 61-entry static table, bounded dynamic table, and verified 257-symbol Appendix B Huffman codec (docs/plans/lib/http.md, M6). | [lib/http/http\_hpack.sml](../../../../lib/http/http_hpack.sml) |

Complete RFC 7541 HPACK header compression (61-entry static table, dynamic
FIFO table with size updates, 257-symbol Huffman codec, never-indexed
sensitive fields, and header-bomb caps).

## Contents

[Shared RFC 7541 Section 5.1 &amp; 5.2 Primitives (also reused by QPACK)](#shared-rfc-7541-section-51--52-primitives-also-reused-by-qpack) &middot;
[HPACK Encoder &amp; Decoder](#hpack-encoder--decoder)

## Interface

<pre>
signature HTTP_HPACK =
sig
  type <a href="#type-header_field">header_field</a> = {<a href="#fld-header_field.name">name</a> : string, <a href="#fld-header_field.value">value</a> : string, <a href="#fld-header_field.sensitive">sensitive</a> : bool}
  type <a href="#type-encoder">encoder</a>
  type <a href="#type-decoder">decoder</a>
  val <a href="#val-pushprefixint">pushPrefixInt</a> : ByteBuf.t * int * Word8.word * int -&gt; unit
  val <a href="#val-decodeprefixint">decodePrefixInt</a> : Word8Vector.vector * int * int -&gt; int * int
  val <a href="#val-huffmanencode">huffmanEncode</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-huffmandecode">huffmanDecode</a> : {<a href="#fld-huffmandecode.maxout">maxOut</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-newencoder">newEncoder</a> : {<a href="#fld-newencoder.maxtablesize">maxTableSize</a> : int, <a href="#fld-newencoder.usehuffman">useHuffman</a> : bool} -&gt; encoder
  val <a href="#val-setencodermaxtablesize">setEncoderMaxTableSize</a> : encoder * int -&gt; unit
  val <a href="#val-encode">encode</a> : encoder * header_field list -&gt; Word8Vector.vector
  val <a href="#val-newdecoder">newDecoder</a> : HttpLimits.limits -&gt; decoder
  val <a href="#val-setdecodermaxtablesize">setDecoderMaxTableSize</a> : decoder * int -&gt; unit
  val <a href="#val-decode">decode</a> : decoder * Word8Vector.vector -&gt; (string * string) list
end
</pre>

### <a name="type-header_field"></a>`header_field`

```sml
type header_field = {name : string, value : string, sensitive : bool}
```

A single HTTP/2 or HTTP/3 header field pair (including pseudo-headers).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_field.name"></a>`name` | `string` |  |
| <a name="fld-header_field.value"></a>`value` | `string` |  |
| <a name="fld-header_field.sensitive"></a>`sensitive` | `bool` |  |

### <a name="type-encoder"></a>`encoder`

```sml
type encoder
```

Mutable RFC 7541 HPACK encoder with dynamic table state.

### <a name="type-decoder"></a>`decoder`

```sml
type decoder
```

Mutable RFC 7541 HPACK decoder with dynamic table state and bomb caps.

## Shared RFC 7541 Section 5.1 &amp; 5.2 Primitives (also reused by QPACK)

### <a name="val-pushprefixint"></a>`pushPrefixInt`

```sml
val pushPrefixInt : ByteBuf.t * int * Word8.word * int -> unit
```

`pushPrefixInt (buf, prefixBits, firstByteMask, value)` encodes non-negative integer `value` with `prefixBits` in `1..8` per RFC 7541 section 5.1.

### <a name="val-decodeprefixint"></a>`decodePrefixInt`

```sml
val decodePrefixInt : Word8Vector.vector * int * int -> int * int
```

`decodePrefixInt (v, off, prefixBits)` decodes an RFC 7541 prefix integer at `off`, returning `(value, nextOffset)`.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`HpackError`) on truncation or overflow.

### <a name="val-huffmanencode"></a>`huffmanEncode`

```sml
val huffmanEncode : Word8Vector.vector -> Word8Vector.vector
```

`huffmanEncode bytes` encodes `bytes` with the RFC 7541 Appendix B 257-symbol canonical Huffman table.

**Example** `Hex.fromBytes (Byte.bytesToString (HttpHpack.huffmanEncode (Byte.stringToBytes "www.example.com"))) = "f1e3c2e5f23a6ba0ab90f4ff"`

### <a name="val-huffmandecode"></a>`huffmanDecode`

```sml
val huffmanDecode : {maxOut : int} -> Word8Vector.vector -> Word8Vector.vector
```

`huffmanDecode {maxOut} bytes` decodes RFC 7541 Appendix B Huffman-coded bytes enforcing strict EOS/padding rules and `maxOut` cap.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`HpackError` or `LimitExceeded`) on invalid padding, EOS symbol, or cap breach.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huffmandecode.maxout"></a>`maxOut` | `int` |  |

## HPACK Encoder &amp; Decoder

### <a name="val-newencoder"></a>`newEncoder`

```sml
val newEncoder : {maxTableSize : int, useHuffman : bool} -> encoder
```

`newEncoder {maxTableSize, useHuffman}` creates a stateful HPACK encoder bounded by `maxTableSize`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newencoder.maxtablesize"></a>`maxTableSize` | `int` |  |
| <a name="fld-newencoder.usehuffman"></a>`useHuffman` | `bool` |  |

### <a name="val-setencodermaxtablesize"></a>`setEncoderMaxTableSize`

```sml
val setEncoderMaxTableSize : encoder * int -> unit
```

`setEncoderMaxTableSize (enc, newMax)` updates the peer-advertised dynamic table cap (emitting a size-update instruction on the next [`encode`](#val-encode)).

### <a name="val-encode"></a>`encode`

```sml
val encode : encoder * header_field list -> Word8Vector.vector
```

`encode (enc, fields)` encodes `fields` into an HPACK header block fragment.

### <a name="val-newdecoder"></a>`newDecoder`

```sml
val newDecoder : HttpLimits.limits -> decoder
```

`newDecoder limits` creates a stateful HPACK decoder enforcing `maxHpackTableSize`, `maxHeaderCount`, and `maxHeaderBytes`.

### <a name="val-setdecodermaxtablesize"></a>`setDecoderMaxTableSize`

```sml
val setDecoderMaxTableSize : decoder * int -> unit
```

`setDecoderMaxTableSize (dec, newMax)` updates the upper bound allowed for peer dynamic table size updates.

### <a name="val-decode"></a>`decode`

```sml
val decode : decoder * Word8Vector.vector -> (string * string) list
```

`decode (dec, block)` decodes an HPACK header block fragment into `(name, value)` pairs.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`HpackError` or `LimitExceeded`) on invalid indices, illegal size updates, or header-bomb breaches.

## See also

[`HTTP2`](../sig/HTTP2.md), [`HTTP_QPACK`](../sig/HTTP_QPACK.md), [`HTTP_LIMITS`](../sig/HTTP_LIMITS.md)

---

<sub>Generated by runedoc from lib/http/http\_hpack\_sig.sml; do not edit.</sub>
