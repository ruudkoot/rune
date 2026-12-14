# signature JSON_STREAM

[JSON](../README.md) &rsaquo; Data formats &rsaquo; **JSON_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/json/json\_stream\_sig.sml](../../../../lib/json/json_stream_sig.sml) |

## Synopsis

```sml
signature JSON_STREAM
structure JsonStream :> JSON_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JsonStream`](../str/JsonStream.md) |  | [lib/json/json\_stream.sml](../../../../lib/json/json_stream.sml) |

Bounded-memory RFC 8259 / JSONC / JSON5 streaming event parser, NDJSON and
RFC 7464 JSON Text Sequence reader, pure incremental push decoder, and
symmetric streaming writer.

## Contents

[Pull reader (primary constant-memory streaming API)](#pull-reader-primary-constant-memory-streaming-api) &middot;
[Pure incremental push decoder](#pure-incremental-push-decoder) &middot;
[Symmetric bounded-memory streaming writer](#symmetric-bounded-memory-streaming-writer)

## Interface

<pre>
signature JSON_STREAM =
sig
  datatype <a href="#type-comment_kind">comment_kind</a> =
      <a href="#con-linecomment">LineComment</a>
    | <a href="#con-blockcomment">BlockComment</a>
  datatype <a href="#type-stream_mode">stream_mode</a> =
      <a href="#con-singlevalue">SingleValue</a>
    | <a href="#con-ndjson">Ndjson</a>
    | <a href="#con-rfc7464seq">Rfc7464Seq</a>
  datatype <a href="#type-event">event</a> =
      <a href="#con-nullval">NullVal</a>
    | <a href="#con-boolval">BoolVal</a> of bool
    | <a href="#con-numberval">NumberVal</a> of string
    | <a href="#con-stringval">StringVal</a> of string
    | <a href="#con-arraystart">ArrayStart</a>
    | <a href="#con-arrayend">ArrayEnd</a>
    | <a href="#con-objectstart">ObjectStart</a>
    | <a href="#con-objectkey">ObjectKey</a> of string
    | <a href="#con-objectend">ObjectEnd</a>
    | <a href="#con-comment">Comment</a> of {<a href="#fld-comment.kind">kind</a> : comment_kind, <a href="#fld-comment.text">text</a> : string}
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : JsonConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : JsonConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : JsonConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : JsonConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : JsonConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : JsonConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-fromchunksmode">fromChunksMode</a> : stream_mode -&gt; JsonConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-fromstringmode">fromStringMode</a> : stream_mode -&gt; JsonConfig.config -&gt; string -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * JsonPos.span) option
  val <a href="#val-fold">fold</a> : (event * JsonPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * JsonPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * JsonPos.span) list
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : JsonConfig.config -&gt; push_decoder
  val <a href="#val-pushdecodermode">pushDecoderMode</a> : stream_mode -&gt; JsonConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * JsonPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * JsonPos.span) list
  type <a href="#type-writer">writer</a>
  val <a href="#val-writertosink">writerToSink</a> : JsonConfig.emit_config -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-writertotextstream">writerToTextStream</a> : JsonConfig.emit_config -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : JsonConfig.emit_config -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-comment_kind"></a>`comment_kind`

```sml
datatype comment_kind =
    LineComment
  | BlockComment
```

Style of a JSONC / JSON5 comment event.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linecomment"></a>`LineComment` |  | `// ...` |
| <a name="con-blockcomment"></a>`BlockComment` |  | `/* ... */` |

### <a name="type-stream_mode"></a>`stream_mode`

```sml
datatype stream_mode =
    SingleValue
  | Ndjson
  | Rfc7464Seq
```

Framing mode for multi-value JSON streams.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-singlevalue"></a>`SingleValue` |  | Exactly one RFC 8259/JSONC/JSON5 root value. |
| <a name="con-ndjson"></a>`Ndjson` |  | Zero or more newline-delimited JSON values (JSON Lines). |
| <a name="con-rfc7464seq"></a>`Rfc7464Seq` |  | RFC 7464 `0x1E` RS-delimited JSON Text Sequences. |

### <a name="type-event"></a>`event`

```sml
datatype event =
    NullVal
  | BoolVal of bool
  | NumberVal of string
  | StringVal of string
  | ArrayStart
  | ArrayEnd
  | ObjectStart
  | ObjectKey of string
  | ObjectEnd
  | Comment of {kind : comment_kind, text : string}
```

A streaming JSON event (pure `eqtype`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nullval"></a>`NullVal` |  |  |
| <a name="con-boolval"></a>`BoolVal` | `bool` |  |
| <a name="con-numberval"></a>`NumberVal` | `string` |  |
| <a name="con-stringval"></a>`StringVal` | `string` |  |
| <a name="con-arraystart"></a>`ArrayStart` |  |  |
| <a name="con-arrayend"></a>`ArrayEnd` |  |  |
| <a name="con-objectstart"></a>`ObjectStart` |  |  |
| <a name="con-objectkey"></a>`ObjectKey` | `string` |  |
| <a name="con-objectend"></a>`ObjectEnd` |  |  |
| <a name="con-comment"></a>`Comment` | `{kind : comment_kind, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.kind"></a>`kind` | `comment_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.text"></a>`text` | `string` |  |

## Pull reader (primary constant-memory streaming API)

### <a name="type-reader"></a>`reader`

```sml
type reader
```

A stateful pull reader yielding JSON events one at a time.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : JsonConfig.config -> string -> reader
```

`fromString cfg s` constructs a single-value pull reader over `s`.

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : JsonConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` constructs a pull reader over `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : JsonConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : JsonConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : JsonConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg refill` constructs a pull reader pulling byte chunks from
`refill ()` until `NONE`.

### <a name="val-fromchunksmode"></a>`fromChunksMode`

```sml
val fromChunksMode : stream_mode -> JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunksMode mode cfg refill` constructs a pull reader in [`SingleValue`](#con-singlevalue),
[`Ndjson`](#con-ndjson), or [`Rfc7464Seq`](#con-rfc7464seq) framing mode.

### <a name="val-fromstringmode"></a>`fromStringMode`

```sml
val fromStringMode : stream_mode -> JsonConfig.config -> string -> reader
```

`fromStringMode mode cfg s` constructs a pull reader over `s` in `mode`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * JsonPos.span) option
```

`next r` returns the next `(event, span)` from `r`, or `NONE` at EOF.

**Raises** [`JsonPos.JsonError`](../sig/JSON_POS.md#exn-jsonerror) on syntax, UTF-8, dialect, or limit errors.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * JsonPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f` left-to-right over every `(event, span)` in `r`.

### <a name="val-app"></a>`app`

```sml
val app : (event * JsonPos.span -> unit) -> reader -> unit
```

`app f r` applies `f` to every `(event, span)` in `r`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * JsonPos.span) list
```

`toList r` drains all remaining events from `r` into a list.

## Pure incremental push decoder

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

An immutable incremental JSON event decoder.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : JsonConfig.config -> push_decoder
```

`pushDecoder cfg` creates a fresh single-value incremental decoder.

### <a name="val-pushdecodermode"></a>`pushDecoderMode`

```sml
val pushDecoderMode : stream_mode -> JsonConfig.config -> push_decoder
```

`pushDecoderMode mode cfg` creates a fresh incremental decoder in `mode`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * JsonPos.span) list * push_decoder
```

`feed (dec, slice)` processes `slice`, returning completed events and the
updated decoder state.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * JsonPos.span) list
```

`finishPush dec` flushes end-of-stream events and validates completion.

## Symmetric bounded-memory streaming writer

### <a name="type-writer"></a>`writer`

```sml
type writer
```

A streaming JSON event writer.

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : JsonConfig.emit_config -> (string -> unit) -> writer
```

`writerToSink opts sink` creates a streaming JSON writer writing to `sink`.

### <a name="val-writertotextstream"></a>`writerToTextStream`

```sml
val writerToTextStream : JsonConfig.emit_config -> TextIO.outstream -> writer
```

`writerToTextStream opts outs` writes streaming JSON to `outs`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : JsonConfig.emit_config -> BinIO.outstream -> writer
```

`writerToBinStream opts outs` writes streaming UTF-8 JSON to `outs`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` emits `ev` to `w`.

**Raises** [`JsonPos.JsonError`](../sig/JSON_POS.md#exn-jsonerror) (`Serialization`) on invalid event sequence.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` validates stream completion and flushes `w`.

---

<sub>Generated by runedoc from lib/json/json\_stream\_sig.sml; do not edit.</sub>
