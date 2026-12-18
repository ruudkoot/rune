# signature XML

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_sig.sml](../../../../lib/xml/xml_sig.sml) |

## Synopsis

```sml
signature XML
structure Xml :> XML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Xml`](../str/Xml.md) |  | [lib/xml/xml.sml](../../../../lib/xml/xml.sml) |

Pure XML Information Set (Second Edition) / XDM-ready tree representation,
parsing, lossless serialization, pretty printing and Canonical XML.

[`document`](#type-document), [`element`](#type-element) and [`node`](#type-node) are immutable, cycle-free and admit SML
polymorphic equality (`=`). Text nodes satisfy XDM 3.1 section 6.7
invariants: no empty `Text ""` nodes and no adjacent [`Text`](#con-text) siblings.

## Contents

[Parsing (built directly on XmlStream)](#parsing-built-directly-on-xmlstream) &middot;
[Lossless serialization](#lossless-serialization) &middot;
[Namespace-aware element query helpers](#namespace-aware-element-query-helpers) &middot;
[Pretty printing over lib/pretty](#pretty-printing-over-libpretty) &middot;
[Canonical XML (for deterministic output and xmlconf oracles)](#canonical-xml-for-deterministic-output-and-xmlconf-oracles)

## Interface

<pre>
signature XML =
sig
  type <a href="#type-attribute">attribute</a> = {
    <a href="#fld-attribute.name">name</a> : XmlName.qname,
    <a href="#fld-attribute.value">value</a> : string,
    <a href="#fld-attribute.attrtype">attrType</a> : XmlDtd.attr_type,
    <a href="#fld-attribute.specified">specified</a> : bool
  }
  type 'node <a href="#type-element_data">element_data</a> = {
    <a href="#fld-element_data.name">name</a> : XmlName.qname,
    <a href="#fld-element_data.namespaces">namespaces</a> : XmlStream.ns_decl list,
    <a href="#fld-element_data.attributes">attributes</a> : attribute list,
    <a href="#fld-element_data.children">children</a> : 'node list
  }
  datatype <a href="#type-node">node</a> =
      <a href="#con-element">Element</a> of node element_data
    | <a href="#con-text">Text</a> of string
    | <a href="#con-comment">Comment</a> of string
    | <a href="#con-pi">PI</a> of {<a href="#fld-pi.target">target</a> : string, <a href="#fld-pi.data">data</a> : string}
    | <a href="#con-unexpandedentity">UnexpandedEntity</a> of string
  type <a href="#type-element">element</a> = node element_data
  datatype <a href="#type-prolog_item">prolog_item</a> =
      <a href="#con-prologcomment">PrologComment</a> of string
    | <a href="#con-prologpi">PrologPI</a> of {<a href="#fld-prologpi.target">target</a> : string, <a href="#fld-prologpi.data">data</a> : string}
  type <a href="#type-doctype_decl">doctype_decl</a> = {
    <a href="#fld-doctype_decl.name">name</a> : string,
    <a href="#fld-doctype_decl.publicid">publicId</a> : string option,
    <a href="#fld-doctype_decl.systemid">systemId</a> : string option,
    <a href="#fld-doctype_decl.notations">notations</a> : XmlDtd.notation_info list,
    <a href="#fld-doctype_decl.unparsedentities">unparsedEntities</a> : XmlDtd.unparsed_entity_info list
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.version">version</a> : XmlName.version,
    <a href="#fld-document.encoding">encoding</a> : string option,
    <a href="#fld-document.standalone">standalone</a> : bool option,
    <a href="#fld-document.baseuri">baseUri</a> : string option,
    <a href="#fld-document.prolog">prolog</a> : prolog_item list,
    <a href="#fld-document.doctype">doctype</a> : doctype_decl option,
    <a href="#fld-document.root">root</a> : element,
    <a href="#fld-document.epilog">epilog</a> : prolog_item list
  }
  val <a href="#val-parse">parse</a> : string -&gt; document
  val <a href="#val-parsewith">parseWith</a> : XmlConfig.config -&gt; string -&gt; document
  val <a href="#val-parsebytes">parseBytes</a> : XmlConfig.config -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-parsebinstream">parseBinStream</a> : XmlConfig.config -&gt; BinIO.instream -&gt; document
  val <a href="#val-parsechunks">parseChunks</a> : XmlConfig.config -&gt; (unit -&gt; Word8VectorSlice.slice option) -&gt; document
  val <a href="#val-parsefile">parseFile</a> : XmlConfig.config -&gt; string -&gt; document
  val <a href="#val-parsefragment">parseFragment</a> : XmlConfig.config -&gt; string -&gt; node list
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.writexmldecl">writeXmlDecl</a> : bool,
    <a href="#fld-write_config.emptyelementsyntax">emptyElementSyntax</a> : bool,
    <a href="#fld-write_config.escapenonascii">escapeNonAscii</a> : bool
  }
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : write_config
  val <a href="#val-tostring">toString</a> : document -&gt; string
  val <a href="#val-write">write</a> : write_config -&gt; document -&gt; string
  val <a href="#val-writefragment">writeFragment</a> : write_config -&gt; XmlName.version -&gt; node list -&gt; string
  val <a href="#val-writeto">writeTo</a> : write_config * TextIO.outstream * document -&gt; unit
  val <a href="#val-writebytes">writeBytes</a> : write_config * Encoding.scheme -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : write_config -&gt; string -&gt; document -&gt; unit
  val <a href="#val-attrval">attrVal</a> : element * string -&gt; string option
  val <a href="#val-attrvalq">attrValQ</a> : element * {<a href="#fld-attrvalq.uri">uri</a> : string option, <a href="#fld-attrvalq.localname">localName</a> : string} -&gt; string option
  val <a href="#val-childelements">childElements</a> : element -&gt; element list
  val <a href="#val-findchild">findChild</a> : element * {<a href="#fld-findchild.uri">uri</a> : string option, <a href="#fld-findchild.localname">localName</a> : string} -&gt; element option
  val <a href="#val-findchildren">findChildren</a> : element * {<a href="#fld-findchildren.uri">uri</a> : string option, <a href="#fld-findchildren.localname">localName</a> : string} -&gt; element list
  val <a href="#val-textcontent">textContent</a> : element -&gt; string
  datatype <a href="#type-role">role</a> =
      <a href="#con-tagrole">TagRole</a>
    | <a href="#con-attrnamerole">AttrNameRole</a>
    | <a href="#con-attrvaluerole">AttrValueRole</a>
    | <a href="#con-commentrole">CommentRole</a>
    | <a href="#con-pirole">PIRole</a>
    | <a href="#con-declrole">DeclRole</a>
    | <a href="#con-entityrole">EntityRole</a>
  type <a href="#type-pretty_config">pretty_config</a> = {
    <a href="#fld-pretty_config.indent">indent</a> : int,
    <a href="#fld-pretty_config.writexmldecl">writeXmlDecl</a> : bool,
    <a href="#fld-pretty_config.emptyelementsyntax">emptyElementSyntax</a> : bool,
    <a href="#fld-pretty_config.trimignorablewhitespace">trimIgnorableWhitespace</a> : bool
  }
  val <a href="#val-defaultprettyconfig">defaultPrettyConfig</a> : pretty_config
  val <a href="#val-todoc">toDoc</a> : pretty_config -&gt; document -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; document -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : pretty_config -&gt; int -&gt; document -&gt; string
  datatype <a href="#type-canonical_form">canonical_form</a> =
      <a href="#con-jamesclarkxmltest">JamesClarkXmlTest</a>
    | <a href="#con-w3cc14n1_0">W3cC14n1_0</a> of {<a href="#fld-w3cc14n1_0.withcomments">withComments</a> : bool}
    | <a href="#con-w3cc14n1_1">W3cC14n1_1</a> of {<a href="#fld-w3cc14n1_1.withcomments">withComments</a> : bool}
    | <a href="#con-w3cexcc14n1_0">W3cExcC14n1_0</a> of {<a href="#fld-w3cexcc14n1_0.withcomments">withComments</a> : bool, <a href="#fld-w3cexcc14n1_0.inclusiveprefixes">inclusivePrefixes</a> : string list}
  val <a href="#val-canonical">canonical</a> : canonical_form -&gt; document -&gt; string
  val <a href="#val-canonicalelement">canonicalElement</a> : canonical_form * (string option * string) list -&gt; element -&gt; string
  val <a href="#val-canonicalnodes">canonicalNodes</a> : canonical_form * (string option * string) list -&gt; node list -&gt; string
  val <a href="#val-inscopenamespaces">inScopeNamespaces</a> : (string option * string) list * element -&gt; (string option * string) list
end
</pre>

### <a name="type-attribute"></a>`attribute`

```sml
type attribute = {
  name : XmlName.qname,
  value : string,
  attrType : XmlDtd.attr_type,
  specified : bool
}
```

An ordinary element attribute (excluding `xmlns` declarations, which live
in `namespaces` on [`element_data`](#type-element_data)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attribute.name"></a>`name` | `XmlName.qname` |  |
| <a name="fld-attribute.value"></a>`value` | `string` |  |
| <a name="fld-attribute.attrtype"></a>`attrType` | `XmlDtd.attr_type` |  |
| <a name="fld-attribute.specified"></a>`specified` | `bool` |  |

### <a name="type-element_data"></a>`element_data`

```sml
type 'node element_data = {
  name : XmlName.qname,
  namespaces : XmlStream.ns_decl list,
  attributes : attribute list,
  children : 'node list
}
```

Element record parameterized by its child node type (SML '97 forbids
`withtype` inside signatures; see `type element` below).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-element_data.name"></a>`name` | `XmlName.qname` |  |
| <a name="fld-element_data.namespaces"></a>`namespaces` | `XmlStream.ns_decl list` |  |
| <a name="fld-element_data.attributes"></a>`attributes` | `attribute list` |  |
| <a name="fld-element_data.children"></a>`children` | `'node list` |  |

### <a name="type-node"></a>`node`

```sml
datatype node =
    Element of node element_data
  | Text of string
  | Comment of string
  | PI of {target : string, data : string}
  | UnexpandedEntity of string
```

A node inside an XML element's content or an XML fragment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-element"></a>`Element` | `node element_data` |  |
| <a name="con-text"></a>`Text` | `string` |  |
| <a name="con-comment"></a>`Comment` | `string` |  |
| <a name="con-pi"></a>`PI` | `{target : string, data : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pi.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pi.data"></a>`data` | `string` |  |
| <a name="con-unexpandedentity"></a>`UnexpandedEntity` | `string` |  |

### <a name="type-element"></a>`element`

```sml
type element = node element_data
```

An XML Element Information Item.

### <a name="type-prolog_item"></a>`prolog_item`

```sml
datatype prolog_item =
    PrologComment of string
  | PrologPI of {target : string, data : string}
```

A comment or processing instruction appearing in a document's prolog or
epilog.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prologcomment"></a>`PrologComment` | `string` |  |
| <a name="con-prologpi"></a>`PrologPI` | `{target : string, data : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prologpi.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-prologpi.data"></a>`data` | `string` |  |

### <a name="type-doctype_decl"></a>`doctype_decl`

```sml
type doctype_decl = {
  name : string,
  publicId : string option,
  systemId : string option,
  notations : XmlDtd.notation_info list,
  unparsedEntities : XmlDtd.unparsed_entity_info list
}
```

Document Type Declaration Information Item carried on [`document`](#type-document).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-doctype_decl.name"></a>`name` | `string` |  |
| <a name="fld-doctype_decl.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-doctype_decl.systemid"></a>`systemId` | `string option` |  |
| <a name="fld-doctype_decl.notations"></a>`notations` | `XmlDtd.notation_info list` |  |
| <a name="fld-doctype_decl.unparsedentities"></a>`unparsedEntities` | `XmlDtd.unparsed_entity_info list` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  version : XmlName.version,
  encoding : string option,
  standalone : bool option,
  baseUri : string option,
  prolog : prolog_item list,
  doctype : doctype_decl option,
  root : element,
  epilog : prolog_item list
}
```

A complete XML Document Information Item.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.version"></a>`version` | `XmlName.version` |  |
| <a name="fld-document.encoding"></a>`encoding` | `string option` |  |
| <a name="fld-document.standalone"></a>`standalone` | `bool option` |  |
| <a name="fld-document.baseuri"></a>`baseUri` | `string option` |  |
| <a name="fld-document.prolog"></a>`prolog` | `prolog_item list` |  |
| <a name="fld-document.doctype"></a>`doctype` | `doctype_decl option` |  |
| <a name="fld-document.root"></a>`root` | `element` |  |
| <a name="fld-document.epilog"></a>`epilog` | `prolog_item list` |  |

## Parsing (built directly on XmlStream)

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> document
```

`parse s` parses UTF-8 XML document `s` using [`XmlConfig.default`](../sig/XML_CONFIG.md#val-default).

**Example** `#localName (#name (#root (parse "<root>hi</root>"))) = "root"`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : XmlConfig.config -> string -> document
```

`parseWith cfg s` parses UTF-8 XML document `s` using configuration `cfg`.

**Example** `parseWith XmlConfig.default "<a/>" = parse "<a></a>"`

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : XmlConfig.config -> Word8Vector.vector -> document
```

`parseBytes cfg bv` parses raw bytes `bv` using `cfg` and XML Appendix F
encoding autodetection.

### <a name="val-parsebinstream"></a>`parseBinStream`

```sml
val parseBinStream : XmlConfig.config -> BinIO.instream -> document
```

`parseBinStream cfg ins` parses an XML document from binary stream `ins`.

### <a name="val-parsechunks"></a>`parseChunks`

```sml
val parseChunks : XmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> document
```

`parseChunks cfg refill` parses an XML document directly from byte-slice
producer `refill ()` until it returns `NONE`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : XmlConfig.config -> string -> document
```

`parseFile cfg path` opens and parses the XML file at `path`.

### <a name="val-parsefragment"></a>`parseFragment`

```sml
val parseFragment : XmlConfig.config -> string -> node list
```

`parseFragment cfg s` parses an XML external parsed general entity /
fragment (`[78] extParsedEnt`) into a list of XDM-coalesced nodes.

**Example** `length (parseFragment XmlConfig.default "hi<b/>there") = 3`

## Lossless serialization

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  writeXmlDecl : bool,
  emptyElementSyntax : bool,
  escapeNonAscii : bool
}
```

Options controlling exact, lossless XML serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.writexmldecl"></a>`writeXmlDecl` | `bool` |  |
| <a name="fld-write_config.emptyelementsyntax"></a>`emptyElementSyntax` | `bool` |  |
| <a name="fld-write_config.escapenonascii"></a>`escapeNonAscii` | `bool` |  |

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : write_config
```

Default lossless write options: omit XMLDecl (except XML 1.1), use `<e/>`,
keep UTF-8 non-ASCII characters unescaped.

### <a name="val-tostring"></a>`toString`

```sml
val toString : document -> string
```

`toString doc` serializes `doc` losslessly with [`defaultWriteConfig`](#val-defaultwriteconfig).

**Example** `toString (parse "<a x=\"1\">hi</a>") = "<a x=\"1\">hi</a>"`

### <a name="val-write"></a>`write`

```sml
val write : write_config -> document -> string
```

`write wcfg doc` serializes `doc` losslessly according to `wcfg`.

### <a name="val-writefragment"></a>`writeFragment`

```sml
val writeFragment : write_config -> XmlName.version -> node list -> string
```

`writeFragment wcfg ver nodes` serializes fragment `nodes` for XML
version `ver`.

### <a name="val-writeto"></a>`writeTo`

```sml
val writeTo : write_config * TextIO.outstream * document -> unit
```

`writeTo (wcfg, outs, doc)` writes lossless serialization of `doc` to
text output stream `outs`.

### <a name="val-writebytes"></a>`writeBytes`

```sml
val writeBytes : write_config * Encoding.scheme -> document -> Word8Vector.vector
```

`writeBytes (wcfg, enc) doc` serializes `doc` losslessly and encodes the
output bytes using `enc` (emitting a BOM for UTF-16/UTF-32 schemes).

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_config -> string -> document -> unit
```

`writeFile wcfg path doc` atomically writes `write wcfg doc` to `path`
via [`FileIo.writeTextAtomic`](../../io/sig/FILE_IO.md#val-writetextatomic).

## Namespace-aware element query helpers

### <a name="val-attrval"></a>`attrVal`

```sml
val attrVal : element * string -> string option
```

`attrVal (elem, localName)` returns the value of the first unnamespaced
attribute named `localName` on `elem`, or `NONE`.

**Example** `attrVal (#root (parse "<a k=\"v\"/>"), "k") = SOME "v"`

### <a name="val-attrvalq"></a>`attrValQ`

```sml
val attrValQ : element * {uri : string option, localName : string} -> string option
```

`attrValQ (elem, {uri, localName})` returns the value of the first
attribute matching expanded name `(uri, localName)` on `elem`, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attrvalq.uri"></a>`uri` | `string option` |  |
| <a name="fld-attrvalq.localname"></a>`localName` | `string` |  |

### <a name="val-childelements"></a>`childElements`

```sml
val childElements : element -> element list
```

`childElements elem` returns the direct [`Element`](#con-element) children of `elem` in
document order.

### <a name="val-findchild"></a>`findChild`

```sml
val findChild : element * {uri : string option, localName : string} -> element option
```

`findChild (elem, {uri, localName})` returns the first direct child
element matching expanded name `(uri, localName)`, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findchild.uri"></a>`uri` | `string option` |  |
| <a name="fld-findchild.localname"></a>`localName` | `string` |  |

### <a name="val-findchildren"></a>`findChildren`

```sml
val findChildren : element * {uri : string option, localName : string} -> element list
```

`findChildren (elem, {uri, localName})` returns all direct child elements
matching expanded name `(uri, localName)` in document order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findchildren.uri"></a>`uri` | `string option` |  |
| <a name="fld-findchildren.localname"></a>`localName` | `string` |  |

### <a name="val-textcontent"></a>`textContent`

```sml
val textContent : element -> string
```

`textContent elem` returns the concatenation of all descendant [`Text`](#con-text)
nodes of `elem` in document order.

**Example** `textContent (#root (parse "<p>a<b>b</b>c</p>")) = "abc"`

## Pretty printing over lib/pretty

### <a name="type-role"></a>`role`

```sml
datatype role =
    TagRole
  | AttrNameRole
  | AttrValueRole
  | CommentRole
  | PIRole
  | DeclRole
  | EntityRole
```

Syntax-highlighting annotation roles emitted by [`toDoc`](#val-todoc).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tagrole"></a>`TagRole` |  |  |
| <a name="con-attrnamerole"></a>`AttrNameRole` |  |  |
| <a name="con-attrvaluerole"></a>`AttrValueRole` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |
| <a name="con-pirole"></a>`PIRole` |  |  |
| <a name="con-declrole"></a>`DeclRole` |  |  |
| <a name="con-entityrole"></a>`EntityRole` |  |  |

### <a name="type-pretty_config"></a>`pretty_config`

```sml
type pretty_config = {
  indent : int,
  writeXmlDecl : bool,
  emptyElementSyntax : bool,
  trimIgnorableWhitespace : bool
}
```

Configuration for whitespace-safe XML pretty printing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pretty_config.indent"></a>`indent` | `int` |  |
| <a name="fld-pretty_config.writexmldecl"></a>`writeXmlDecl` | `bool` |  |
| <a name="fld-pretty_config.emptyelementsyntax"></a>`emptyElementSyntax` | `bool` |  |
| <a name="fld-pretty_config.trimignorablewhitespace"></a>`trimIgnorableWhitespace` | `bool` |  |

### <a name="val-defaultprettyconfig"></a>`defaultPrettyConfig`

```sml
val defaultPrettyConfig : pretty_config
```

Default pretty-print options: 2-space indent, no XMLDecl (except 1.1),
`<e/>` empty elements, trim ignorable element-only whitespace.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : pretty_config -> document -> role Pretty.doc
```

`toDoc pcfg doc` renders `doc` as a Wadler-Lindig `role Pretty.doc`.

Mixed-content elements and `xml:space="preserve"` subtrees are never
re-indented.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> document -> string
```

`pretty width doc` pretty-prints `doc` to target line width `width` using
[`defaultPrettyConfig`](#val-defaultprettyconfig).

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : pretty_config -> int -> document -> string
```

`prettyWith pcfg width doc` pretty-prints `doc` to target line width
`width` using `pcfg`.

## Canonical XML (for deterministic output and xmlconf oracles)

### <a name="type-canonical_form"></a>`canonical_form`

```sml
datatype canonical_form =
    JamesClarkXmlTest
  | W3cC14n1_0 of {withComments : bool}
  | W3cC14n1_1 of {withComments : bool}
  | W3cExcC14n1_0 of {withComments : bool, inclusivePrefixes : string list}
```

Canonical XML serialization profile.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-jamesclarkxmltest"></a>`JamesClarkXmlTest` |  |  |
| <a name="con-w3cc14n1_0"></a>`W3cC14n1_0` | `{withComments : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-w3cc14n1_0.withcomments"></a>`withComments` | `bool` |  |
| <a name="con-w3cc14n1_1"></a>`W3cC14n1_1` | `{withComments : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-w3cc14n1_1.withcomments"></a>`withComments` | `bool` |  |
| <a name="con-w3cexcc14n1_0"></a>`W3cExcC14n1_0` | `{withComments : bool, inclusivePrefixes : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-w3cexcc14n1_0.withcomments"></a>`withComments` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-w3cexcc14n1_0.inclusiveprefixes"></a>`inclusivePrefixes` | `string list` |  |

### <a name="val-canonical"></a>`canonical`

```sml
val canonical : canonical_form -> document -> string
```

`canonical form doc` serializes `doc` in canonical form `form`.

**Example** `canonical JamesClarkXmlTest (parse "<a b=\"2\" a=\"1\"/>") = "<a a=\"1\" b=\"2\"></a>"`

### <a name="val-canonicalelement"></a>`canonicalElement`

```sml
val canonicalElement : canonical_form * (string option * string) list -> element -> string
```

`canonicalElement (form, inheritedNs) elem` canonicalizes element subtree
`elem` given ancestor in-scope namespace bindings `inheritedNs`.

Used by W3C XML Signature (`xml-exc-c14n#` / `c14n`) to canonicalize
embedded `<ds:SignedInfo>` and `<ds:Object>` subtrees.

### <a name="val-canonicalnodes"></a>`canonicalNodes`

```sml
val canonicalNodes : canonical_form * (string option * string) list -> node list -> string
```

`canonicalNodes (form, inheritedNs) nodes` canonicalizes node sequence
`nodes` given ancestor in-scope namespace bindings `inheritedNs`.

Used by W3C RDF 1.1/1.2 `rdf:XMLLiteral` (`rdf:parseType="Literal"`) to
apply Exclusive XML C14N 1.0 without comments to a property element's
children.

**Example** `canonicalNodes (W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}, [(SOME "ex", "http://example.org/")]) (#children (#root (parse "<p xmlns:ex=\"http://example.org/\"><ex:a b=\"2\" a=\"1\"/></p>"))) = "<ex:a xmlns:ex=\"http://example.org/\" a=\"1\" b=\"2\"></ex:a>"`

### <a name="val-inscopenamespaces"></a>`inScopeNamespaces`

```sml
val inScopeNamespaces : (string option * string) list * element -> (string option * string) list
```

`inScopeNamespaces (inheritedNs, elem)` computes the updated in-scope
namespace bindings active inside `elem` after applying `#namespaces elem`
to `inheritedNs`.

---

<sub>Generated by runedoc from lib/xml/xml\_sig.sml; do not edit.</sub>
