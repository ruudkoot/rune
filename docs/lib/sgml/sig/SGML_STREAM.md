# signature SGML_STREAM

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_stream\_sig.sml](../../../../lib/sgml/sgml_stream_sig.sml) |

## Synopsis

```sml
signature SGML_STREAM
structure SgmlStream : SGML_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlStream`](../str/SgmlStream.md) | Sealed public SgmlStream module over SgmlParser. | [lib/sgml/sgml\_stream.sml](../../../../lib/sgml/sgml_stream.sml) |

Bounded-memory streaming ISO 8879 SGML pull reader, pure 1-byte-chunk-
invariant push decoder, and syntax-aware streaming writer.

## Interface

<pre>
signature SGML_STREAM =
sig
  type <a href="#type-attr_value">attr_value</a> = {
    <a href="#fld-attr_value.name">name</a> : string,
    <a href="#fld-attr_value.value">value</a> : string,
    <a href="#fld-attr_value.attrtype">attrType</a> : SgmlDtd.attr_type,
    <a href="#fld-attr_value.specified">specified</a> : bool
  }
  datatype <a href="#type-marked_section_status">marked_section_status</a> =
      <a href="#con-msinclude">MsInclude</a> | <a href="#con-msignore">MsIgnore</a> | <a href="#con-mscdata">MsCData</a> | <a href="#con-msrcdata">MsRCData</a> | <a href="#con-mstemp">MsTemp</a>
  datatype <a href="#type-event">event</a> =
      <a href="#con-sgmldeclevent">SgmlDeclEvent</a> of SgmlDecl.decl
    | <a href="#con-doctype">Doctype</a> of {
        <a href="#fld-doctype.name">name</a> : string,
        <a href="#fld-doctype.publicid">publicId</a> : string option,
        <a href="#fld-doctype.systemid">systemId</a> : string option,
        <a href="#fld-doctype.dtd">dtd</a> : SgmlDtd.dtd
      }
    | <a href="#con-linktype">Linktype</a> of SgmlDtd.linktype_decl
    | <a href="#con-startelement">StartElement</a> of {
        <a href="#fld-startelement.gi">gi</a> : string,
        <a href="#fld-startelement.concurdoctype">concurDoctype</a> : string option,
        <a href="#fld-startelement.attributes">attributes</a> : attr_value list,
        <a href="#fld-startelement.linkattributes">linkAttributes</a> : (string * attr_value list) list,
        <a href="#fld-startelement.omitted">omitted</a> : bool,
        <a href="#fld-startelement.included">included</a> : bool,
        <a href="#fld-startelement.empty">empty</a> : bool
      }
    | <a href="#con-endelement">EndElement</a> of {
        <a href="#fld-endelement.gi">gi</a> : string,
        <a href="#fld-endelement.concurdoctype">concurDoctype</a> : string option,
        <a href="#fld-endelement.omitted">omitted</a> : bool
      }
    | <a href="#con-characters">Characters</a> of {<a href="#fld-characters.text">text</a> : string, <a href="#fld-characters.ignorable">ignorable</a> : bool}
    | <a href="#con-sdata">Sdata</a> of {<a href="#fld-sdata.entityname">entityName</a> : string, <a href="#fld-sdata.text">text</a> : string}
    | <a href="#con-externaldataentity">ExternalDataEntity</a> of string
    | <a href="#con-subdocstart">SubdocStart</a> of string
    | <a href="#con-subdocend">SubdocEnd</a> of string
    | <a href="#con-pi">PI</a> of string
    | <a href="#con-comment">Comment</a> of string
    | <a href="#con-entityrefstart">EntityRefStart</a> of string
    | <a href="#con-entityrefend">EntityRefEnd</a> of string
    | <a href="#con-markedsectionstart">MarkedSectionStart</a> of marked_section_status
    | <a href="#con-markedsectionend">MarkedSectionEnd</a>
    | <a href="#con-usemap">UseMap</a> of string option
    | <a href="#con-uselink">UseLink</a> of {<a href="#fld-uselink.linkset">linkSet</a> : string option, <a href="#fld-uselink.linktype">linkType</a> : string}
  type <a href="#type-reader">reader</a>
  val <a href="#val-fromstring">fromString</a> : SgmlConfig.config -&gt; string -&gt; reader
  val <a href="#val-fromsubstring">fromSubstring</a> : SgmlConfig.config -&gt; Substring.substring -&gt; reader
  val <a href="#val-frombytes">fromBytes</a> : SgmlConfig.config -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-frombinstream">fromBinStream</a> : SgmlConfig.config -&gt; BinIO.instream -&gt; reader
  val <a href="#val-fromtextstream">fromTextStream</a> : SgmlConfig.config -&gt; TextIO.instream -&gt; reader
  val <a href="#val-fromchunks">fromChunks</a> : SgmlConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; reader
  val <a href="#val-next">next</a> : reader -&gt; (event * SgmlPos.span) option
  val <a href="#val-fold">fold</a> : (event * SgmlPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; reader -&gt; 'a
  val <a href="#val-app">app</a> : (event * SgmlPos.span -&gt; unit) -&gt; reader -&gt; unit
  val <a href="#val-tolist">toList</a> : reader -&gt; (event * SgmlPos.span) list
  type <a href="#type-push_decoder">push_decoder</a>
  val <a href="#val-pushdecoder">pushDecoder</a> : SgmlConfig.config -&gt; push_decoder
  val <a href="#val-feed">feed</a> : push_decoder * Word8VectorSlice.slice -&gt; (event * SgmlPos.span) list * push_decoder
  val <a href="#val-finishpush">finishPush</a> : push_decoder -&gt; (event * SgmlPos.span) list
  type <a href="#type-writer">writer</a>
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.decl">decl</a> : SgmlDecl.decl,
    <a href="#fld-write_options.writedecl">writeDecl</a> : bool,
    <a href="#fld-write_options.encoding">encoding</a> : Encoding.scheme
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-writertosink">writerToSink</a> : write_options -&gt; (string -&gt; unit) -&gt; writer
  val <a href="#val-writertotextstream">writerToTextStream</a> : write_options -&gt; TextIO.outstream -&gt; writer
  val <a href="#val-writertobinstream">writerToBinStream</a> : write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writeevent">writeEvent</a> : writer * event -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-attr_value"></a>`attr_value`

```sml
type attr_value = {
  name : string,
  value : string,
  attrType : SgmlDtd.attr_type,
  specified : bool
}
```

An attribute value reported on [`StartElement`](#con-startelement).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attr_value.name"></a>`name` | `string` |  |
| <a name="fld-attr_value.value"></a>`value` | `string` |  |
| <a name="fld-attr_value.attrtype"></a>`attrType` | `SgmlDtd.attr_type` |  |
| <a name="fld-attr_value.specified"></a>`specified` | `bool` |  |

### <a name="type-marked_section_status"></a>`marked_section_status`

```sml
datatype marked_section_status =
    MsInclude | MsIgnore | MsCData | MsRCData | MsTemp
```

Active status of an SGML marked section `<![ status [ ... ]]>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-msinclude"></a>`MsInclude` |  |  |
| <a name="con-msignore"></a>`MsIgnore` |  |  |
| <a name="con-mscdata"></a>`MsCData` |  |  |
| <a name="con-msrcdata"></a>`MsRCData` |  |  |
| <a name="con-mstemp"></a>`MsTemp` |  |  |

### <a name="type-event"></a>`event`

```sml
datatype event =
    SgmlDeclEvent of SgmlDecl.decl
  | Doctype of {
      name : string,
      publicId : string option,
      systemId : string option,
      dtd : SgmlDtd.dtd
    }
  | Linktype of SgmlDtd.linktype_decl
  | StartElement of {
      gi : string,
      concurDoctype : string option,
      attributes : attr_value list,
      linkAttributes : (string * attr_value list) list,
      omitted : bool,
      included : bool,
      empty : bool
    }
  | EndElement of {
      gi : string,
      concurDoctype : string option,
      omitted : bool
    }
  | Characters of {text : string, ignorable : bool}
  | Sdata of {entityName : string, text : string}
  | ExternalDataEntity of string
  | SubdocStart of string
  | SubdocEnd of string
  | PI of string
  | Comment of string
  | EntityRefStart of string
  | EntityRefEnd of string
  | MarkedSectionStart of marked_section_status
  | MarkedSectionEnd
  | UseMap of string option
  | UseLink of {linkSet : string option, linkType : string}
```

An SGML event emitted in depth-first document order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sgmldeclevent"></a>`SgmlDeclEvent` | `SgmlDecl.decl` |  |
| <a name="con-doctype"></a>`Doctype` | `{ name : string, publicId : string option, systemId : string option, dtd : SgmlDtd.dtd }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.publicid"></a>`publicId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.systemid"></a>`systemId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doctype.dtd"></a>`dtd` | `SgmlDtd.dtd` |  |
| <a name="con-linktype"></a>`Linktype` | `SgmlDtd.linktype_decl` |  |
| <a name="con-startelement"></a>`StartElement` | `{ gi : string, concurDoctype : string option, attributes : attr_value list, linkAttributes : (string * attr_value list) list, omitted : bool, included : bool, empty : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.gi"></a>`gi` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.concurdoctype"></a>`concurDoctype` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.attributes"></a>`attributes` | `attr_value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.linkattributes"></a>`linkAttributes` | `(string * attr_value list) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.omitted"></a>`omitted` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.included"></a>`included` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-startelement.empty"></a>`empty` | `bool` |  |
| <a name="con-endelement"></a>`EndElement` | `{ gi : string, concurDoctype : string option, omitted : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endelement.gi"></a>`gi` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endelement.concurdoctype"></a>`concurDoctype` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-endelement.omitted"></a>`omitted` | `bool` |  |
| <a name="con-characters"></a>`Characters` | `{text : string, ignorable : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-characters.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-characters.ignorable"></a>`ignorable` | `bool` |  |
| <a name="con-sdata"></a>`Sdata` | `{entityName : string, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdata.entityname"></a>`entityName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdata.text"></a>`text` | `string` |  |
| <a name="con-externaldataentity"></a>`ExternalDataEntity` | `string` |  |
| <a name="con-subdocstart"></a>`SubdocStart` | `string` |  |
| <a name="con-subdocend"></a>`SubdocEnd` | `string` |  |
| <a name="con-pi"></a>`PI` | `string` |  |
| <a name="con-comment"></a>`Comment` | `string` |  |
| <a name="con-entityrefstart"></a>`EntityRefStart` | `string` |  |
| <a name="con-entityrefend"></a>`EntityRefEnd` | `string` |  |
| <a name="con-markedsectionstart"></a>`MarkedSectionStart` | `marked_section_status` |  |
| <a name="con-markedsectionend"></a>`MarkedSectionEnd` |  |  |
| <a name="con-usemap"></a>`UseMap` | `string option` |  |
| <a name="con-uselink"></a>`UseLink` | `{linkSet : string option, linkType : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-uselink.linkset"></a>`linkSet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-uselink.linktype"></a>`linkType` | `string` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Stateful bounded-memory pull reader over an SGML input source.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : SgmlConfig.config -> string -> reader
```

`fromString cfg s` opens a pull reader over UTF-8 string `s`.

**Example** `length (SgmlStream.toList (SgmlStream.fromString SgmlConfig.webSgml "<a>hi</a>")) >= 3`

### <a name="val-fromsubstring"></a>`fromSubstring`

```sml
val fromSubstring : SgmlConfig.config -> Substring.substring -> reader
```

`fromSubstring cfg ss` opens a pull reader over UTF-8 substring `ss`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : SgmlConfig.config -> Word8Vector.vector -> reader
```

`fromBytes cfg bv` opens a pull reader over raw bytes `bv`.

### <a name="val-frombinstream"></a>`fromBinStream`

```sml
val fromBinStream : SgmlConfig.config -> BinIO.instream -> reader
```

`fromBinStream cfg ins` opens a bounded-memory pull reader over `ins`.

### <a name="val-fromtextstream"></a>`fromTextStream`

```sml
val fromTextStream : SgmlConfig.config -> TextIO.instream -> reader
```

`fromTextStream cfg ins` opens a bounded-memory pull reader over `ins`.

### <a name="val-fromchunks"></a>`fromChunks`

```sml
val fromChunks : SgmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader
```

`fromChunks cfg refill` opens a pull reader pulling byte slices from `refill`.

### <a name="val-next"></a>`next`

```sml
val next : reader -> (event * SgmlPos.span) option
```

`next r` returns the next `(event, span)` from `r`, or `NONE` at EOF.

### <a name="val-fold"></a>`fold`

```sml
val fold : (event * SgmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a
```

`fold f init r` folds `f (ev, span, acc)` over every event of `r`.

### <a name="val-app"></a>`app`

```sml
val app : (event * SgmlPos.span -> unit) -> reader -> unit
```

`app f r` applies `f (ev, span)` to every event of `r` in document order.

### <a name="val-tolist"></a>`toList`

```sml
val toList : reader -> (event * SgmlPos.span) list
```

`toList r` materializes every remaining `(event, span)` of `r`.

### <a name="type-push_decoder"></a>`push_decoder`

```sml
type push_decoder
```

Pure immutable 1-byte-chunk-invariant incremental push decoder.

### <a name="val-pushdecoder"></a>`pushDecoder`

```sml
val pushDecoder : SgmlConfig.config -> push_decoder
```

`pushDecoder cfg` creates an initial incremental push decoder.

### <a name="val-feed"></a>`feed`

```sml
val feed : push_decoder * Word8VectorSlice.slice -> (event * SgmlPos.span) list * push_decoder
```

`feed (d, chunk)` advances `d` by raw byte slice `chunk`, returning all
complete `(event, span)` pairs produced so far and the updated decoder.

### <a name="val-finishpush"></a>`finishPush`

```sml
val finishPush : push_decoder -> (event * SgmlPos.span) list
```

`finishPush d` signals end of input and flushes any remaining events.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Stateful streaming SGML writer honoring active concrete syntax delimiters.

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  decl : SgmlDecl.decl,
  writeDecl : bool,
  encoding : Encoding.scheme
}
```

Options controlling [`SgmlStream.writer`](#type-writer) output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.decl"></a>`decl` | `SgmlDecl.decl` |  |
| <a name="fld-write_options.writedecl"></a>`writeDecl` | `bool` |  |
| <a name="fld-write_options.encoding"></a>`encoding` | `Encoding.scheme` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options ([`SgmlDecl.basic`](../sig/SGML_DECL.md#val-basic), UTF-8, omit `<!SGML>`).

### <a name="val-writertosink"></a>`writerToSink`

```sml
val writerToSink : write_options -> (string -> unit) -> writer
```

`writerToSink opts emit` creates a streaming writer emitting UTF-8 chunks.

### <a name="val-writertotextstream"></a>`writerToTextStream`

```sml
val writerToTextStream : write_options -> TextIO.outstream -> writer
```

`writerToTextStream opts outs` creates a streaming writer to `outs`.

### <a name="val-writertobinstream"></a>`writerToBinStream`

```sml
val writerToBinStream : write_options -> BinIO.outstream -> writer
```

`writerToBinStream opts outs` creates a streaming writer encoding bytes to `outs`.

### <a name="val-writeevent"></a>`writeEvent`

```sml
val writeEvent : writer * event -> unit
```

`writeEvent (w, ev)` validates and emits `ev` to `w`.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` flushes buffered output and verifies balanced tags.

---

<sub>Generated by runedoc from lib/sgml/sgml\_stream\_sig.sml; do not edit.</sub>
