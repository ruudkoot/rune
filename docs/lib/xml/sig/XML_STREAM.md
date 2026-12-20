# signature XML_STREAM

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_stream\_sig.sml](../../../../lib/xml/xml_stream_sig.sml) |

## Synopsis

```sml
signature XML_STREAM
structure XmlStream :> XML_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlStream`](../str/XmlStream.md) |  | [lib/xml/xml\_stream.sml](../../../../lib/xml/xml_stream.sml) |

Streaming XML 1.0 (Fifth Edition) and XML 1.1 (Second Edition) pull
reader, pure incremental push decoder and symmetric streaming writer.

Events follow the XML Infoset in document order with bounded memory
proportional to element nesting depth plus DTD size. Character runs are
emitted as bounded UTF-8 chunks unless `XmlConfig.withCoalesceText true`
is set.

## Contents

[Pull reader (primary streaming API)](#pull-reader-primary-streaming-api) &middot;
[Pure incremental push decoder (for non-blocking I/O loops)](#pure-incremental-push-decoder-for-non-blocking-io-loops) &middot;
[Symmetric bounded-memory streaming writer](#symmetric-bounded-memory-streaming-writer)

## Interface

<pre>
signature XML_STREAM =
sig
  type <a href="#type-ns_decl">ns_decl</a> = {<a href="#fld-ns_decl.prefix">prefix</a> : string option, <a href="#fld-ns_decl.uri">uri</a> : string}
  type <a href="#type-raw_attr">raw_attr</a> = {
    <a href="#fld-raw_attr.name">name</a> : XmlName.qname,
    <a href="#fld-raw_attr.value">value</a> : string,
    <a href="#fld-raw_attr.attrtype">attrType</a> : XmlDtd.attr_type,
    <a href="#fld-raw_attr.specified">specified</a> : bool
  }
  datatype <a href="#type-event">event</a> =
      <a href="#con-xmldecl">XmlDecl</a> of {
        <a href="#fld-xmldecl.version">version</a> : XmlName.version,
        <a href="#fld-xmldecl.encoding">encoding</a> : string option,
        <a href="#fld-xmldecl.standalone">standalone</a> : bool option
      }
    | <a href="#con-doctype">Doctype</a> of {
        <a href="#fld-doctype.name">name</a> : string,
        <a href="#fld-doctype.publicid">publicId</a> : string option,
        <a href="#fld-doctype.systemid">systemId</a> : string option,
        <a href="#fld-doctype.dtd">dtd</a> : XmlDtd.dtd
      }
    | <a href="#con-startelement">StartElement</a> of {
        <a href="#fld-startelement.name">name</a> : XmlName.qname,
        <a href="#fld-startelement.namespaces">namespaces</a> : ns_decl list,
        <a href="#fld-startelement.attributes">attributes</a> : raw_attr list,
        <a href="#fld-startelement.empty">empty</a> : bool
      }
    | <a href="#con-endelement">EndElement</a> of XmlName.qname
    | <a href="#con-characters">Characters</a> of {<a href="#fld-characters.text">text</a> : string, <a href="#fld-characters.ignorable">ignorable</a> : bool, <a href="#fld-characters.cdata">cdata</a> : bool}
    | <a href="#con-comment">Comment</a> of string
    | <a href="#con-pi">PI</a> of {<a href="#fld-pi.target">target</a> : string, <a href="#fld-pi.data">data</a> : string}
    | <a href="#con-unexpandedentity">UnexpandedEntity</a> of string
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : XmlConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : XmlConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : XmlConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : XmlConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : XmlConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : XmlConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * XmlPos.span) option
  val <a href="#val-fold">fold</a> : (event * XmlPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * XmlPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * XmlPos.span) list
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : XmlConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * XmlPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * XmlPos.span) list
  type <a href="#type-writer">writer</a>
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.version">version</a> : XmlName.version,
    <a href="#fld-write_options.writexmldecl">writeXmlDecl</a> : bool,
    <a href="#fld-write_options.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-write_options.emptyelementsyntax">emptyElementSyntax</a> : bool
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-writertosink">writerToSink</a> : write_options -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-writertotextstream">writerToTextStream</a> : write_options -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writertobytesink">writerToByteSink</a> : write_options -&gt; (Word8VectorSlice.slice -&gt; unit) -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-ns_decl"></a>`ns_decl`

```sml
type ns_decl = {prefix : string option, uri : string}
```

A namespace declaration (`xmlns="uri"` or `xmlns:p="uri"`).
`prefix = NONE` denotes the default namespace declaration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ns_decl.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-ns_decl.uri"></a>`uri` | `string` |  |

### <a name="type-raw_attr"></a>`raw_attr`

```sml
type raw_attr = {
  name : XmlName.qname,
  value : string,
  attrType : XmlDtd.attr_type,
  specified : bool
}
```

An attribute reported on a [`StartElement`](#con-startelement) event, excluding `xmlns`
namespace declarations (which appear in `namespaces`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_attr.name"></a>`name` | `XmlName.qname` |  |
| <a name="fld-raw_attr.value"></a>`value` | `string` |  |
| <a name="fld-raw_attr.attrtype"></a>`attrType` | `XmlDtd.attr_type` |  |
| <a name="fld-raw_attr.specified"></a>`specified` | `bool` |  |

### <a name="type-event"></a>`event`

```sml
datatype event =
    XmlDecl of {
      version : XmlName.version,
      encoding : string option,
      standalone : bool option
    }
  | Doctype of {
      name : string,
      publicId : string option,
      systemId : string option,
      dtd : XmlDtd.dtd
    }
  | StartElement of {
      name : XmlName.qname,
      namespaces : ns_decl list,
      attributes : raw_attr list,
      empty : bool
    }
  | EndElement of XmlName.qname
  | Characters of {text : string, ignorable : bool, cdata : bool}
  | Comment of string
  | PI of {target : string, data : string}
  | UnexpandedEntity of string
```

An XML stream event emitted in depth-first document order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-xmldecl"></a>`XmlDecl` | `{ version : XmlName.version, encoding : string option, standalone : bool option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xmldecl.version"></a>`version` | `XmlName.version` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xmldecl.encoding"></a>`encoding` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xmldecl.standalone"></a>`standalone` | `bool option` |  |
| <a name="con-doctype"></a>`Doctype` | `{ name : string, publicId : string option, systemId : string option, dtd : XmlDtd.dtd }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.publicid"></a>`publicId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.systemid"></a>`systemId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.dtd"></a>`dtd` | `XmlDtd.dtd` |  |
| <a name="con-startelement"></a>`StartElement` | `{ name : XmlName.qname, namespaces : ns_decl list, attributes : raw_attr list, empty : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.name"></a>`name` | `XmlName.qname` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.namespaces"></a>`namespaces` | `ns_decl list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.attributes"></a>`attributes` | `raw_attr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.empty"></a>`empty` | `bool` |  |
| <a name="con-endelement"></a>`EndElement` | `XmlName.qname` |  |
| <a name="con-characters"></a>`Characters` | `{text : string, ignorable : bool, cdata : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-characters.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-characters.ignorable"></a>`ignorable` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-characters.cdata"></a>`cdata` | `bool` |  |
| <a name="con-comment"></a>`Comment` | `string` |  |
| <a name="con-pi"></a>`PI` | `{target : string, data : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pi.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pi.data"></a>`data` | `string` |  |
| <a name="con-unexpandedentity"></a>`UnexpandedEntity` | `string` |  |

## Pull reader (primary streaming API)

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Stateful pull reader over an XML source.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : XmlConfig.config -> string -> reader
```

`fromString cfg s` opens a pull reader over UTF-8 string `s`.

**Example** `case next (fromString XmlConfig.default "<a/>") of SOME (StartElement {name, empty = true, ...}, _) => #localName name = "a" | _ => false`

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : XmlConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` opens a pull reader over UTF-8 substring `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : XmlConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bv` opens a pull reader over raw bytes `bv`, running
XML Appendix F encoding autodetection unless `cfg` fixes an encoding.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : XmlConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` opens a bounded-memory pull reader over binary
stream `ins`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : XmlConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg ins` opens a bounded-memory pull reader over UTF-8
text stream `ins`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : XmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg refill` opens a pull reader pulling byte slices from
`refill ()` until it returns `NONE`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * XmlPos.span) option
```

`next r` returns the next `(event, span)` from `r`, or `NONE` at end
of document.

Raises [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) on any well-formedness, namespace, validity,
encoding, normalization or resource-limit violation.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * XmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f (ev, span, acc)` over every event of `r`.

**Example** `fold (fn (StartElement _, _, n) => n + 1 | (_, _, n) => n) 0 (fromString XmlConfig.default "<a><b/><c/></a>") = 3`

### <a name="val-app"></a>`app`

```sml
val app : (event * XmlPos.span -> unit) -> reader -> unit
```

`app f r` applies `f (ev, span)` to every event of `r` in order.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * XmlPos.span) list
```

`toList r` drains all remaining `(event, span)` pairs from `r` in
document order.

## Pure incremental push decoder (for non-blocking I/O loops)

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

Pure immutable incremental XML push decoder.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : XmlConfig.config -> push_decoder
```

`pushDecoder cfg` creates an initial push decoder configured by `cfg`.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * XmlPos.span) list * push_decoder
```

`feed (d, chunk)` advances `d` by raw byte slice `chunk`, returning all
complete `(event, span)` pairs produced so far and the updated decoder.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * XmlPos.span) list
```

`finishPush d` signals end of input and returns any remaining events,
raising [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) if the document is incomplete or invalid.

## Symmetric bounded-memory streaming writer

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Stateful streaming XML writer checking tag balance and well-formedness.

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  version : XmlName.version,
  writeXmlDecl : bool,
  encoding : Encoding.scheme,
  emptyElementSyntax : bool
}
```

Options controlling [`XmlStream.writer`](#type-writer) output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.version"></a>`version` | `XmlName.version` |  |
| <a name="fld-write_options.writexmldecl"></a>`writeXmlDecl` | `bool` |  |
| <a name="fld-write_options.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-write_options.emptyelementsyntax"></a>`emptyElementSyntax` | `bool` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options: XML 1.0, UTF-8, no XML declaration, `<e/>` empty
elements.

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : write_options -> (string -> unit) -> writer
```

`writerToSink opts emit` creates a streaming writer passing UTF-8
fragments to `emit`.

### <a name="val-writertotextstream"></a>`writerToTextStream`

```sml
val writerToTextStream : write_options -> TextIO.outstream -> writer
```

`writerToTextStream opts outs` creates a streaming writer writing UTF-8
to `outs`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : write_options -> BinIO.outstream -> writer
```

`writerToBinStream opts outs` creates a streaming writer encoding output
with `#encoding opts` and writing bytes to `outs`.

### <a name="val-writertobytesink"></a>`writerToByteSink`

```sml
val writerToByteSink : write_options -> (Word8VectorSlice.slice -> unit) -> writer
```

`writerToByteSink opts emitBytes` creates a streaming writer encoding
output with `#encoding opts` and passing byte slices to `emitBytes`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` emits `ev` to `w`, validating well-formedness and
escaping character data and attribute values losslessly.

Raises [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) (`Serialization`) on unbalanced tags, invalid
names or illegal character sequences.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` flushes any buffered output and verifies that a root
element was written and every opened element was closed.

---

<sub>Generated by runedoc from lib/xml/xml\_stream\_sig.sml; do not edit.</sub>
