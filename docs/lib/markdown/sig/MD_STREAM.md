# signature MD_STREAM

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; **MD_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_stream\_sig.sml](../../../../lib/markdown/md_stream_sig.sml) |

## Synopsis

```sml
signature MD_STREAM
structure MdStream :> MD_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdStream`](../str/MdStream.md) |  | [lib/markdown/md\_stream.sml](../../../../lib/markdown/md_stream.sml) |

Bounded-memory CommonMark 0.31.2 / GFM 0.29 streaming event parser, pure
incremental push decoder, and symmetric streaming HTML &amp; Markdown writers.

Streams block and inline events in O(depth) live heap over multi-hundred-MiB
Markdown inputs.

## Contents

[Pull reader (primary constant-memory streaming API)](#pull-reader-primary-constant-memory-streaming-api) &middot;
[Pure incremental push decoder](#pure-incremental-push-decoder) &middot;
[Symmetric streaming HTML &amp; Markdown writers](#symmetric-streaming-html--markdown-writers)

## Interface

<pre>
signature MD_STREAM =
sig
  datatype <a href="#type-fm_kind">fm_kind</a> =
      <a href="#con-fmyaml">FmYaml</a>
    | <a href="#con-fmtoml">FmToml</a>
    | <a href="#con-fmjson">FmJson</a>
  datatype <a href="#type-event">event</a> =
      <a href="#con-documentstart">DocumentStart</a>
    | <a href="#con-documentend">DocumentEnd</a>
    | <a href="#con-frontmatter">Frontmatter</a> of {<a href="#fld-frontmatter.kind">kind</a> : fm_kind, <a href="#fld-frontmatter.raw">raw</a> : string}
    | <a href="#con-headingstart">HeadingStart</a> of {<a href="#fld-headingstart.level">level</a> : int, <a href="#fld-headingstart.id">id</a> : string option}
    | <a href="#con-headingend">HeadingEnd</a> of int
    | <a href="#con-paragraphstart">ParagraphStart</a>
    | <a href="#con-paragraphend">ParagraphEnd</a>
    | <a href="#con-codeblock">CodeBlock</a> of {<a href="#fld-codeblock.info">info</a> : string, <a href="#fld-codeblock.fenced">fenced</a> : bool, <a href="#fld-codeblock.text">text</a> : string}
    | <a href="#con-mathblock">MathBlock</a> of string
    | <a href="#con-htmlblock">HtmlBlock</a> of string
    | <a href="#con-quotestart">QuoteStart</a>
    | <a href="#con-quoteend">QuoteEnd</a>
    | <a href="#con-alertstart">AlertStart</a> of MdAst.alert_kind
    | <a href="#con-alertend">AlertEnd</a> of MdAst.alert_kind
    | <a href="#con-liststart">ListStart</a> of {<a href="#fld-liststart.ordered">ordered</a> : bool, <a href="#fld-liststart.start">start</a> : int, <a href="#fld-liststart.tight">tight</a> : bool}
    | <a href="#con-listend">ListEnd</a>
    | <a href="#con-listitemstart">ListItemStart</a> of {<a href="#fld-listitemstart.checked">checked</a> : bool option}
    | <a href="#con-listitemend">ListItemEnd</a>
    | <a href="#con-tablestart">TableStart</a> of MdAst.alignment list
    | <a href="#con-tableend">TableEnd</a>
    | <a href="#con-tableheadstart">TableHeadStart</a>
    | <a href="#con-tableheadend">TableHeadEnd</a>
    | <a href="#con-tablerowstart">TableRowStart</a>
    | <a href="#con-tablerowend">TableRowEnd</a>
    | <a href="#con-tablecellstart">TableCellStart</a>
    | <a href="#con-tablecellend">TableCellEnd</a>
    | <a href="#con-rule">Rule</a>
    | <a href="#con-linkdef">LinkDef</a> of {<a href="#fld-linkdef.label">label</a> : string, <a href="#fld-linkdef.destination">destination</a> : string, <a href="#fld-linkdef.title">title</a> : string option}
    | <a href="#con-footnotestart">FootnoteStart</a> of string
    | <a href="#con-footnoteend">FootnoteEnd</a>
    | <a href="#con-text">Text</a> of string
    | <a href="#con-code">Code</a> of string
    | <a href="#con-emphasisstart">EmphasisStart</a>
    | <a href="#con-emphasisend">EmphasisEnd</a>
    | <a href="#con-strongstart">StrongStart</a>
    | <a href="#con-strongend">StrongEnd</a>
    | <a href="#con-strikestart">StrikeStart</a>
    | <a href="#con-strikeend">StrikeEnd</a>
    | <a href="#con-linkstart">LinkStart</a> of {<a href="#fld-linkstart.destination">destination</a> : string, <a href="#fld-linkstart.title">title</a> : string option, <a href="#fld-linkstart.label">label</a> : string option}
    | <a href="#con-linkend">LinkEnd</a>
    | <a href="#con-imagestart">ImageStart</a> of {<a href="#fld-imagestart.source">source</a> : string, <a href="#fld-imagestart.title">title</a> : string option, <a href="#fld-imagestart.label">label</a> : string option}
    | <a href="#con-imageend">ImageEnd</a>
    | <a href="#con-inlinehtml">InlineHtml</a> of string
    | <a href="#con-inlinemath">InlineMath</a> of string
    | <a href="#con-footnoteref">FootnoteRef</a> of string
    | <a href="#con-softbreak">SoftBreak</a>
    | <a href="#con-hardbreak">HardBreak</a>
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : MdConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : MdConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : MdConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : MdConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : MdConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : MdConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * MdPos.span) option
  val <a href="#val-fold">fold</a> : (event * MdPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * MdPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * MdPos.span) list
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : MdConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * MdPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * MdPos.span) list
  type <a href="#type-writer">writer</a>
  val <a href="#val-htmlwritertosink">htmlWriterToSink</a> : MdConfig.html_config -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-htmlwritertotextstream">htmlWriterToTextStream</a> : MdConfig.html_config -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-mdwritertosink">mdWriterToSink</a> : MdConfig.emit_config -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-mdwritertotextstream">mdWriterToTextStream</a> : MdConfig.emit_config -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-fm_kind"></a>`fm_kind`

```sml
datatype fm_kind =
    FmYaml
  | FmToml
  | FmJson
```

Kind of frontmatter delimiter encountered at byte offset 0.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fmyaml"></a>`FmYaml` |  |  |
| <a name="con-fmtoml"></a>`FmToml` |  |  |
| <a name="con-fmjson"></a>`FmJson` |  |  |

### <a name="type-event"></a>`event`

```sml
datatype event =
    DocumentStart
  | DocumentEnd
  | Frontmatter of {kind : fm_kind, raw : string}
  | HeadingStart of {level : int, id : string option}
  | HeadingEnd of int
  | ParagraphStart
  | ParagraphEnd
  | CodeBlock of {info : string, fenced : bool, text : string}
  | MathBlock of string
  | HtmlBlock of string
  | QuoteStart
  | QuoteEnd
  | AlertStart of MdAst.alert_kind
  | AlertEnd of MdAst.alert_kind
  | ListStart of {ordered : bool, start : int, tight : bool}
  | ListEnd
  | ListItemStart of {checked : bool option}
  | ListItemEnd
  | TableStart of MdAst.alignment list
  | TableEnd
  | TableHeadStart
  | TableHeadEnd
  | TableRowStart
  | TableRowEnd
  | TableCellStart
  | TableCellEnd
  | Rule
  | LinkDef of {label : string, destination : string, title : string option}
  | FootnoteStart of string
  | FootnoteEnd
  | Text of string
  | Code of string
  | EmphasisStart
  | EmphasisEnd
  | StrongStart
  | StrongEnd
  | StrikeStart
  | StrikeEnd
  | LinkStart of {destination : string, title : string option, label : string option}
  | LinkEnd
  | ImageStart of {source : string, title : string option, label : string option}
  | ImageEnd
  | InlineHtml of string
  | InlineMath of string
  | FootnoteRef of string
  | SoftBreak
  | HardBreak
```

A streaming Markdown event (pure `eqtype`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-documentstart"></a>`DocumentStart` |  |  |
| <a name="con-documentend"></a>`DocumentEnd` |  |  |
| <a name="con-frontmatter"></a>`Frontmatter` | `{kind : fm_kind, raw : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frontmatter.kind"></a>`kind` | `fm_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frontmatter.raw"></a>`raw` | `string` |  |
| <a name="con-headingstart"></a>`HeadingStart` | `{level : int, id : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-headingstart.level"></a>`level` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-headingstart.id"></a>`id` | `string option` |  |
| <a name="con-headingend"></a>`HeadingEnd` | `int` |  |
| <a name="con-paragraphstart"></a>`ParagraphStart` |  |  |
| <a name="con-paragraphend"></a>`ParagraphEnd` |  |  |
| <a name="con-codeblock"></a>`CodeBlock` | `{info : string, fenced : bool, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-codeblock.info"></a>`info` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-codeblock.fenced"></a>`fenced` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-codeblock.text"></a>`text` | `string` |  |
| <a name="con-mathblock"></a>`MathBlock` | `string` |  |
| <a name="con-htmlblock"></a>`HtmlBlock` | `string` |  |
| <a name="con-quotestart"></a>`QuoteStart` |  |  |
| <a name="con-quoteend"></a>`QuoteEnd` |  |  |
| <a name="con-alertstart"></a>`AlertStart` | `MdAst.alert_kind` |  |
| <a name="con-alertend"></a>`AlertEnd` | `MdAst.alert_kind` |  |
| <a name="con-liststart"></a>`ListStart` | `{ordered : bool, start : int, tight : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-liststart.ordered"></a>`ordered` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-liststart.start"></a>`start` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-liststart.tight"></a>`tight` | `bool` |  |
| <a name="con-listend"></a>`ListEnd` |  |  |
| <a name="con-listitemstart"></a>`ListItemStart` | `{checked : bool option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-listitemstart.checked"></a>`checked` | `bool option` |  |
| <a name="con-listitemend"></a>`ListItemEnd` |  |  |
| <a name="con-tablestart"></a>`TableStart` | `MdAst.alignment list` |  |
| <a name="con-tableend"></a>`TableEnd` |  |  |
| <a name="con-tableheadstart"></a>`TableHeadStart` |  |  |
| <a name="con-tableheadend"></a>`TableHeadEnd` |  |  |
| <a name="con-tablerowstart"></a>`TableRowStart` |  |  |
| <a name="con-tablerowend"></a>`TableRowEnd` |  |  |
| <a name="con-tablecellstart"></a>`TableCellStart` |  |  |
| <a name="con-tablecellend"></a>`TableCellEnd` |  |  |
| <a name="con-rule"></a>`Rule` |  |  |
| <a name="con-linkdef"></a>`LinkDef` | `{label : string, destination : string, title : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkdef.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkdef.destination"></a>`destination` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkdef.title"></a>`title` | `string option` |  |
| <a name="con-footnotestart"></a>`FootnoteStart` | `string` |  |
| <a name="con-footnoteend"></a>`FootnoteEnd` |  |  |
| <a name="con-text"></a>`Text` | `string` |  |
| <a name="con-code"></a>`Code` | `string` |  |
| <a name="con-emphasisstart"></a>`EmphasisStart` |  |  |
| <a name="con-emphasisend"></a>`EmphasisEnd` |  |  |
| <a name="con-strongstart"></a>`StrongStart` |  |  |
| <a name="con-strongend"></a>`StrongEnd` |  |  |
| <a name="con-strikestart"></a>`StrikeStart` |  |  |
| <a name="con-strikeend"></a>`StrikeEnd` |  |  |
| <a name="con-linkstart"></a>`LinkStart` | `{destination : string, title : string option, label : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkstart.destination"></a>`destination` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkstart.title"></a>`title` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linkstart.label"></a>`label` | `string option` |  |
| <a name="con-linkend"></a>`LinkEnd` |  |  |
| <a name="con-imagestart"></a>`ImageStart` | `{source : string, title : string option, label : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imagestart.source"></a>`source` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imagestart.title"></a>`title` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imagestart.label"></a>`label` | `string option` |  |
| <a name="con-imageend"></a>`ImageEnd` |  |  |
| <a name="con-inlinehtml"></a>`InlineHtml` | `string` |  |
| <a name="con-inlinemath"></a>`InlineMath` | `string` |  |
| <a name="con-footnoteref"></a>`FootnoteRef` | `string` |  |
| <a name="con-softbreak"></a>`SoftBreak` |  |  |
| <a name="con-hardbreak"></a>`HardBreak` |  |  |

## Pull reader (primary constant-memory streaming API)

### <a name="type-reader"></a>`reader`

```sml
type reader
```

A stateful pull reader yielding Markdown events one at a time.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : MdConfig.config -> string -> reader
```

`fromString cfg s` constructs a pull reader over UTF-8 string `s`.

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : MdConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` constructs a pull reader over substring `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : MdConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : MdConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : MdConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : MdConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg refill` constructs a pull reader pulling byte chunks from
`refill ()` until `NONE`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * MdPos.span) option
```

`next r` returns the next `(event, span)` from `r`, or `NONE` after [`DocumentEnd`](#con-documentend).

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) on UTF-8 or resource limit violations.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * MdPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f` left-to-right over every `(event, span)` in `r`.

### <a name="val-app"></a>`app`

```sml
val app : (event * MdPos.span -> unit) -> reader -> unit
```

`app f r` applies `f` to every `(event, span)` in `r`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * MdPos.span) list
```

`toList r` drains all remaining events from `r` into a list.

## Pure incremental push decoder

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

An immutable incremental Markdown event decoder.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : MdConfig.config -> push_decoder
```

`pushDecoder cfg` creates a fresh incremental decoder under `cfg`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * MdPos.span) list * push_decoder
```

`feed (dec, slice)` processes `slice`, returning completed events and the
updated decoder state.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * MdPos.span) list
```

`finishPush dec` flushes end-of-document events from `dec`.

## Symmetric streaming HTML &amp; Markdown writers

### <a name="type-writer"></a>`writer`

```sml
type writer
```

A streaming event writer.

### <a name="val-htmlwritertosink"></a>`htmlWriterToSink`

```sml
val htmlWriterToSink : MdConfig.html_config -> (string -> unit) -> writer
```

`htmlWriterToSink opts sink` streams CommonMark/GFM HTML chunks to `sink`.

### <a name="val-htmlwritertotextstream"></a>`htmlWriterToTextStream`

```sml
val htmlWriterToTextStream : MdConfig.html_config -> TextIO.outstream -> writer
```

`htmlWriterToTextStream opts outs` streams HTML to `outs`.

### <a name="val-mdwritertosink"></a>`mdWriterToSink`

```sml
val mdWriterToSink : MdConfig.emit_config -> (string -> unit) -> writer
```

`mdWriterToSink opts sink` streams formatted Markdown chunks to `sink`.

### <a name="val-mdwritertotextstream"></a>`mdWriterToTextStream`

```sml
val mdWriterToTextStream : MdConfig.emit_config -> TextIO.outstream -> writer
```

`mdWriterToTextStream opts outs` streams formatted Markdown to `outs`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` emits event `ev` to `w`.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` validates stream completion and flushes `w`.

---

<sub>Generated by runedoc from lib/markdown/md\_stream\_sig.sml; do not edit.</sub>
