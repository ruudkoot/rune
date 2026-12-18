# structure XmlBuild

[XML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **XmlBuild**

|  |  |
| --- | --- |
| Signature | [`XML_BUILD`](../sig/XML_BUILD.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/xml/xml\_build.sml](../../../../lib/xml/xml_build.sml) |

## Synopsis

```sml
structure XmlBuild :> XML_BUILD
```

## Members

What each means is on [`XML_BUILD`](../sig/XML_BUILD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`attr_item`](../sig/XML_BUILD.md#type-attr_item) | `Attr` &#124; `NsDecl` |
| val | [`attr`](../sig/XML_BUILD.md#val-attr) | `string * string -> attr_item` |
| val | [`attrQ`](../sig/XML_BUILD.md#val-attrq) | `{localName : string, prefix : string option, uri : string option} * string -> attr_item` |
| val | [`comment`](../sig/XML_BUILD.md#val-comment) | `string -> Xml.node` |
| val | [`doc`](../sig/XML_BUILD.md#val-doc) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`docWith`](../sig/XML_BUILD.md#val-docwith) | `{doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, standalone : bool option, version : XmlName.version} -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`el`](../sig/XML_BUILD.md#val-el) | `string -> attr_item list -> Xml.node list -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| val | [`elQ`](../sig/XML_BUILD.md#val-elq) | `{localName : string, prefix : string option, uri : string option} -> attr_item list -> Xml.node list -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| val | [`frag`](../sig/XML_BUILD.md#val-frag) | `Xml.node list -> Xml.node list` |
| val | [`intText`](../sig/XML_BUILD.md#val-inttext) | `int -> Xml.node` |
| val | [`node`](../sig/XML_BUILD.md#val-node) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> Xml.node` |
| val | [`ns`](../sig/XML_BUILD.md#val-ns) | `{prefix : string option, uri : string} -> {attr : string * string -> attr_item, decl : attr_item, el : string -> attr_item list -> Xml.node list -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, node : string -> attr_item list -> Xml.node list -> Xml.node, qname : string -> {localName : string, prefix : string option, uri : string option}}` |
| val | [`pi`](../sig/XML_BUILD.md#val-pi) | `string * string -> Xml.node` |
| val | [`qname`](../sig/XML_BUILD.md#val-qname) | `{localName : string, prefix : string option, uri : string option} -> {localName : string, prefix : string option, uri : string option}` |
| val | [`txt`](../sig/XML_BUILD.md#val-txt) | `string -> Xml.node` |
| val | [`uname`](../sig/XML_BUILD.md#val-uname) | `string -> {localName : string, prefix : string option, uri : string option}` |
| val | [`xmlBase`](../sig/XML_BUILD.md#val-xmlbase) | `string -> attr_item` |
| val | [`xmlId`](../sig/XML_BUILD.md#val-xmlid) | `string -> attr_item` |
| val | [`xmlLang`](../sig/XML_BUILD.md#val-xmllang) | `string -> attr_item` |
| val | [`xmlSpace`](../sig/XML_BUILD.md#val-xmlspace) | `bool -> attr_item` |
| val | [`xmlns`](../sig/XML_BUILD.md#val-xmlns) | `string -> attr_item` |
| val | [`xmlnsPrefix`](../sig/XML_BUILD.md#val-xmlnsprefix) | `string * string -> attr_item` |

---

<sub>Generated by runedoc from lib/xml/xml\_build.sml; do not edit.</sub>
