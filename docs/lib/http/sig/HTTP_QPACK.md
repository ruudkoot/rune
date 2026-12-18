# signature HTTP_QPACK

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_QPACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_qpack\_sig.sml](../../../../lib/http/http_qpack_sig.sml) |

## Synopsis

```sml
signature HTTP_QPACK
structure HttpQpack :> HTTP_QPACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpQpack`](../str/HttpQpack.md) | HttpQpack: Complete RFC 9204 QPACK encoder/decoder with 99-entry Appendix A static table, dynamic table, encoder/decoder stream codecs, and Huffman coding (docs/plans/lib/http.md, M7). | [lib/http/http\_qpack.sml](../../../../lib/http/http_qpack.sml) |

Complete RFC 9204 QPACK header compression for HTTP/3: 99-entry Appendix A
static table, dynamic FIFO table with Required Insert Count / Delta Base,
encoder and decoder stream instructions, RFC 7541 Huffman coding, and
bounded blocked-stream support.

## Interface

<pre>
signature HTTP_QPACK =
sig
  datatype <a href="#type-decode_result">decode_result</a> =
      <a href="#con-decoded">Decoded</a> of (string * string) list
    | <a href="#con-blocked">Blocked</a> of {<a href="#fld-blocked.requiredinsertcount">requiredInsertCount</a> : int}
  type <a href="#type-encoder">encoder</a>
  type <a href="#type-decoder">decoder</a>
  val <a href="#val-newencoder">newEncoder</a> : {<a href="#fld-newencoder.maxtablecapacity">maxTableCapacity</a> : int, <a href="#fld-newencoder.maxblockedstreams">maxBlockedStreams</a> : int, <a href="#fld-newencoder.usehuffman">useHuffman</a> : bool} -&gt; encoder
  val <a href="#val-setencodercapacity">setEncoderCapacity</a> : encoder * int -&gt; unit
  val <a href="#val-encodefieldsection">encodeFieldSection</a> : encoder * {<a href="#fld-encodefieldsection.streamid">streamId</a> : IntInf.int, <a href="#fld-encodefieldsection.fields">fields</a> : HttpHpack.header_field list} -&gt; Word8Vector.vector
  val <a href="#val-takeencoderstream">takeEncoderStream</a> : encoder -&gt; Word8Vector.vector
  val <a href="#val-feeddecoderstream">feedDecoderStream</a> : encoder * Word8Vector.vector -&gt; unit
  val <a href="#val-newdecoder">newDecoder</a> : HttpLimits.limits -&gt; decoder
  val <a href="#val-feedencoderstream">feedEncoderStream</a> : decoder * Word8Vector.vector -&gt; unit
  val <a href="#val-decodefieldsection">decodeFieldSection</a> : decoder * {<a href="#fld-decodefieldsection.streamid">streamId</a> : IntInf.int, <a href="#fld-decodefieldsection.block">block</a> : Word8Vector.vector} -&gt; decode_result
  val <a href="#val-takedecoderstream">takeDecoderStream</a> : decoder -&gt; Word8Vector.vector
  val <a href="#val-decoderinsertcount">decoderInsertCount</a> : decoder -&gt; int
end
</pre>

### <a name="type-decode_result"></a>`decode_result`

```sml
datatype decode_result =
    Decoded of (string * string) list
  | Blocked of {requiredInsertCount : int}
```

Outcome of decoding a QPACK-encoded field section (RFC 9204 section 4.5).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-decoded"></a>`Decoded` | `(string * string) list` |  |
| <a name="con-blocked"></a>`Blocked` | `{requiredInsertCount : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-blocked.requiredinsertcount"></a>`requiredInsertCount` | `int` |  |

### <a name="type-encoder"></a>`encoder`

```sml
type encoder
```

Mutable RFC 9204 QPACK encoder state.

### <a name="type-decoder"></a>`decoder`

```sml
type decoder
```

Mutable RFC 9204 QPACK decoder state.

### <a name="val-newencoder"></a>`newEncoder`

```sml
val newEncoder : {maxTableCapacity : int, maxBlockedStreams : int, useHuffman : bool} -> encoder
```

`newEncoder {maxTableCapacity, maxBlockedStreams, useHuffman}` creates a QPACK encoder.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newencoder.maxtablecapacity"></a>`maxTableCapacity` | `int` |  |
| <a name="fld-newencoder.maxblockedstreams"></a>`maxBlockedStreams` | `int` |  |
| <a name="fld-newencoder.usehuffman"></a>`useHuffman` | `bool` |  |

### <a name="val-setencodercapacity"></a>`setEncoderCapacity`

```sml
val setEncoderCapacity : encoder * int -> unit
```

`setEncoderCapacity (enc, cap)` updates the encoder dynamic table capacity and queues a `Set Dynamic Table Capacity` encoder-stream instruction.

### <a name="val-encodefieldsection"></a>`encodeFieldSection`

```sml
val encodeFieldSection : encoder * {streamId : IntInf.int, fields : HttpHpack.header_field list} -> Word8Vector.vector
```

`encodeFieldSection (enc, {streamId, fields})` encodes `fields` into a QPACK field section, queuing any dynamic table instructions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodefieldsection.streamid"></a>`streamId` | `IntInf.int` |  |
| <a name="fld-encodefieldsection.fields"></a>`fields` | `HttpHpack.header_field list` |  |

### <a name="val-takeencoderstream"></a>`takeEncoderStream`

```sml
val takeEncoderStream : encoder -> Word8Vector.vector
```

`takeEncoderStream enc` drains queued QPACK encoder-stream instruction bytes (stream type `0x02`).

### <a name="val-feeddecoderstream"></a>`feedDecoderStream`

```sml
val feedDecoderStream : encoder * Word8Vector.vector -> unit
```

`feedDecoderStream (enc, bytes)` processes incoming QPACK decoder-stream acknowledgments and cancellations (stream type `0x03`).

### <a name="val-newdecoder"></a>`newDecoder`

```sml
val newDecoder : HttpLimits.limits -> decoder
```

`newDecoder limits` creates a QPACK decoder enforcing `maxQpackTableSize`, `maxQpackBlockedStreams`, `maxHeaderCount`, and `maxHeaderBytes`.

### <a name="val-feedencoderstream"></a>`feedEncoderStream`

```sml
val feedEncoderStream : decoder * Word8Vector.vector -> unit
```

`feedEncoderStream (dec, bytes)` processes incoming QPACK encoder-stream instructions (stream type `0x02`), updating the dynamic table and insert count.

### <a name="val-decodefieldsection"></a>`decodeFieldSection`

```sml
val decodeFieldSection : decoder * {streamId : IntInf.int, block : Word8Vector.vector} -> decode_result
```

`decodeFieldSection (dec, {streamId, block})` decodes a QPACK field section into `Decoded pairs` or `Blocked {requiredInsertCount}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodefieldsection.streamid"></a>`streamId` | `IntInf.int` |  |
| <a name="fld-decodefieldsection.block"></a>`block` | `Word8Vector.vector` |  |

### <a name="val-takedecoderstream"></a>`takeDecoderStream`

```sml
val takeDecoderStream : decoder -> Word8Vector.vector
```

`takeDecoderStream dec` drains queued QPACK decoder-stream instruction bytes (stream type `0x03`).

### <a name="val-decoderinsertcount"></a>`decoderInsertCount`

```sml
val decoderInsertCount : decoder -> int
```

`decoderInsertCount dec` returns the total number of dynamic table insertions processed by `dec`.

## See also

[`HTTP3`](../sig/HTTP3.md), [`HTTP_HPACK`](../sig/HTTP_HPACK.md), [`HTTP_LIMITS`](../sig/HTTP_LIMITS.md)

---

<sub>Generated by runedoc from lib/http/http\_qpack\_sig.sml; do not edit.</sub>
