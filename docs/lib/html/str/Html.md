# structure Html

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **Html**

|  |  |
| --- | --- |
| Signature | [`HTML`](../sig/HTML.md) |
| Status | required |
| Members | 62 |
| Tests | not listed |
| Source | [lib/html/html.sml](../../../../lib/html/html.sml) |

## Synopsis

```sml
structure Html :> HTML
```

Pure immutable HTML Living Standard DOM tree ADT, section 13.2 / section 13.4 parser,
section 13.3 serializer, Wadler-Lindig pretty printing, html5lib test formatting,
and XML interop.

## Members

What each means is on [`HTML`](../sig/HTML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`attr_ns`](../sig/HTML.md#type-attr_ns) | `NoNs` &#124; `XmlNs` &#124; `XmlnsNs` &#124; `XlinkNs` |
| type | [`attribute`](../sig/HTML.md#type-attribute) | `{localName : string, ns : attr_ns, prefix : string option, value : string}` |
| datatype | [`doc_node`](../sig/HTML.md#type-doc_node) | `DocDoctype` &#124; `DocComment` &#124; `DocProcessingInstruction` &#124; `DocElement` |
| type | [`doctype`](../sig/HTML.md#type-doctype) | `{name : string option, publicId : string option, systemId : string option}` |
| type | [`document`](../sig/HTML.md#type-document) | `{baseUri : string option, encoding : WhatwgEncoding.encoding, nodes : doc_node list, quirks : quirks_mode}` |
| type | [`element`](../sig/HTML.md#type-element) | `{attributes : attribute list, children : node list, ns : namespace, tag : string, templateContent : node list option}` |
| type | [`element_data`](../sig/HTML.md#type-element_data) | `{attributes : attribute list, children : 'a list, ns : namespace, tag : string, templateContent : 'a list option}` |
| type | [`fragment_result`](../sig/HTML.md#type-fragment_result) | `{errors : {category : HtmlPos.error_category, code : string, context : string option, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, nodes : node list}` |
| datatype | [`namespace`](../sig/HTML.md#type-namespace) | `HtmlNs` &#124; `SvgNs` &#124; `MathMlNs` |
| datatype | [`node`](../sig/HTML.md#type-node) | `Element` &#124; `Text` &#124; `Comment` &#124; `ProcessingInstruction` |
| type | [`parse_result`](../sig/HTML.md#type-parse_result) | `{document : document, errors : {category : HtmlPos.error_category, code : string, context : string option, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list}` |
| type | [`pretty_config`](../sig/HTML.md#type-pretty_config) | `{escapeNbsp : bool, indent : int, minimizeBooleanAttrs : bool, trimIgnorableWhitespace : bool}` |
| type | [`processing_instruction`](../sig/HTML.md#type-processing_instruction) | `{data : string, target : string}` |
| datatype | [`quirks_mode`](../sig/HTML.md#type-quirks_mode) | `NoQuirks` &#124; `LimitedQuirks` &#124; `Quirks` |
| datatype | [`role`](../sig/HTML.md#type-role) | `TagRole` &#124; `AttrNameRole` &#124; `AttrValueRole` &#124; `CommentRole` &#124; `ProcessingInstructionRole` &#124; `DoctypeRole` &#124; `RawTextRole` |
| type | [`write_config`](../sig/HTML.md#type-write_config) | `{escapeNbsp : bool, escapeNonAscii : bool, minimizeBooleanAttrs : bool, preservePreNewline : bool, scripting : bool}` |
| val | [`bodyElement`](../sig/HTML.md#val-bodyelement) | `document -> element option` |
| val | [`classes`](../sig/HTML.md#val-classes) | `element -> string list` |
| val | [`defaultPrettyConfig`](../sig/HTML.md#val-defaultprettyconfig) | `pretty_config` |
| val | [`defaultWriteConfig`](../sig/HTML.md#val-defaultwriteconfig) | `write_config` |
| val | [`doctypeOf`](../sig/HTML.md#val-doctypeof) | `document -> doctype option` |
| val | [`elementText`](../sig/HTML.md#val-elementtext) | `element -> string` |
| val | [`fromXml`](../sig/HTML.md#val-fromxml) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> document` |
| val | [`getAttr`](../sig/HTML.md#val-getattr) | `element * string -> string option` |
| val | [`getAttrNs`](../sig/HTML.md#val-getattrns) | `element * attr_ns * string -> string option` |
| val | [`hasAttr`](../sig/HTML.md#val-hasattr) | `element * string -> bool` |
| val | [`hasClass`](../sig/HTML.md#val-hasclass) | `element * string -> bool` |
| val | [`headElement`](../sig/HTML.md#val-headelement) | `document -> element option` |
| val | [`html5libFragmentFormat`](../sig/HTML.md#val-html5libfragmentformat) | `node list -> string` |
| val | [`html5libTreeFormat`](../sig/HTML.md#val-html5libtreeformat) | `document -> string` |
| val | [`htmlNamespace`](../sig/HTML.md#val-htmlnamespace) | `string` |
| val | [`mathMlNamespace`](../sig/HTML.md#val-mathmlnamespace) | `string` |
| val | [`namespaceUri`](../sig/HTML.md#val-namespaceuri) | `namespace -> string` |
| val | [`parse`](../sig/HTML.md#val-parse) | `string -> document` |
| val | [`parseBinStream`](../sig/HTML.md#val-parsebinstream) | `HtmlConfig.config -> BinIO.instream -> document` |
| val | [`parseBytes`](../sig/HTML.md#val-parsebytes) | `HtmlConfig.config -> Word8Vector.vector -> document` |
| val | [`parseBytesWithErrors`](../sig/HTML.md#val-parsebyteswitherrors) | `HtmlConfig.config -> Word8Vector.vector -> parse_result` |
| val | [`parseFile`](../sig/HTML.md#val-parsefile) | `HtmlConfig.config -> string -> document` |
| val | [`parseFileWithErrors`](../sig/HTML.md#val-parsefilewitherrors) | `HtmlConfig.config -> string -> parse_result` |
| val | [`parseFragment`](../sig/HTML.md#val-parsefragment) | `HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> node list` |
| val | [`parseFragmentWithErrors`](../sig/HTML.md#val-parsefragmentwitherrors) | `HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> fragment_result` |
| val | [`parseWith`](../sig/HTML.md#val-parsewith) | `HtmlConfig.config -> string -> document` |
| val | [`parseWithErrors`](../sig/HTML.md#val-parsewitherrors) | `HtmlConfig.config -> string -> parse_result` |
| val | [`pretty`](../sig/HTML.md#val-pretty) | `int -> document -> string` |
| val | [`prettyWith`](../sig/HTML.md#val-prettywith) | `pretty_config -> int -> document -> string` |
| val | [`rootElement`](../sig/HTML.md#val-rootelement) | `document -> element option` |
| val | [`svgNamespace`](../sig/HTML.md#val-svgnamespace) | `string` |
| val | [`textContent`](../sig/HTML.md#val-textcontent) | `node -> string` |
| val | [`titleText`](../sig/HTML.md#val-titletext) | `document -> string option` |
| val | [`toBytes`](../sig/HTML.md#val-tobytes) | `document -> Word8Vector.vector` |
| val | [`toDoc`](../sig/HTML.md#val-todoc) | `pretty_config -> document -> role Pretty.doc` |
| val | [`toString`](../sig/HTML.md#val-tostring) | `document -> string` |
| val | [`toXml`](../sig/HTML.md#val-toxml) | `document -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`toXmlCoerce`](../sig/HTML.md#val-toxmlcoerce) | `document -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`write`](../sig/HTML.md#val-write) | `write_config -> document -> string` |
| val | [`writeBytes`](../sig/HTML.md#val-writebytes) | `write_config * WhatwgEncoding.encoding -> document -> Word8Vector.vector` |
| val | [`writeElement`](../sig/HTML.md#val-writeelement) | `write_config -> element -> string` |
| val | [`writeFile`](../sig/HTML.md#val-writefile) | `write_config -> string -> document -> unit` |
| val | [`writeFragment`](../sig/HTML.md#val-writefragment) | `write_config -> node list -> string` |
| val | [`writeNode`](../sig/HTML.md#val-writenode) | `write_config -> node -> string` |
| val | [`writeTo`](../sig/HTML.md#val-writeto) | `write_config * TextIO.outstream * document -> unit` |
| val | [`xlinkNamespace`](../sig/HTML.md#val-xlinknamespace) | `string` |

---

<sub>Generated by runedoc from lib/html/html.sml; do not edit.</sub>
