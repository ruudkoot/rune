# signature ASN1_STREAM

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_stream\_sig.sml](../../../../lib/asn1/asn1_stream_sig.sml) |

## Synopsis

```sml
signature ASN1_STREAM
structure Asn1Stream :> ASN1_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Stream`](../str/Asn1Stream.md) |  | [lib/asn1/asn1\_stream.sml](../../../../lib/asn1/asn1_stream.sml) |

Constant-memory O(depth) streaming pull reader, pure 1-byte-chunk-invariant
push decoder, streaming RFC 7468 PEM frame reader, and symmetric streaming
TLV/CER writer for ITU-T X.690 BER, DER, and CER.

## Contents

[Pull reader constructors](#pull-reader-constructors) &middot;
[Pure incremental push decoder (1-byte chunk invariant)](#pure-incremental-push-decoder-1-byte-chunk-invariant) &middot;
[Symmetric streaming writer (DER, BER, CER 1000-octet chunking)](#symmetric-streaming-writer-der-ber-cer-1000-octet-chunking)

## Interface

<pre>
signature ASN1_STREAM =
sig
  datatype <a href="#type-length_form">length_form</a> =
      <a href="#con-definite">Definite</a> of int
    | <a href="#con-indefinite">Indefinite</a>
  datatype <a href="#type-event">event</a> =
      <a href="#con-startconstructed">StartConstructed</a> of {<a href="#fld-startconstructed.tag">tag</a> : Asn1Tag.tag, <a href="#fld-startconstructed.length">length</a> : length_form, <a href="#fld-startconstructed.span">span</a> : Asn1Pos.span}
    | <a href="#con-endconstructed">EndConstructed</a> of {<a href="#fld-endconstructed.tag">tag</a> : Asn1Tag.tag, <a href="#fld-endconstructed.span">span</a> : Asn1Pos.span}
    | <a href="#con-primitive">Primitive</a> of {<a href="#fld-primitive.tag">tag</a> : Asn1Tag.tag, <a href="#fld-primitive.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-primitive.span">span</a> : Asn1Pos.span}
    | <a href="#con-primitivechunk">PrimitiveChunk</a> of {<a href="#fld-primitivechunk.tag">tag</a> : Asn1Tag.tag, <a href="#fld-primitivechunk.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-primitivechunk.final">final</a> : bool, <a href="#fld-primitivechunk.span">span</a> : Asn1Pos.span}
    | <a href="#con-pemstart">PemStart</a> of {<a href="#fld-pemstart.label">label</a> : string, <a href="#fld-pemstart.headers">headers</a> : (string * string) list, <a href="#fld-pemstart.span">span</a> : Asn1Pos.span}
    | <a href="#con-pemend">PemEnd</a> of {<a href="#fld-pemend.label">label</a> : string, <a href="#fld-pemend.span">span</a> : Asn1Pos.span}
  type <a href="#type-reader">reader</a>
  type <a href="#type-push_decoder">push_decoder</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-frombytes">fromBytes</a> : Asn1Config.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : Asn1Config.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : Asn1Config.config -&gt; (unit -&gt; Word8Vector.vector option) -&gt; reader
  val <a href="#val-frompemstream">fromPemStream</a> : Asn1Config.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; event option
  val <a href="#val-fold">fold</a> : (event * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-pushdecoder">pushDecoder</a> : Asn1Config.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; event list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; event list
  val <a href="#val-writertosink">writerToSink</a> : Asn1Config.config -&gt; (Word8Vector.vector -&gt; unit) -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : Asn1Config.config -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-length_form"></a>`length_form`

```sml
datatype length_form =
    Definite of int
  | Indefinite
```

Length encoding form recorded on each TLV header event.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-definite"></a>`Definite` | `int` |  |
| <a name="con-indefinite"></a>`Indefinite` |  |  |

### <a name="type-event"></a>`event`

```sml
datatype event =
    StartConstructed of {tag : Asn1Tag.tag, length : length_form, span : Asn1Pos.span}
  | EndConstructed of {tag : Asn1Tag.tag, span : Asn1Pos.span}
  | Primitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector, span : Asn1Pos.span}
  | PrimitiveChunk of {tag : Asn1Tag.tag, bytes : Word8Vector.vector, final : bool, span : Asn1Pos.span}
  | PemStart of {label : string, headers : (string * string) list, span : Asn1Pos.span}
  | PemEnd of {label : string, span : Asn1Pos.span}
```

A streaming X.690 TLV or PEM framing event.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-startconstructed"></a>`StartConstructed` | `{tag : Asn1Tag.tag, length : length_form, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startconstructed.tag"></a>`tag` | `Asn1Tag.tag` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startconstructed.length"></a>`length` | `length_form` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startconstructed.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-endconstructed"></a>`EndConstructed` | `{tag : Asn1Tag.tag, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endconstructed.tag"></a>`tag` | `Asn1Tag.tag` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endconstructed.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-primitive"></a>`Primitive` | `{tag : Asn1Tag.tag, bytes : Word8Vector.vector, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-primitive.tag"></a>`tag` | `Asn1Tag.tag` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-primitive.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-primitive.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-primitivechunk"></a>`PrimitiveChunk` | `{tag : Asn1Tag.tag, bytes : Word8Vector.vector, final : bool, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-primitivechunk.tag"></a>`tag` | `Asn1Tag.tag` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-primitivechunk.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-primitivechunk.final"></a>`final` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-primitivechunk.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-pemstart"></a>`PemStart` | `{label : string, headers : (string * string) list, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pemstart.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pemstart.headers"></a>`headers` | `(string * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pemstart.span"></a>`span` | `Asn1Pos.span` |  |
| <a name="con-pemend"></a>`PemEnd` | `{label : string, span : Asn1Pos.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pemend.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pemend.span"></a>`span` | `Asn1Pos.span` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Pull reader holding O(depth) open container frames and a rolling byte window.

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

Pure immutable incremental push decoder state.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Symmetric streaming TLV / CER / PEM writer.

## Pull reader constructors

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : Asn1Config.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bv` creates a streaming X.690 reader over `bv`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : Asn1Config.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` creates a streaming reader over [`BinIO.instream`](../../basis/sig/IMPERATIVE_IO.md#type-instream) (multi-value capable).

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : Asn1Config.config -> (unit -> Word8Vector.vector option) -> reader
```

`fromChunks cfg nextChunk` creates a streaming reader pulling byte chunks until `NONE`.

### <a name="val-frompemstream"></a>`fromPemStream`

```sml
val fromPemStream : Asn1Config.config -> TextIO.instream -> reader
```

`fromPemStream cfg ins` streams a multi-block RFC 7468 PEM file in O(depth) memory.

Emits [`PemStart`](#con-pemstart), inner TLV events, and [`PemEnd`](#con-pemend) without buffering entire blocks.

### <a name="val-next"></a>`next`

```sml
val next : reader -> event option
```

`next r` pulls the next event from `r`, or `NONE` at clean EOF.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on malformed tag/length/EOC/PEM or limit breach.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds all events of `r` strictly in O(depth) heap space.

### <a name="val-app"></a>`app`

```sml
val app : (event -> unit) -> reader -> unit
```

`app f r` visits every event of `r` in order.

## Pure incremental push decoder (1-byte chunk invariant)

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : Asn1Config.config -> push_decoder
```

`pushDecoder cfg` creates a fresh pure push decoder under `cfg`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> event list * push_decoder
```

`feed (d, chunk)` consumes `chunk`, returning completed events and the next state.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on malformed tag/length/EOC or limit breach.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> event list
```

`finishPush d` signals EOF and validates all open containers are cleanly closed.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on truncated TLV or unclosed container.

## Symmetric streaming writer (DER, BER, CER 1000-octet chunking)

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : Asn1Config.config -> (Word8Vector.vector -> unit) -> writer
```

`writerToSink cfg sink` creates a streaming writer emitting byte chunks to `sink`.

In `Cer` mode, automatically emits indefinite-length containers and 1000-octet string chunks.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : Asn1Config.config -> BinIO.outstream -> writer
```

`writerToBinStream cfg outs` creates a streaming writer targeting [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream).

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` writes event `ev` to `w`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on unbalanced events or invalid DER/CER length.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` validates balanced containers and flushes final output.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) if any constructed container remains unclosed.

---

<sub>Generated by runedoc from lib/asn1/asn1\_stream\_sig.sml; do not edit.</sub>
