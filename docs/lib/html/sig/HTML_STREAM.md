# signature HTML_STREAM

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_stream\_sig.sml](../../../../lib/html/html_stream_sig.sml) |

## Synopsis

```sml
signature HTML_STREAM
structure HtmlStream :> HTML_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlStream`](../str/HtmlStream.md) |  | [lib/html/html\_stream.sml](../../../../lib/html/html_stream.sml) |

Streaming WHATWG HTML5 section 13.2.5 tokenizer and streaming writer.

Provides the full 80-state tokenizer as a pull reader and pure incremental
push decoder, paired with a symmetric bounded-memory streaming HTML writer.

## Contents

[Pull Reader](#pull-reader) &middot;
[Pure Incremental Push Decoder](#pure-incremental-push-decoder) &middot;
[Streaming HTML Writer](#streaming-html-writer)

## Interface

<pre>
signature HTML_STREAM =
sig
  datatype <a href="#type-initial_state">initial_state</a> =
      <a href="#con-datastate">DataState</a>
    | <a href="#con-rcdatastate">RcdataState</a>
    | <a href="#con-rawtextstate">RawtextState</a>
    | <a href="#con-scriptdatastate">ScriptDataState</a>
    | <a href="#con-plaintextstate">PlaintextState</a>
    | <a href="#con-cdatasectionstate">CdataSectionState</a>
  datatype <a href="#type-token_mode">token_mode</a> =
      <a href="#con-trackcontext">TrackContext</a>
    | <a href="#con-rawspec">RawSpec</a> of {
        <a href="#fld-rawspec.initialstate">initialState</a> : initial_state,
        <a href="#fld-rawspec.laststarttag">lastStartTag</a> : string option,
        <a href="#fld-rawspec.allowcdata">allowCdata</a> : bool
      }
  type <a href="#type-raw_attr">raw_attr</a> = {<a href="#fld-raw_attr.name">name</a> : string, <a href="#fld-raw_attr.value">value</a> : string}
  datatype <a href="#type-token">token</a> =
      <a href="#con-doctype">Doctype</a> of {
        <a href="#fld-doctype.name">name</a> : string option,
        <a href="#fld-doctype.publicid">publicId</a> : string option,
        <a href="#fld-doctype.systemid">systemId</a> : string option,
        <a href="#fld-doctype.forcequirks">forceQuirks</a> : bool
      }
    | <a href="#con-starttag">StartTag</a> of {
        <a href="#fld-starttag.name">name</a> : string,
        <a href="#fld-starttag.attributes">attributes</a> : raw_attr list,
        <a href="#fld-starttag.selfclosing">selfClosing</a> : bool
      }
    | <a href="#con-endtag">EndTag</a> of {
        <a href="#fld-endtag.name">name</a> : string,
        <a href="#fld-endtag.attributes">attributes</a> : raw_attr list,
        <a href="#fld-endtag.selfclosing">selfClosing</a> : bool
      }
    | <a href="#con-comment">Comment</a> of string
    | <a href="#con-processinginstruction">ProcessingInstruction</a> of {<a href="#fld-processinginstruction.target">target</a> : string, <a href="#fld-processinginstruction.data">data</a> : string}
    | <a href="#con-characters">Characters</a> of string
    | <a href="#con-eof">Eof</a>
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : HtmlConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromstringwith">fromStringWith</a> : HtmlConfig.config -&gt; token_mode -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : HtmlConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : HtmlConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : HtmlConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : HtmlConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : HtmlConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (token * HtmlPos.span) option
  val <a href="#val-errors">errors</a> : reader -&gt; HtmlPos.error list
  val <a href="#val-fold">fold</a> : (token * HtmlPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (token * HtmlPos.span -&gt; unit) -&gt; reader -&gt; unit
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : HtmlConfig.config -&gt; push_decoder
  val <a href="#val-pushdecoderwith">pushDecoderWith</a> : HtmlConfig.config -&gt; token_mode -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (token * HtmlPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (token * HtmlPos.span) list * HtmlPos.error list
  datatype <a href="#type-write_event">write_event</a> =
      <a href="#con-writedoctype">WriteDoctype</a> of {<a href="#fld-writedoctype.name">name</a> : string option, <a href="#fld-writedoctype.publicid">publicId</a> : string option, <a href="#fld-writedoctype.systemid">systemId</a> : string option}
    | <a href="#con-writestarttag">WriteStartTag</a> of {<a href="#fld-writestarttag.name">name</a> : string, <a href="#fld-writestarttag.attributes">attributes</a> : (string * string) list}
    | <a href="#con-writevoidtag">WriteVoidTag</a> of {<a href="#fld-writevoidtag.name">name</a> : string, <a href="#fld-writevoidtag.attributes">attributes</a> : (string * string) list}
    | <a href="#con-writeendtag">WriteEndTag</a> of string
    | <a href="#con-writetext">WriteText</a> of string
    | <a href="#con-writerawtext">WriteRawText</a> of string
    | <a href="#con-writecomment">WriteComment</a> of string
    | <a href="#con-writeprocessinginstruction">WriteProcessingInstruction</a> of {<a href="#fld-writeprocessinginstruction.target">target</a> : string, <a href="#fld-writeprocessinginstruction.data">data</a> : string}
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-write_options.escapenbsp">escapeNbsp</a> : bool,
    <a href="#fld-write_options.escapenonascii">escapeNonAscii</a> : bool,
    <a href="#fld-write_options.minimizebooleanattrs">minimizeBooleanAttrs</a> : bool,
    <a href="#fld-write_options.validatebalance">validateBalance</a> : bool
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  type <a href="#type-writer">writer</a>
  val <a href="#val-writertosink">writerToSink</a> : write_options -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-writertotextstream">writerToTextStream</a> : write_options -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * write_event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-initial_state"></a>`initial_state`

```sml
datatype initial_state =
    DataState
  | RcdataState
  | RawtextState
  | ScriptDataState
  | PlaintextState
  | CdataSectionState
```

The starting tokenizer state for fragment or spec-driven tokenization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-datastate"></a>`DataState` |  |  |
| <a name="con-rcdatastate"></a>`RcdataState` |  |  |
| <a name="con-rawtextstate"></a>`RawtextState` |  |  |
| <a name="con-scriptdatastate"></a>`ScriptDataState` |  |  |
| <a name="con-plaintextstate"></a>`PlaintextState` |  |  |
| <a name="con-cdatasectionstate"></a>`CdataSectionState` |  |  |

### <a name="type-token_mode"></a>`token_mode`

```sml
datatype token_mode =
    TrackContext
  | RawSpec of {
      initialState : initial_state,
      lastStartTag : string option,
      allowCdata : bool
    }
```

Tokenization mode controlling state switches and context awareness.

[`TrackContext`](#con-trackcontext) approximates tree construction from the tag names alone:
after the start tag of `script`, of an RCDATA element (`title`,
`textarea`), of a raw text element (`style`, `xmp`, `iframe`, `noembed`,
`noframes`, and `noscript` when scripting is enabled) or of `plaintext`
the tokenizer switches to that state, and a CDATA section is a bogus
comment. It does not know foreign content, so `<svg><style>` starts raw
text here. [`Html.parse`](../sig/HTML.md#val-parse) does not use it: its tree construction drives the
tokenizer itself (WHATWG section 13.2.6), switching states and allowing CDATA
sections in SVG and MathML exactly. [`RawSpec`](#con-rawspec) never switches and is the
mode of the html5lib tokenizer tests.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-trackcontext"></a>`TrackContext` |  |  |
| <a name="con-rawspec"></a>`RawSpec` | `{ initialState : initial_state, lastStartTag : string option, allowCdata : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawspec.initialstate"></a>`initialState` | `initial_state` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawspec.laststarttag"></a>`lastStartTag` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawspec.allowcdata"></a>`allowCdata` | `bool` |  |

### <a name="type-raw_attr"></a>`raw_attr`

```sml
type raw_attr = {name : string, value : string}
```

An unescaped HTML element attribute name-value pair.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_attr.name"></a>`name` | `string` |  |
| <a name="fld-raw_attr.value"></a>`value` | `string` |  |

### <a name="type-token"></a>`token`

```sml
datatype token =
    Doctype of {
      name : string option,
      publicId : string option,
      systemId : string option,
      forceQuirks : bool
    }
  | StartTag of {
      name : string,
      attributes : raw_attr list,
      selfClosing : bool
    }
  | EndTag of {
      name : string,
      attributes : raw_attr list,
      selfClosing : bool
    }
  | Comment of string
  | ProcessingInstruction of {target : string, data : string}
  | Characters of string
  | Eof
```

Tokens emitted by the WHATWG section 13.2.5 tokenizer.

`ProcessingInstruction {target, data}` is `<?target data?>` (13.2.5.72 to
13\.2.5.76): the target is ASCII letters, digits, `-` and `_`, not
starting with a digit or `-`, and not `xml` or `xml-stylesheet` (those and
any other `<?` are bogus comments); one cut off by the end of the input is
not emitted.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-doctype"></a>`Doctype` | `{ name : string option, publicId : string option, systemId : string option, forceQuirks : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.publicid"></a>`publicId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.systemid"></a>`systemId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.forcequirks"></a>`forceQuirks` | `bool` |  |
| <a name="con-starttag"></a>`StartTag` | `{ name : string, attributes : raw_attr list, selfClosing : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-starttag.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-starttag.attributes"></a>`attributes` | `raw_attr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-starttag.selfclosing"></a>`selfClosing` | `bool` |  |
| <a name="con-endtag"></a>`EndTag` | `{ name : string, attributes : raw_attr list, selfClosing : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endtag.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endtag.attributes"></a>`attributes` | `raw_attr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endtag.selfclosing"></a>`selfClosing` | `bool` |  |
| <a name="con-comment"></a>`Comment` | `string` |  |
| <a name="con-processinginstruction"></a>`ProcessingInstruction` | `{target : string, data : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-processinginstruction.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-processinginstruction.data"></a>`data` | `string` |  |
| <a name="con-characters"></a>`Characters` | `string` |  |
| <a name="con-eof"></a>`Eof` |  |  |

## Pull Reader

### <a name="type-reader"></a>`reader`

```sml
type reader
```

An active pull reader producing tokens on demand.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : HtmlConfig.config -> string -> reader
```

`fromString cfg s` constructs a reader tokenizing UTF-8 string `s`.

### <a name="val-fromstringwith"></a>`fromStringWith`

```sml
val fromStringWith : HtmlConfig.config -> token_mode -> string -> reader
```

`fromStringWith cfg mode s` constructs a reader in `mode`.

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : HtmlConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` constructs a reader from substring `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : HtmlConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bytes` constructs a reader from raw byte vector `bytes`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : HtmlConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg strm` constructs a reader from binary input stream `strm`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : HtmlConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg strm` constructs a reader from text input stream `strm`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : HtmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg getChunk` constructs a reader reading chunks from `getChunk`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (token * HtmlPos.span) option
```

`next r` pulls the next token and its source span from reader `r`.

### <a name="val-errors"></a>`errors`

```sml
val errors : reader -> HtmlPos.error list
```

`errors r` returns all parse errors accumulated by reader `r`.

### <a name="val-fold"></a>`fold`

```sml
val fold : (token * HtmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f` over all tokens in reader `r`.

### <a name="val-app"></a>`app`

```sml
val app : (token * HtmlPos.span -> unit) -> reader -> unit
```

`app f r` applies `f` to each token in reader `r`.

## Pure Incremental Push Decoder

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

Pure immutable incremental push decoder state.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : HtmlConfig.config -> push_decoder
```

`pushDecoder cfg` creates an initial push decoder with default context tracking.

### <a name="val-pushdecoderwith"></a>`pushDecoderWith`

```sml
val pushDecoderWith : HtmlConfig.config -> token_mode -> push_decoder
```

`pushDecoderWith cfg mode` creates an initial push decoder in `mode`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (token * HtmlPos.span) list * push_decoder
```

`feed (dec, slice)` feeds byte `slice` into `dec`, returning new tokens and next decoder.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (token * HtmlPos.span) list * HtmlPos.error list
```

`finishPush dec` flushes remaining buffered tokens and collected parse errors.

## Streaming HTML Writer

### <a name="type-write_event"></a>`write_event`

```sml
datatype write_event =
    WriteDoctype of {name : string option, publicId : string option, systemId : string option}
  | WriteStartTag of {name : string, attributes : (string * string) list}
  | WriteVoidTag of {name : string, attributes : (string * string) list}
  | WriteEndTag of string
  | WriteText of string
  | WriteRawText of string
  | WriteComment of string
  | WriteProcessingInstruction of {target : string, data : string}
```

Structured events written to an HTML output stream. A
[`WriteProcessingInstruction`](#con-writeprocessinginstruction) is written as `<?target data?>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-writedoctype"></a>`WriteDoctype` | `{name : string option, publicId : string option, systemId : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writedoctype.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writedoctype.publicid"></a>`publicId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writedoctype.systemid"></a>`systemId` | `string option` |  |
| <a name="con-writestarttag"></a>`WriteStartTag` | `{name : string, attributes : (string * string) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writestarttag.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writestarttag.attributes"></a>`attributes` | `(string * string) list` |  |
| <a name="con-writevoidtag"></a>`WriteVoidTag` | `{name : string, attributes : (string * string) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writevoidtag.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writevoidtag.attributes"></a>`attributes` | `(string * string) list` |  |
| <a name="con-writeendtag"></a>`WriteEndTag` | `string` |  |
| <a name="con-writetext"></a>`WriteText` | `string` |  |
| <a name="con-writerawtext"></a>`WriteRawText` | `string` |  |
| <a name="con-writecomment"></a>`WriteComment` | `string` |  |
| <a name="con-writeprocessinginstruction"></a>`WriteProcessingInstruction` | `{target : string, data : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writeprocessinginstruction.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writeprocessinginstruction.data"></a>`data` | `string` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  encoding : Encoding.scheme,
  escapeNbsp : bool,
  escapeNonAscii : bool,
  minimizeBooleanAttrs : bool,
  validateBalance : bool
}
```

Serialization options for the streaming writer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-write_options.escapenbsp"></a>`escapeNbsp` | `bool` |  |
| <a name="fld-write_options.escapenonascii"></a>`escapeNonAscii` | `bool` |  |
| <a name="fld-write_options.minimizebooleanattrs"></a>`minimizeBooleanAttrs` | `bool` |  |
| <a name="fld-write_options.validatebalance"></a>`validateBalance` | `bool` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default streaming writer options.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

An active streaming HTML serializer.

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : write_options -> (string -> unit) -> writer
```

`writerToSink opts sink` constructs a streaming writer emitting chunks to `sink`.

### <a name="val-writertotextstream"></a>`writerToTextStream`

```sml
val writerToTextStream : write_options -> TextIO.outstream -> writer
```

`writerToTextStream opts strm` constructs a streaming writer targeting `strm`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : write_options -> BinIO.outstream -> writer
```

`writerToBinStream opts strm` constructs a streaming writer targeting `strm`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * write_event -> unit
```

`writeEvent (w, ev)` emits event `ev` through writer `w`.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` finalizes writer `w`, validating tag nesting balance.

---

<sub>Generated by runedoc from lib/html/html\_stream\_sig.sml; do not edit.</sub>
