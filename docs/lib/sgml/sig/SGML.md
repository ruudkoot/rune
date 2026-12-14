# signature SGML

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_sig.sml](../../../../lib/sgml/sgml_sig.sml) |

## Synopsis

```sml
signature SGML
structure Sgml : SGML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Sgml`](../str/Sgml.md) | Grove-ready ISO 8879 SGML tree builder, inspection, emission, ESIS, RAST, Pretty, and XML bridges. | [lib/sgml/sgml.sml](../../../../lib/sgml/sgml.sml) |

Grove-ready ISO 8879 SGML ADT, normalized emission, Wadler-Lindig Pretty
layout, OpenSP ESIS, ISO/IEC 13673 RAST, and bidirectional `lib/xml` bridge.

Retains every SGML Property Set field needed by future DSSSL, HyTime, and
SDIF roadmaps while staying pure, immutable, and cycle-free.

## Contents

[Parsing](#parsing) &middot;
[Inspection &amp; equality](#inspection--equality) &middot;
[Normalized SGML serialization (\`osgmlnorm\`-style)](#normalized-sgml-serialization-osgmlnorm-style) &middot;
[Syntax-annotated Wadler-Lindig Pretty layout (\`lib/pretty\`)](#syntax-annotated-wadler-lindig-pretty-layout-libpretty) &middot;
[OpenSP ESIS &amp; ISO/IEC 13673 RAST](#opensp-esis--isoiec-13673-rast) &middot;
[Bidirectional \`lib/xml\` bridge (\`osx\`-style)](#bidirectional-libxml-bridge-osx-style)

## Interface

<pre>
signature SGML =
sig
  type <a href="#type-attribute">attribute</a> = SgmlStream.attr_value
  type 'node <a href="#type-element_data">element_data</a> = {
    <a href="#fld-element_data.gi">gi</a> : string,
    <a href="#fld-element_data.attributes">attributes</a> : attribute list,
    <a href="#fld-element_data.linkattributes">linkAttributes</a> : (string * attribute list) list,
    <a href="#fld-element_data.children">children</a> : 'node list,
    <a href="#fld-element_data.omittedstart">omittedStart</a> : bool,
    <a href="#fld-element_data.omittedend">omittedEnd</a> : bool,
    <a href="#fld-element_data.included">included</a> : bool
  }
  type <a href="#type-entity_record">entity_record</a> = {
    <a href="#fld-entity_record.name">name</a> : string,
    <a href="#fld-entity_record.kind">kind</a> : SgmlConfig.entity_kind,
    <a href="#fld-entity_record.publicid">publicId</a> : string option,
    <a href="#fld-entity_record.systemid">systemId</a> : string option,
    <a href="#fld-entity_record.encoding">encoding</a> : Encoding.scheme option,
    <a href="#fld-entity_record.notation">notation</a> : string option,
    <a href="#fld-entity_record.dataattrs">dataAttrs</a> : (string * string) list
  }
  datatype <a href="#type-prolog_item">prolog_item</a> =
      <a href="#con-prologcomment">PrologComment</a> of string
    | <a href="#con-prologpi">PrologPI</a> of string
  datatype <a href="#type-node">node</a> =
      <a href="#con-element">Element</a> of node element_data
    | <a href="#con-text">Text</a> of string
    | <a href="#con-sdata">Sdata</a> of {<a href="#fld-sdata.entityname">entityName</a> : string, <a href="#fld-sdata.text">text</a> : string}
    | <a href="#con-externaldata">ExternalData</a> of string
    | <a href="#con-subdoc">Subdoc</a> of {<a href="#fld-subdoc.entityname">entityName</a> : string, <a href="#fld-subdoc.doc">doc</a> : document_rec}
    | <a href="#con-comment">Comment</a> of string
    | <a href="#con-pi">PI</a> of string
  and <a href="#type-document_rec">document_rec</a> = <a href="#con-documentrec">DocumentRec</a> of {
    <a href="#fld-documentrec.decl">decl</a> : SgmlDecl.decl,
    <a href="#fld-documentrec.encoding">encoding</a> : Encoding.scheme option,
    <a href="#fld-documentrec.baseuri">baseUri</a> : string option,
    <a href="#fld-documentrec.prolog">prolog</a> : prolog_item list,
    <a href="#fld-documentrec.doctypename">doctypeName</a> : string option,
    <a href="#fld-documentrec.publicid">publicId</a> : string option,
    <a href="#fld-documentrec.systemid">systemId</a> : string option,
    <a href="#fld-documentrec.dtd">dtd</a> : SgmlDtd.dtd,
    <a href="#fld-documentrec.root">root</a> : node element_data,
    <a href="#fld-documentrec.concur">concur</a> : (string * node element_data) list,
    <a href="#fld-documentrec.epilog">epilog</a> : prolog_item list,
    <a href="#fld-documentrec.entityinventory">entityInventory</a> : entity_record list
  }
  type <a href="#type-element">element</a> = node element_data
  type <a href="#type-document">document</a> = document_rec
  val <a href="#val-parse">parse</a> : string -&gt; document
  val <a href="#val-parsewith">parseWith</a> : SgmlConfig.config -&gt; string -&gt; document
  val <a href="#val-parsebytes">parseBytes</a> : SgmlConfig.config -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-parsebinstream">parseBinStream</a> : SgmlConfig.config -&gt; BinIO.instream -&gt; document
  val <a href="#val-parsefile">parseFile</a> : SgmlConfig.config -&gt; string -&gt; document
  val <a href="#val-declof">declOf</a> : document -&gt; SgmlDecl.decl
  val <a href="#val-dtdof">dtdOf</a> : document -&gt; SgmlDtd.dtd
  val <a href="#val-rootof">rootOf</a> : document -&gt; element
  val <a href="#val-concurof">concurOf</a> : document -&gt; (string * element) list
  val <a href="#val-entityinventoryof">entityInventoryOf</a> : document -&gt; entity_record list
  val <a href="#val-attrof">attrOf</a> : element * string -&gt; string option
  val <a href="#val-textcontent">textContent</a> : element -&gt; string
  val <a href="#val-equal">equal</a> : document * document -&gt; bool
  datatype <a href="#type-tag_style">tag_style</a> = <a href="#con-fulltags">FullTags</a> | <a href="#con-minimalsafe">MinimalSafe</a>
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.writedecl">writeDecl</a> : bool,
    <a href="#fld-write_config.writedoctype">writeDoctype</a> : bool,
    <a href="#fld-write_config.tagstyle">tagStyle</a> : tag_style,
    <a href="#fld-write_config.quoteattrsalways">quoteAttrsAlways</a> : bool,
    <a href="#fld-write_config.lineending">lineEnding</a> : string
  }
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : write_config
  val <a href="#val-tostring">toString</a> : document -&gt; string
  val <a href="#val-write">write</a> : write_config -&gt; document -&gt; string
  val <a href="#val-tobytes">toBytes</a> : write_config -&gt; Encoding.scheme -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : write_config -&gt; string -&gt; document -&gt; unit
  datatype <a href="#type-role">role</a> =
      <a href="#con-tagrole">TagRole</a> | <a href="#con-attrnamerole">AttrNameRole</a> | <a href="#con-attrvaluerole">AttrValueRole</a> | <a href="#con-commentrole">CommentRole</a>
    | <a href="#con-pirole">PIRole</a> | <a href="#con-declrole">DeclRole</a> | <a href="#con-entityrole">EntityRole</a> | <a href="#con-sdatarole">SdataRole</a>
  type <a href="#type-pretty_config">pretty_config</a> = {
    <a href="#fld-pretty_config.indent">indent</a> : int,
    <a href="#fld-pretty_config.writedecl">writeDecl</a> : bool,
    <a href="#fld-pretty_config.writedoctype">writeDoctype</a> : bool
  }
  val <a href="#val-defaultprettyconfig">defaultPrettyConfig</a> : pretty_config
  val <a href="#val-todoc">toDoc</a> : pretty_config -&gt; document -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; document -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : pretty_config -&gt; int -&gt; document -&gt; string
  val <a href="#val-toesis">toEsis</a> : document -&gt; string
  val <a href="#val-parseesis">parseEsis</a> : string -&gt; document
  val <a href="#val-torast">toRast</a> : document -&gt; string
  type <a href="#type-xml_bridge_config">xml_bridge_config</a> = {
    <a href="#fld-xml_bridge_config.lowercasenames">lowercaseNames</a> : bool,
    <a href="#fld-xml_bridge_config.mapsdataviaentities">mapSdataViaEntities</a> : bool,
    <a href="#fld-xml_bridge_config.sdatafallbackpi">sdataFallbackPI</a> : bool
  }
  val <a href="#val-defaultxmlbridgeconfig">defaultXmlBridgeConfig</a> : xml_bridge_config
  val <a href="#val-toxml">toXml</a> : xml_bridge_config -&gt; document -&gt; Xml.document
  val <a href="#val-fromxml">fromXml</a> : Xml.document -&gt; document
end
</pre>

### <a name="type-attribute"></a>`attribute`

```sml
type attribute = SgmlStream.attr_value
```

An element attribute value with type and specification metadata.

### <a name="type-element_data"></a>`element_data`

```sml
type 'node element_data = {
  gi : string,
  attributes : attribute list,
  linkAttributes : (string * attribute list) list,
  children : 'node list,
  omittedStart : bool,
  omittedEnd : bool,
  included : bool
}
```

Element record parameterized by its child node type (SML '97 avoids
`withtype` inside signatures).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-element_data.gi"></a>`gi` | `string` |  |
| <a name="fld-element_data.attributes"></a>`attributes` | `attribute list` |  |
| <a name="fld-element_data.linkattributes"></a>`linkAttributes` | `(string * attribute list) list` |  |
| <a name="fld-element_data.children"></a>`children` | `'node list` |  |
| <a name="fld-element_data.omittedstart"></a>`omittedStart` | `bool` |  |
| <a name="fld-element_data.omittedend"></a>`omittedEnd` | `bool` |  |
| <a name="fld-element_data.included"></a>`included` | `bool` |  |

### <a name="type-entity_record"></a>`entity_record`

```sml
type entity_record = {
  name : string,
  kind : SgmlConfig.entity_kind,
  publicId : string option,
  systemId : string option,
  encoding : Encoding.scheme option,
  notation : string option,
  dataAttrs : (string * string) list
}
```

An accessed entity recorded for future SDIF (ISO 9069) &amp; FSI packaging.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entity_record.name"></a>`name` | `string` |  |
| <a name="fld-entity_record.kind"></a>`kind` | `SgmlConfig.entity_kind` |  |
| <a name="fld-entity_record.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-entity_record.systemid"></a>`systemId` | `string option` |  |
| <a name="fld-entity_record.encoding"></a>`encoding` | `Encoding.scheme option` |  |
| <a name="fld-entity_record.notation"></a>`notation` | `string option` |  |
| <a name="fld-entity_record.dataattrs"></a>`dataAttrs` | `(string * string) list` |  |

### <a name="type-prolog_item"></a>`prolog_item`

```sml
datatype prolog_item =
    PrologComment of string
  | PrologPI of string
```

A comment or processing instruction in the prolog or epilog.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prologcomment"></a>`PrologComment` | `string` |  |
| <a name="con-prologpi"></a>`PrologPI` | `string` |  |

### <a name="type-node"></a>`node`

```sml
datatype node =
    Element of node element_data
  | Text of string
  | Sdata of {entityName : string, text : string}
  | ExternalData of string
  | Subdoc of {entityName : string, doc : document_rec}
  | Comment of string
  | PI of string
```

A node in SGML element content, mutually recursive with `SUBDOC` documents.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-element"></a>`Element` | `node element_data` |  |
| <a name="con-text"></a>`Text` | `string` |  |
| <a name="con-sdata"></a>`Sdata` | `{entityName : string, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdata.entityname"></a>`entityName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sdata.text"></a>`text` | `string` |  |
| <a name="con-externaldata"></a>`ExternalData` | `string` |  |
| <a name="con-subdoc"></a>`Subdoc` | `{entityName : string, doc : document_rec}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-subdoc.entityname"></a>`entityName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-subdoc.doc"></a>`doc` | `document_rec` |  |
| <a name="con-comment"></a>`Comment` | `string` |  |
| <a name="con-pi"></a>`PI` | `string` |  |

### <a name="type-document_rec"></a>`document_rec`

```sml
datatype document_rec = DocumentRec of {
  decl : SgmlDecl.decl,
  encoding : Encoding.scheme option,
  baseUri : string option,
  prolog : prolog_item list,
  doctypeName : string option,
  publicId : string option,
  systemId : string option,
  dtd : SgmlDtd.dtd,
  root : node element_data,
  concur : (string * node element_data) list,
  epilog : prolog_item list,
  entityInventory : entity_record list
}
```

A complete SGML document (or subdocument).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-documentrec"></a>`DocumentRec` | `{ decl : SgmlDecl.decl, encoding : Encoding.scheme option, baseUri : string option, prolog : prolog_item list, doctypeName : string option, publicId : string option, systemId : string option, dtd : SgmlDtd.dtd, root : node element_data, concur : (string * node element_data) list, epilog : prolog_item list, entityInventory : entity_record list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.decl"></a>`decl` | `SgmlDecl.decl` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.encoding"></a>`encoding` | `Encoding.scheme option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.baseuri"></a>`baseUri` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.prolog"></a>`prolog` | `prolog_item list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.doctypename"></a>`doctypeName` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.publicid"></a>`publicId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.systemid"></a>`systemId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.dtd"></a>`dtd` | `SgmlDtd.dtd` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.root"></a>`root` | `node element_data` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.concur"></a>`concur` | `(string * node element_data) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.epilog"></a>`epilog` | `prolog_item list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-documentrec.entityinventory"></a>`entityInventory` | `entity_record list` |  |

### <a name="type-element"></a>`element`

```sml
type element = node element_data
```

An SGML element node payload.

### <a name="type-document"></a>`document`

```sml
type document = document_rec
```

A parsed or constructed SGML document.

## Parsing

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> document
```

`parse s` parses UTF-8 SGML document `s` using [`SgmlConfig.default`](../sig/SGML_CONFIG.md#val-default).

**Example** `#gi (Sgml.rootOf (Sgml.parse "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)>]><a>hi</a>")) = "A"`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : SgmlConfig.config -> string -> document
```

`parseWith cfg s` parses UTF-8 SGML document `s` using `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : SgmlConfig.config -> Word8Vector.vector -> document
```

`parseBytes cfg bv` parses raw bytes `bv` using `cfg`.

### <a name="val-parsebinstream"></a>`parseBinStream`

```sml
val parseBinStream : SgmlConfig.config -> BinIO.instream -> document
```

`parseBinStream cfg ins` parses an SGML document from binary stream `ins`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : SgmlConfig.config -> string -> document
```

`parseFile cfg path` reads and parses the SGML file at `path`.

## Inspection &amp; equality

### <a name="val-declof"></a>`declOf`

```sml
val declOf : document -> SgmlDecl.decl
```

`declOf d` returns the active [`SgmlDecl.decl`](../sig/SGML_DECL.md#type-decl) of `d`.

### <a name="val-dtdof"></a>`dtdOf`

```sml
val dtdOf : document -> SgmlDtd.dtd
```

`dtdOf d` returns the compiled governing [`SgmlDtd.dtd`](../sig/SGML_DTD.md#type-dtd) of `d`.

### <a name="val-rootof"></a>`rootOf`

```sml
val rootOf : document -> element
```

`rootOf d` returns the governing root element of `d`.

### <a name="val-concurof"></a>`concurOf`

```sml
val concurOf : document -> (string * element) list
```

`concurOf d` returns any concurrent (`CONCUR`) document instances.

### <a name="val-entityinventoryof"></a>`entityInventoryOf`

```sml
val entityInventoryOf : document -> entity_record list
```

`entityInventoryOf d` returns all entities accessed while parsing `d`.

### <a name="val-attrof"></a>`attrOf`

```sml
val attrOf : element * string -> string option
```

`attrOf (e, name)` looks up attribute `name` on element `e`.

### <a name="val-textcontent"></a>`textContent`

```sml
val textContent : element -> string
```

`textContent e` concatenates all descendant [`Text`](#con-text) and [`Sdata`](#con-sdata) strings.

### <a name="val-equal"></a>`equal`

```sml
val equal : document * document -> bool
```

`equal (d1, d2)` tests structural ESIS-level equality of `d1` and `d2`.

## Normalized SGML serialization (\`osgmlnorm\`-style)

### <a name="type-tag_style"></a>`tag_style`

```sml
datatype tag_style = FullTags | MinimalSafe
```

Tag-emission policy for normalized SGML output.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fulltags"></a>`FullTags` |  |  |
| <a name="con-minimalsafe"></a>`MinimalSafe` |  |  |

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  writeDecl : bool,
  writeDoctype : bool,
  tagStyle : tag_style,
  quoteAttrsAlways : bool,
  lineEnding : string
}
```

Configuration for [`write`](#val-write), [`toBytes`](#val-tobytes), and [`writeFile`](#val-writefile).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.writedecl"></a>`writeDecl` | `bool` |  |
| <a name="fld-write_config.writedoctype"></a>`writeDoctype` | `bool` |  |
| <a name="fld-write_config.tagstyle"></a>`tagStyle` | `tag_style` |  |
| <a name="fld-write_config.quoteattrsalways"></a>`quoteAttrsAlways` | `bool` |  |
| <a name="fld-write_config.lineending"></a>`lineEnding` | `string` |  |

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : write_config
```

Default normalized write configuration ([`FullTags`](#con-fulltags), quoted attributes, LF).

### <a name="val-tostring"></a>`toString`

```sml
val toString : document -> string
```

`toString d` serializes `d` as normalized SGML using [`defaultWriteConfig`](#val-defaultwriteconfig).

### <a name="val-write"></a>`write`

```sml
val write : write_config -> document -> string
```

`write wcfg d` serializes `d` according to `wcfg`.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : write_config -> Encoding.scheme -> document -> Word8Vector.vector
```

`toBytes wcfg enc d` serializes `d` and encodes it with `lib/encoding`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_config -> string -> document -> unit
```

`writeFile wcfg path d` atomically persists `d` to `path` via temp file,
[`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

## Syntax-annotated Wadler-Lindig Pretty layout (\`lib/pretty\`)

### <a name="type-role"></a>`role`

```sml
datatype role =
    TagRole | AttrNameRole | AttrValueRole | CommentRole
  | PIRole | DeclRole | EntityRole | SdataRole
```

Semantic syntax-highlighting roles emitted by [`toDoc`](#val-todoc).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tagrole"></a>`TagRole` |  |  |
| <a name="con-attrnamerole"></a>`AttrNameRole` |  |  |
| <a name="con-attrvaluerole"></a>`AttrValueRole` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |
| <a name="con-pirole"></a>`PIRole` |  |  |
| <a name="con-declrole"></a>`DeclRole` |  |  |
| <a name="con-entityrole"></a>`EntityRole` |  |  |
| <a name="con-sdatarole"></a>`SdataRole` |  |  |

### <a name="type-pretty_config"></a>`pretty_config`

```sml
type pretty_config = {
  indent : int,
  writeDecl : bool,
  writeDoctype : bool
}
```

Options for mixed-content-safe SGML pretty printing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pretty_config.indent"></a>`indent` | `int` |  |
| <a name="fld-pretty_config.writedecl"></a>`writeDecl` | `bool` |  |
| <a name="fld-pretty_config.writedoctype"></a>`writeDoctype` | `bool` |  |

### <a name="val-defaultprettyconfig"></a>`defaultPrettyConfig`

```sml
val defaultPrettyConfig : pretty_config
```

Default pretty-print options (2-space indent, omit `<!SGML>`).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : pretty_config -> document -> role Pretty.doc
```

`toDoc pcfg d` renders `d` as a mixed-content-safe `role Pretty.doc`.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> document -> string
```

`pretty width d` pretty-prints `d` to line width `width`.

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : pretty_config -> int -> document -> string
```

`prettyWith pcfg width d` pretty-prints `d` using `pcfg` and `width`.

## OpenSP ESIS &amp; ISO/IEC 13673 RAST

### <a name="val-toesis"></a>`toEsis`

```sml
val toEsis : document -> string
```

`toEsis d` formats `d` in exact OpenSP `onsgmls` ESIS line format.

### <a name="val-parseesis"></a>`parseEsis`

```sml
val parseEsis : string -> document
```

`parseEsis s` parses an OpenSP ESIS transcript `s` into an [`Sgml.document`](#type-document).

### <a name="val-torast"></a>`toRast`

```sml
val toRast : document -> string
```

`toRast d` formats `d` in exact ISO/IEC 13673 RAST format (`onsgmls -t`).

## Bidirectional \`lib/xml\` bridge (\`osx\`-style)

### <a name="type-xml_bridge_config"></a>`xml_bridge_config`

```sml
type xml_bridge_config = {
  lowercaseNames : bool,
  mapSdataViaEntities : bool,
  sdataFallbackPI : bool
}
```

Options controlling SGML-to-XML conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xml_bridge_config.lowercasenames"></a>`lowercaseNames` | `bool` |  |
| <a name="fld-xml_bridge_config.mapsdataviaentities"></a>`mapSdataViaEntities` | `bool` |  |
| <a name="fld-xml_bridge_config.sdatafallbackpi"></a>`sdataFallbackPI` | `bool` |  |

### <a name="val-defaultxmlbridgeconfig"></a>`defaultXmlBridgeConfig`

```sml
val defaultXmlBridgeConfig : xml_bridge_config
```

Default XML bridge options: lowercase uppercase-folded GIs, map ISO SDATA
via `lib/entities`, and emit `<?sdata ...?>` PI for unmapped SDATA.

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : xml_bridge_config -> document -> Xml.document
```

`toXml cfg d` converts `d` into a well-formed [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-fromxml"></a>`fromXml`

```sml
val fromXml : Xml.document -> document
```

`fromXml xdoc` converts [`Xml.document`](../../xml/sig/XML.md#type-document) into an [`Sgml.document`](#type-document) under
[`SgmlDecl.xml10`](../sig/SGML_DECL.md#val-xml10).

---

<sub>Generated by runedoc from lib/sgml/sgml\_sig.sml; do not edit.</sub>
