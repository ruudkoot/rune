# signature TOML_STREAM

[TOML](../README.md) &rsaquo; Data formats &rsaquo; **TOML_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_stream\_sig.sml](../../../../lib/toml/toml_stream_sig.sml) |

## Synopsis

```sml
signature TOML_STREAM
structure TomlStream :> TOML_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlStream`](../str/TomlStream.md) |  | [lib/toml/toml\_stream.sml](../../../../lib/toml/toml_stream.sml) |

Bounded-memory TOML 1.1.0 / 1.0.0 streaming event parser, pure incremental
push decoder, and symmetric streaming event writer.

Events carry lexical representations and pure `eqtype` payloads so streaming
runs in O(depth) live heap over multi-hundred-megabyte TOML inputs.

## Contents

[Pull reader (primary constant-memory streaming API)](#pull-reader-primary-constant-memory-streaming-api) &middot;
[Pure incremental push decoder](#pure-incremental-push-decoder) &middot;
[Symmetric bounded-memory streaming writer](#symmetric-bounded-memory-streaming-writer)

## Interface

<pre>
signature TOML_STREAM =
sig
  datatype <a href="#type-string_style">string_style</a> =
      <a href="#con-basic">Basic</a>
    | <a href="#con-multilinebasic">MultilineBasic</a>
    | <a href="#con-literal">Literal</a>
    | <a href="#con-multilineliteral">MultilineLiteral</a>
  datatype <a href="#type-int_radix">int_radix</a> =
      <a href="#con-decimal">Decimal</a>
    | <a href="#con-hex">Hex</a>
    | <a href="#con-octal">Octal</a>
    | <a href="#con-binary">Binary</a>
  datatype <a href="#type-key_style">key_style</a> =
      <a href="#con-barekey">BareKey</a>
    | <a href="#con-basickey">BasicKey</a>
    | <a href="#con-literalkey">LiteralKey</a>
  type <a href="#type-key_part">key_part</a> = {<a href="#fld-key_part.name">name</a> : string, <a href="#fld-key_part.style">style</a> : key_style}
  datatype <a href="#type-event">event</a> =
      <a href="#con-documentstart">DocumentStart</a>
    | <a href="#con-documentend">DocumentEnd</a>
    | <a href="#con-tableheader">TableHeader</a> of key_part list
    | <a href="#con-arraytableheader">ArrayTableHeader</a> of key_part list
    | <a href="#con-key">Key</a> of key_part list
    | <a href="#con-boolval">BoolVal</a> of bool
    | <a href="#con-intval">IntVal</a> of {<a href="#fld-intval.value">value</a> : IntInf.int, <a href="#fld-intval.raw">raw</a> : string, <a href="#fld-intval.radix">radix</a> : int_radix}
    | <a href="#con-floatval">FloatVal</a> of {<a href="#fld-floatval.raw">raw</a> : string}
    | <a href="#con-stringval">StringVal</a> of {<a href="#fld-stringval.value">value</a> : string, <a href="#fld-stringval.style">style</a> : string_style}
    | <a href="#con-temporalval">TemporalVal</a> of TomlDateTime.temporal
    | <a href="#con-arraystart">ArrayStart</a>
    | <a href="#con-arrayend">ArrayEnd</a>
    | <a href="#con-inlinetablestart">InlineTableStart</a>
    | <a href="#con-inlinetableend">InlineTableEnd</a>
    | <a href="#con-comment">Comment</a> of {<a href="#fld-comment.text">text</a> : string, <a href="#fld-comment.inline">inline</a> : bool}
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : TomlConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : TomlConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : TomlConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : TomlConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : TomlConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : TomlConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * TomlPos.span) option
  val <a href="#val-fold">fold</a> : (event * TomlPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * TomlPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * TomlPos.span) list
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : TomlConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * TomlPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * TomlPos.span) list
  type <a href="#type-writer">writer</a>
  val <a href="#val-writertosink">writerToSink</a> : TomlConfig.emit_config -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-writertotextstream">writerToTextStream</a> : TomlConfig.emit_config -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : TomlConfig.emit_config -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-string_style"></a>`string_style`

```sml
datatype string_style =
    Basic
  | MultilineBasic
  | Literal
  | MultilineLiteral
```

Presentation style of a TOML string literal.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-basic"></a>`Basic` |  |  |
| <a name="con-multilinebasic"></a>`MultilineBasic` |  |  |
| <a name="con-literal"></a>`Literal` |  |  |
| <a name="con-multilineliteral"></a>`MultilineLiteral` |  |  |

### <a name="type-int_radix"></a>`int_radix`

```sml
datatype int_radix =
    Decimal
  | Hex
  | Octal
  | Binary
```

Radix presentation of a TOML integer literal.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-decimal"></a>`Decimal` |  |  |
| <a name="con-hex"></a>`Hex` |  |  |
| <a name="con-octal"></a>`Octal` |  |  |
| <a name="con-binary"></a>`Binary` |  |  |

### <a name="type-key_style"></a>`key_style`

```sml
datatype key_style =
    BareKey
  | BasicKey
  | LiteralKey
```

Key presentation style for a single key segment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-barekey"></a>`BareKey` |  |  |
| <a name="con-basickey"></a>`BasicKey` |  |  |
| <a name="con-literalkey"></a>`LiteralKey` |  |  |

### <a name="type-key_part"></a>`key_part`

```sml
type key_part = {name : string, style : key_style}
```

A key segment paired with its source presentation style.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-key_part.name"></a>`name` | `string` |  |
| <a name="fld-key_part.style"></a>`style` | `key_style` |  |

### <a name="type-event"></a>`event`

```sml
datatype event =
    DocumentStart
  | DocumentEnd
  | TableHeader of key_part list
  | ArrayTableHeader of key_part list
  | Key of key_part list
  | BoolVal of bool
  | IntVal of {value : IntInf.int, raw : string, radix : int_radix}
  | FloatVal of {raw : string}
  | StringVal of {value : string, style : string_style}
  | TemporalVal of TomlDateTime.temporal
  | ArrayStart
  | ArrayEnd
  | InlineTableStart
  | InlineTableEnd
  | Comment of {text : string, inline : bool}
```

A streaming TOML event (pure `eqtype`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-documentstart"></a>`DocumentStart` |  |  |
| <a name="con-documentend"></a>`DocumentEnd` |  |  |
| <a name="con-tableheader"></a>`TableHeader` | `key_part list` |  |
| <a name="con-arraytableheader"></a>`ArrayTableHeader` | `key_part list` |  |
| <a name="con-key"></a>`Key` | `key_part list` |  |
| <a name="con-boolval"></a>`BoolVal` | `bool` |  |
| <a name="con-intval"></a>`IntVal` | `{value : IntInf.int, raw : string, radix : int_radix}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-intval.value"></a>`value` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-intval.raw"></a>`raw` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-intval.radix"></a>`radix` | `int_radix` |  |
| <a name="con-floatval"></a>`FloatVal` | `{raw : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-floatval.raw"></a>`raw` | `string` |  |
| <a name="con-stringval"></a>`StringVal` | `{value : string, style : string_style}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stringval.value"></a>`value` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stringval.style"></a>`style` | `string_style` |  |
| <a name="con-temporalval"></a>`TemporalVal` | `TomlDateTime.temporal` |  |
| <a name="con-arraystart"></a>`ArrayStart` |  |  |
| <a name="con-arrayend"></a>`ArrayEnd` |  |  |
| <a name="con-inlinetablestart"></a>`InlineTableStart` |  |  |
| <a name="con-inlinetableend"></a>`InlineTableEnd` |  |  |
| <a name="con-comment"></a>`Comment` | `{text : string, inline : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.inline"></a>`inline` | `bool` |  |

## Pull reader (primary constant-memory streaming API)

### <a name="type-reader"></a>`reader`

```sml
type reader
```

A stateful pull reader yielding TOML events one at a time.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : TomlConfig.config -> string -> reader
```

`fromString cfg s` constructs a pull reader over UTF-8 string `s`.

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : TomlConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` constructs a pull reader over substring `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : TomlConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : TomlConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : TomlConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : TomlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg refill` constructs a pull reader pulling raw UTF-8 byte
chunks from `refill ()` until `NONE`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * TomlPos.span) option
```

`next r` returns the next `(event, span)` from `r`, or `NONE` after [`DocumentEnd`](#con-documentend).

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) on lexical, syntax, UTF-8, version, or limit errors.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * TomlPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f` left-to-right over every `(event, span)` in `r`.

### <a name="val-app"></a>`app`

```sml
val app : (event * TomlPos.span -> unit) -> reader -> unit
```

`app f r` applies `f` to every `(event, span)` in `r`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * TomlPos.span) list
```

`toList r` drains all remaining events from `r` into a list.

## Pure incremental push decoder

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

An immutable incremental TOML event decoder.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : TomlConfig.config -> push_decoder
```

`pushDecoder cfg` creates a fresh incremental decoder under `cfg`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * TomlPos.span) list * push_decoder
```

`feed (dec, slice)` processes `slice`, returning completed events and the
updated decoder state.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) on malformed input or limit violations.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * TomlPos.span) list
```

`finishPush dec` flushes end-of-document events from `dec`.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) on truncated input or unclosed collections.

## Symmetric bounded-memory streaming writer

### <a name="type-writer"></a>`writer`

```sml
type writer
```

A streaming TOML event emitter.

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : TomlConfig.emit_config -> (string -> unit) -> writer
```

`writerToSink opts sink` creates a streaming emitter writing UTF-8 chunks to `sink`.

### <a name="val-writertotextstream"></a>`writerToTextStream`

```sml
val writerToTextStream : TomlConfig.emit_config -> TextIO.outstream -> writer
```

`writerToTextStream opts outs` creates a streaming emitter writing to `outs`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : TomlConfig.emit_config -> BinIO.outstream -> writer
```

`writerToBinStream opts outs` creates a streaming emitter writing UTF-8 bytes to `outs`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` emits `ev` to `w`.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Serialization`) if `ev` violates TOML event grammar.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` validates document completion and flushes `w`.

---

<sub>Generated by runedoc from lib/toml/toml\_stream\_sig.sml; do not edit.</sub>
