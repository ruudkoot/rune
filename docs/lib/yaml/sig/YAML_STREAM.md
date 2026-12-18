# signature YAML_STREAM

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_stream\_sig.sml](../../../../lib/yaml/yaml_stream_sig.sml) |

## Synopsis

```sml
signature YAML_STREAM
structure YamlStream :> YAML_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlStream`](../str/YamlStream.md) |  | [lib/yaml/yaml\_stream.sml](../../../../lib/yaml/yaml_stream.sml) |

Bounded-memory YAML 1.2.2 / 1.1 streaming event parser, incremental push
decoder, symmetric streaming writer, and official `yaml-test-suite`
`.event` format codec.

## Contents

[Pull reader (primary constant-memory streaming API)](#pull-reader-primary-constant-memory-streaming-api) &middot;
[Pure incremental push decoder (for non-blocking I/O loops)](#pure-incremental-push-decoder-for-non-blocking-io-loops) &middot;
[Symmetric bounded-memory streaming writer](#symmetric-bounded-memory-streaming-writer) &middot;
[Official yaml-test-suite \`.event\` format codec](#official-yaml-test-suite-event-format-codec)

## Interface

<pre>
signature YAML_STREAM =
sig
  type <a href="#type-version">version</a> = {<a href="#fld-version.major">major</a> : int, <a href="#fld-version.minor">minor</a> : int}
  type <a href="#type-tag_directive">tag_directive</a> = {<a href="#fld-tag_directive.handlename">handleName</a> : string, <a href="#fld-tag_directive.prefix">prefix</a> : string}
  datatype <a href="#type-event">event</a> =
      <a href="#con-streamstart">StreamStart</a> of {<a href="#fld-streamstart.encoding">encoding</a> : Encoding.scheme}
    | <a href="#con-streamend">StreamEnd</a>
    | <a href="#con-documentstart">DocumentStart</a> of {
        <a href="#fld-documentstart.version">version</a> : version option,
        <a href="#fld-documentstart.tags">tags</a> : tag_directive list,
        <a href="#fld-documentstart.implicit">implicit</a> : bool
      }
    | <a href="#con-documentend">DocumentEnd</a> of {<a href="#fld-documentend.implicit">implicit</a> : bool}
    | <a href="#con-alias">Alias</a> of string
    | <a href="#con-scalar">Scalar</a> of {
        <a href="#fld-scalar.anchor">anchor</a> : string option,
        <a href="#fld-scalar.tag">tag</a> : string option,
        <a href="#fld-scalar.value">value</a> : string,
        <a href="#fld-scalar.style">style</a> : YamlSchema.scalar_style,
        <a href="#fld-scalar.chomp">chomp</a> : YamlSchema.chomp,
        <a href="#fld-scalar.plainimplicit">plainImplicit</a> : bool,
        <a href="#fld-scalar.quotedimplicit">quotedImplicit</a> : bool
      }
    | <a href="#con-sequencestart">SequenceStart</a> of {
        <a href="#fld-sequencestart.anchor">anchor</a> : string option,
        <a href="#fld-sequencestart.tag">tag</a> : string option,
        <a href="#fld-sequencestart.style">style</a> : YamlSchema.collection_style,
        <a href="#fld-sequencestart.implicit">implicit</a> : bool
      }
    | <a href="#con-sequenceend">SequenceEnd</a>
    | <a href="#con-mappingstart">MappingStart</a> of {
        <a href="#fld-mappingstart.anchor">anchor</a> : string option,
        <a href="#fld-mappingstart.tag">tag</a> : string option,
        <a href="#fld-mappingstart.style">style</a> : YamlSchema.collection_style,
        <a href="#fld-mappingstart.implicit">implicit</a> : bool
      }
    | <a href="#con-mappingend">MappingEnd</a>
    | <a href="#con-comment">Comment</a> of {<a href="#fld-comment.text">text</a> : string, <a href="#fld-comment.inline">inline</a> : bool}
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : YamlConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : YamlConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : YamlConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : YamlConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : YamlConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : YamlConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * YamlPos.span) option
  val <a href="#val-fold">fold</a> : (event * YamlPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * YamlPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * YamlPos.span) list
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : YamlConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * YamlPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * YamlPos.span) list
  type <a href="#type-writer">writer</a>
  val <a href="#val-writertosink">writerToSink</a> : YamlConfig.emit_config -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-writertotextstream">writerToTextStream</a> : YamlConfig.emit_config -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : YamlConfig.emit_config -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
  val <a href="#val-totestevents">toTestEvents</a> : event list -&gt; string
  val <a href="#val-parsetestevents">parseTestEvents</a> : string -&gt; event list
end
</pre>

### <a name="type-version"></a>`version`

```sml
type version = {major : int, minor : int}
```

A `%YAML major.minor` version directive value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-version.major"></a>`major` | `int` |  |
| <a name="fld-version.minor"></a>`minor` | `int` |  |

### <a name="type-tag_directive"></a>`tag_directive`

```sml
type tag_directive = {handleName : string, prefix : string}
```

A `%TAG handle prefix` directive binding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tag_directive.handlename"></a>`handleName` | `string` |  |
| <a name="fld-tag_directive.prefix"></a>`prefix` | `string` |  |

### <a name="type-event"></a>`event`

```sml
datatype event =
    StreamStart of {encoding : Encoding.scheme}
  | StreamEnd
  | DocumentStart of {
      version : version option,
      tags : tag_directive list,
      implicit : bool
    }
  | DocumentEnd of {implicit : bool}
  | Alias of string
  | Scalar of {
      anchor : string option,
      tag : string option,
      value : string,
      style : YamlSchema.scalar_style,
      chomp : YamlSchema.chomp,
      plainImplicit : bool,
      quotedImplicit : bool
    }
  | SequenceStart of {
      anchor : string option,
      tag : string option,
      style : YamlSchema.collection_style,
      implicit : bool
    }
  | SequenceEnd
  | MappingStart of {
      anchor : string option,
      tag : string option,
      style : YamlSchema.collection_style,
      implicit : bool
    }
  | MappingEnd
  | Comment of {text : string, inline : bool}
```

A YAML 1.2.2 presentation/serialization stream event (pure `eqtype`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-streamstart"></a>`StreamStart` | `{encoding : Encoding.scheme}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamstart.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="con-streamend"></a>`StreamEnd` |  |  |
| <a name="con-documentstart"></a>`DocumentStart` | `{ version : version option, tags : tag_directive list, implicit : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentstart.version"></a>`version` | `version option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentstart.tags"></a>`tags` | `tag_directive list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentstart.implicit"></a>`implicit` | `bool` |  |
| <a name="con-documentend"></a>`DocumentEnd` | `{implicit : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentend.implicit"></a>`implicit` | `bool` |  |
| <a name="con-alias"></a>`Alias` | `string` |  |
| <a name="con-scalar"></a>`Scalar` | `{ anchor : string option, tag : string option, value : string, style : YamlSchema.scalar_style, chomp : YamlSchema.chomp, plainImplicit : bool, quotedImplicit : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalar.anchor"></a>`anchor` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalar.tag"></a>`tag` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalar.value"></a>`value` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalar.style"></a>`style` | `YamlSchema.scalar_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalar.chomp"></a>`chomp` | `YamlSchema.chomp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalar.plainimplicit"></a>`plainImplicit` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalar.quotedimplicit"></a>`quotedImplicit` | `bool` |  |
| <a name="con-sequencestart"></a>`SequenceStart` | `{ anchor : string option, tag : string option, style : YamlSchema.collection_style, implicit : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sequencestart.anchor"></a>`anchor` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sequencestart.tag"></a>`tag` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sequencestart.style"></a>`style` | `YamlSchema.collection_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sequencestart.implicit"></a>`implicit` | `bool` |  |
| <a name="con-sequenceend"></a>`SequenceEnd` |  |  |
| <a name="con-mappingstart"></a>`MappingStart` | `{ anchor : string option, tag : string option, style : YamlSchema.collection_style, implicit : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mappingstart.anchor"></a>`anchor` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mappingstart.tag"></a>`tag` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mappingstart.style"></a>`style` | `YamlSchema.collection_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mappingstart.implicit"></a>`implicit` | `bool` |  |
| <a name="con-mappingend"></a>`MappingEnd` |  |  |
| <a name="con-comment"></a>`Comment` | `{text : string, inline : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.inline"></a>`inline` | `bool` |  |

## Pull reader (primary constant-memory streaming API)

### <a name="type-reader"></a>`reader`

```sml
type reader
```

A stateful pull reader yielding YAML events one at a time.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : YamlConfig.config -> string -> reader
```

`fromString cfg s` constructs a pull reader over UTF-8 string `s`.

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : YamlConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` constructs a pull reader over substring `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : YamlConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bytes` constructs a pull reader over raw bytes with BOM
and YAML section 5.2 encoding auto-detection.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : YamlConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : YamlConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : YamlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg refill` constructs a pull reader pulling raw byte chunks
from `refill ()` until `NONE`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * YamlPos.span) option
```

`next r` returns the next `(event, span)` from `r`, or `NONE` after [`StreamEnd`](#con-streamend).

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) on lexical, syntax, encoding, or limit errors.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * YamlPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f` left-to-right over every `(event, span)` in `r`.

### <a name="val-app"></a>`app`

```sml
val app : (event * YamlPos.span -> unit) -> reader -> unit
```

`app f r` applies `f` to every `(event, span)` in `r`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * YamlPos.span) list
```

`toList r` drains all remaining events from `r` into a list.

## Pure incremental push decoder (for non-blocking I/O loops)

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

An immutable incremental YAML event decoder.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : YamlConfig.config -> push_decoder
```

`pushDecoder cfg` creates a fresh incremental decoder under `cfg`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * YamlPos.span) list * push_decoder
```

`feed (dec, slice)` processes `slice`, returning completed events and the
updated decoder state.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) on malformed input or limit violations.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * YamlPos.span) list
```

`finishPush dec` flushes end-of-stream events from `dec`.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) on truncated input or unclosed collections.

## Symmetric bounded-memory streaming writer

### <a name="type-writer"></a>`writer`

```sml
type writer
```

A streaming YAML event emitter.

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : YamlConfig.emit_config -> (string -> unit) -> writer
```

`writerToSink opts sink` creates a streaming emitter writing UTF-8 chunks to `sink`.

### <a name="val-writertotextstream"></a>`writerToTextStream`

```sml
val writerToTextStream : YamlConfig.emit_config -> TextIO.outstream -> writer
```

`writerToTextStream opts outs` creates a streaming emitter writing to `outs`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : YamlConfig.emit_config -> BinIO.outstream -> writer
```

`writerToBinStream opts outs` creates a streaming emitter encoding bytes to `outs`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` emits `ev` to `w`.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Serialization`) if `ev` violates YAML event grammar.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` validates stream completion and flushes `w`.

## Official yaml-test-suite \`.event\` format codec

### <a name="val-totestevents"></a>`toTestEvents`

```sml
val toTestEvents : event list -> string
```

`toTestEvents evs` formats `evs` in the canonical yaml-test-suite
test.event line format (`+STR`, `+DOC`, `=VAL`, `=ALI`, `+SEQ`, `+MAP`, ...).

**Example** `YamlStream.toTestEvents [YamlStream.StreamStart {encoding = Encoding.Utf8}, YamlStream.StreamEnd] = "+STR\n-STR\n"`

### <a name="val-parsetestevents"></a>`parseTestEvents`

```sml
val parseTestEvents : string -> event list
```

`parseTestEvents text` parses a yaml-test-suite test.event transcript
back into canonical events for differential comparison.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Syntax`) on malformed event lines.

---

<sub>Generated by runedoc from lib/yaml/yaml\_stream\_sig.sml; do not edit.</sub>
