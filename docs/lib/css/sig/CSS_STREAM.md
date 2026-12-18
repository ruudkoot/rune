# signature CSS_STREAM

[CSS](../README.md) &rsaquo; XML and Web &rsaquo; **CSS_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_stream\_sig.sml](../../../../lib/css/css_stream_sig.sml) |

## Synopsis

```sml
signature CSS_STREAM
structure CssStream :> CSS_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssStream`](../str/CssStream.md) |  | [lib/css/css\_stream.sml](../../../../lib/css/css_stream.sml) |

Bounded-memory O(depth) incremental streaming CSS parser, pure
1-byte-chunk-invariant push decoder, and symmetric streaming CSS writer.

## Contents

[Pull reader constructors](#pull-reader-constructors) &middot;
[Pure incremental push decoder (1-byte chunk invariant)](#pure-incremental-push-decoder-1-byte-chunk-invariant) &middot;
[Symmetric streaming writer](#symmetric-streaming-writer)

## Interface

<pre>
signature CSS_STREAM =
sig
  datatype <a href="#type-event">event</a> =
      <a href="#con-startrule">StartRule</a> of {<a href="#fld-startrule.selectors">selectors</a> : string}
    | <a href="#con-endrule">EndRule</a>
    | <a href="#con-startatrule">StartAtRule</a> of {<a href="#fld-startatrule.name">name</a> : string, <a href="#fld-startatrule.prelude">prelude</a> : string}
    | <a href="#con-endatrule">EndAtRule</a> of {<a href="#fld-endatrule.name">name</a> : string}
    | <a href="#con-atrulestatement">AtRuleStatement</a> of {<a href="#fld-atrulestatement.name">name</a> : string, <a href="#fld-atrulestatement.prelude">prelude</a> : string}
    | <a href="#con-declaration">Declaration</a> of {<a href="#fld-declaration.name">name</a> : string, <a href="#fld-declaration.value">value</a> : string, <a href="#fld-declaration.important">important</a> : bool}
  type <a href="#type-reader">reader</a>
  type <a href="#type-push_decoder">push_decoder</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-fromstring">fromString</a> : CssConfig.config -&gt; string -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : CssConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : CssConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : CssConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * CssPos.span) option
  val <a href="#val-fold">fold</a> : (event * CssPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * CssPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * CssPos.span) list
  val <a href="#val-pushdecoder">pushDecoder</a> : CssConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * CssPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * CssPos.span) list
  val <a href="#val-writertosink">writerToSink</a> : CssConfig.config -&gt; (Word8Vector.vector -&gt; unit) -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : CssConfig.config -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-event"></a>`event`

```sml
datatype event =
    StartRule of {selectors : string}
  | EndRule
  | StartAtRule of {name : string, prelude : string}
  | EndAtRule of {name : string}
  | AtRuleStatement of {name : string, prelude : string}
  | Declaration of {name : string, value : string, important : bool}
```

A streaming CSS rule or declaration event.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-startrule"></a>`StartRule` | `{selectors : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startrule.selectors"></a>`selectors` | `string` |  |
| <a name="con-endrule"></a>`EndRule` |  |  |
| <a name="con-startatrule"></a>`StartAtRule` | `{name : string, prelude : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startatrule.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startatrule.prelude"></a>`prelude` | `string` |  |
| <a name="con-endatrule"></a>`EndAtRule` | `{name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endatrule.name"></a>`name` | `string` |  |
| <a name="con-atrulestatement"></a>`AtRuleStatement` | `{name : string, prelude : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-atrulestatement.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-atrulestatement.prelude"></a>`prelude` | `string` |  |
| <a name="con-declaration"></a>`Declaration` | `{name : string, value : string, important : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-declaration.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-declaration.value"></a>`value` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-declaration.important"></a>`important` | `bool` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Pull reader holding O(depth) open rule frames backed by [`PullBuf`](../../io/str/PullBuf.md).

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

Pure immutable incremental push decoder state.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Symmetric streaming CSS writer.

## Pull reader constructors

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : CssConfig.config -> string -> reader
```

`fromString cfg s` creates a streaming CSS reader over string `s`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : CssConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bv` creates a streaming CSS reader over UTF-8 bytes `bv`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : CssConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg nextChunk` creates a streaming reader pulling byte slices until `NONE`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : CssConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` creates a streaming reader over [`BinIO.instream`](../../basis/sig/IMPERATIVE_IO.md#type-instream).

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * CssPos.span) option
```

`next r` pulls the next `(event, span)` pair from `r`, or `NONE` at clean EOF.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) on limit breach or strict syntax/selector errors.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * CssPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f` left-to-right over every `(event, span)` in `r`.

### <a name="val-app"></a>`app`

```sml
val app : (event * CssPos.span -> unit) -> reader -> unit
```

`app f r` visits every `(event, span)` of `r` in order.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * CssPos.span) list
```

`toList r` drains all remaining `(event, span)` pairs from `r` into a list.

**Example** `List.length (CssStream.toList (CssStream.fromString CssConfig.default "a { color: red; }")) = 3`

## Pure incremental push decoder (1-byte chunk invariant)

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : CssConfig.config -> push_decoder
```

`pushDecoder cfg` creates a fresh pure push decoder under `cfg`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * CssPos.span) list * push_decoder
```

`feed (d, chunk)` consumes `chunk`, returning completed `(event, span)` pairs and the next state.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) on limit breach or strict syntax/selector errors.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * CssPos.span) list
```

`finishPush d` signals EOF and flushes any trailing blockless statement or declaration.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) on strict mode unclosed blocks/strings.

## Symmetric streaming writer

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : CssConfig.config -> (Word8Vector.vector -> unit) -> writer
```

`writerToSink cfg sink` creates a streaming CSS writer emitting UTF-8 byte chunks to `sink`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : CssConfig.config -> BinIO.outstream -> writer
```

`writerToBinStream cfg outs` creates a streaming CSS writer targeting [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream).

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` writes event `ev` to `w`.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` validates balanced open rules/at-rules and finishes output.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) (`Serialization`) if any rule or at-rule block remains unclosed.

---

<sub>Generated by runedoc from lib/css/css\_stream\_sig.sml; do not edit.</sub>
