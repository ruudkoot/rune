# signature INI_STREAM

[INI](../README.md) &rsaquo; Data formats &rsaquo; **INI_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_stream\_sig.sml](../../../../lib/ini/ini_stream_sig.sml) |

## Synopsis

```sml
signature INI_STREAM
structure IniStream :> INI_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IniStream`](../str/IniStream.md) |  | [lib/ini/ini\_stream.sml](../../../../lib/ini/ini_stream.sml) |

Bounded-memory multi-dialect INI streaming event parser, pure 1-byte-chunk-
invariant push decoder, and symmetric streaming event writer.

Streams run in O(line) live heap over multi-hundred-megabyte INI files,
transparently decoding UTF-8, UTF-16LE/BE, UTF-32, ISO-8859-1, and
Windows-1252 via `lib/encoding`.

## Contents

[Pull reader (primary constant-memory streaming API)](#pull-reader-primary-constant-memory-streaming-api) &middot;
[Pure incremental push decoder](#pure-incremental-push-decoder) &middot;
[Symmetric bounded-memory streaming writer](#symmetric-bounded-memory-streaming-writer)

## Interface

<pre>
signature INI_STREAM =
sig
  datatype <a href="#type-array_key">array_key</a> =
      <a href="#con-arraypush">ArrayPush</a>
    | <a href="#con-arrayassoc">ArrayAssoc</a> of string
  datatype <a href="#type-event">event</a> =
      <a href="#con-startdocument">StartDocument</a> of {<a href="#fld-startdocument.encoding">encoding</a> : Encoding.scheme, <a href="#fld-startdocument.hasbom">hasBom</a> : bool}
    | <a href="#con-sectionheader">SectionHeader</a> of {
        <a href="#fld-sectionheader.name">name</a> : string,
        <a href="#fld-sectionheader.subsection">subsection</a> : string option,
        <a href="#fld-sectionheader.rawheader">rawHeader</a> : string
      }
    | <a href="#con-entry">Entry</a> of {
        <a href="#fld-entry.key">key</a> : string,
        <a href="#fld-entry.arraykey">arrayKey</a> : array_key option,
        <a href="#fld-entry.delimiter">delimiter</a> : char option,
        <a href="#fld-entry.value">value</a> : string option,
        <a href="#fld-entry.rawvalue">rawValue</a> : string option
      }
    | <a href="#con-comment">Comment</a> of {<a href="#fld-comment.prefix">prefix</a> : char, <a href="#fld-comment.text">text</a> : string, <a href="#fld-comment.inline">inline</a> : bool}
    | <a href="#con-blankline">BlankLine</a>
    | <a href="#con-enddocument">EndDocument</a>
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : IniConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : IniConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : IniConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : IniConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : IniConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : IniConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * IniPos.span) option
  val <a href="#val-fold">fold</a> : (event * IniPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * IniPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * IniPos.span) list
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : IniConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * IniPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * IniPos.span) list
  type <a href="#type-writer">writer</a>
  val <a href="#val-writertosink">writerToSink</a> : IniConfig.emit_config -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-writertotextstream">writerToTextStream</a> : IniConfig.emit_config -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : IniConfig.emit_config -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-array_key"></a>`array_key`

```sml
datatype array_key =
    ArrayPush
  | ArrayAssoc of string
```

Optional PHP-style array key suffix parsed from `key[]` or `key[sub]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arraypush"></a>`ArrayPush` |  | `key[] = v` |
| <a name="con-arrayassoc"></a>`ArrayAssoc` | `string` | `key[sub] = v` |

### <a name="type-event"></a>`event`

```sml
datatype event =
    StartDocument of {encoding : Encoding.scheme, hasBom : bool}
  | SectionHeader of {
      name : string,
      subsection : string option,
      rawHeader : string
    }
  | Entry of {
      key : string,
      arrayKey : array_key option,
      delimiter : char option,
      value : string option,
      rawValue : string option
    }
  | Comment of {prefix : char, text : string, inline : bool}
  | BlankLine
  | EndDocument
```

A streaming INI event (pure `eqtype`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-startdocument"></a>`StartDocument` | `{encoding : Encoding.scheme, hasBom : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startdocument.encoding"></a>`encoding` | `Encoding.scheme` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startdocument.hasbom"></a>`hasBom` | `bool` |  |
| <a name="con-sectionheader"></a>`SectionHeader` | `{ name : string, subsection : string option, rawHeader : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sectionheader.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sectionheader.subsection"></a>`subsection` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sectionheader.rawheader"></a>`rawHeader` | `string` |  |
| <a name="con-entry"></a>`Entry` | `{ key : string, arrayKey : array_key option, delimiter : char option, value : string option, rawValue : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entry.key"></a>`key` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entry.arraykey"></a>`arrayKey` | `array_key option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entry.delimiter"></a>`delimiter` | `char option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entry.value"></a>`value` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entry.rawvalue"></a>`rawValue` | `string option` |  |
| <a name="con-comment"></a>`Comment` | `{prefix : char, text : string, inline : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.prefix"></a>`prefix` | `char` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-comment.inline"></a>`inline` | `bool` |  |
| <a name="con-blankline"></a>`BlankLine` |  |  |
| <a name="con-enddocument"></a>`EndDocument` |  |  |

## Pull reader (primary constant-memory streaming API)

### <a name="type-reader"></a>`reader`

```sml
type reader
```

A stateful pull reader yielding INI events one at a time.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : IniConfig.config -> string -> reader
```

`fromString cfg s` constructs a pull reader over UTF-8 string `s`.

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : IniConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` constructs a pull reader over substring `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : IniConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bytes` constructs a pull reader over encoded `bytes`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : IniConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : IniConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : IniConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg refill` constructs a pull reader pulling raw byte slices
from `refill ()` until `NONE`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * IniPos.span) option
```

`next r` returns the next `(event, span)` from `r`, or `NONE` after [`EndDocument`](#con-enddocument).

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) on lexical, syntax, encoding, or limit errors.

**Example** `let val r = IniStream.fromString IniConfig.default "[a]\nk=1\n" in List.length (IniStream.toList r) = 4 end`

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * IniPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f` left-to-right over every `(event, span)` in `r`.

### <a name="val-app"></a>`app`

```sml
val app : (event * IniPos.span -> unit) -> reader -> unit
```

`app f r` applies `f` to every `(event, span)` in `r`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * IniPos.span) list
```

`toList r` drains all remaining events from `r` into a list.

## Pure incremental push decoder

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

An immutable incremental INI event decoder.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : IniConfig.config -> push_decoder
```

`pushDecoder cfg` creates a fresh incremental decoder under `cfg`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * IniPos.span) list * push_decoder
```

`feed (dec, slice)` processes `slice`, returning completed events and the
updated decoder state.

Invariant: splitting any valid input at 1-byte boundaries yields the exact
same event and span sequence as whole-buffer parsing.

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) on malformed input or limit violations.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * IniPos.span) list
```

`finishPush dec` flushes any final unterminated line and [`EndDocument`](#con-enddocument).

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) on truncated quoted strings or encoding errors.

## Symmetric bounded-memory streaming writer

### <a name="type-writer"></a>`writer`

```sml
type writer
```

A streaming INI event emitter.

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : IniConfig.emit_config -> (string -> unit) -> writer
```

`writerToSink opts sink` creates a streaming emitter writing text chunks to `sink`.

### <a name="val-writertotextstream"></a>`writerToTextStream`

```sml
val writerToTextStream : IniConfig.emit_config -> TextIO.outstream -> writer
```

`writerToTextStream opts outs` creates a streaming emitter writing to `outs`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : IniConfig.emit_config -> BinIO.outstream -> writer
```

`writerToBinStream opts outs` creates a streaming emitter encoding bytes
under `#encoding opts` (with optional BOM) to `outs`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` emits `ev` to `w`.

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`Serialization`) if `ev` violates INI grammar
for `#dialect opts`.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` validates completion and flushes `w`.

---

<sub>Generated by runedoc from lib/ini/ini\_stream\_sig.sml; do not edit.</sub>
